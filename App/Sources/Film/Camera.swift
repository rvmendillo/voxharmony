import AVFoundation
import os
import SwiftUI
import VoxCore

/// What the recording screens need from a camera. It films without sound, because the microphone records that. Tests and
/// screenshots use a stand-in.
@MainActor
protocol Camera: AnyObject {
    func askForAccess() async -> Bool
    /// Shows the picture, so that the singer can stand in the right place. Nothing is kept yet.
    func open() async -> Bool
    func start(writingTo url: URL) throws
    /// When the first and the newest picture of the film were taken, in seconds of the clock of the device.
    var filmed: (first: Double, last: Double)? { get }
    /// Ends the film. Returns when its first picture was taken, in seconds of the clock of the device, or nil without a picture.
    func stop() async -> Double?
    func close()
    /// The other camera of the device. Does nothing while filming.
    func flip() async
    func makePreview() -> UIView
}

/// Writes pictures into a film. Every call comes from the queue of the camera.
final class FilmWriter: @unchecked Sendable {
    private let writer: AVAssetWriter
    private var input: AVAssetWriterInput?
    private var adaptor: AVAssetWriterInputPixelBufferAdaptor?
    private var last = CMTime.negativeInfinity
    private let times = OSAllocatedUnfairLock<(first: Double, last: Double)?>(initialState: nil)
    /// Read by the screen while the camera writes.
    var filmed: (first: Double, last: Double)? { times.withLock { $0 } }

    init(_ url: URL) throws {
        writer = try AVAssetWriter(outputURL: url, fileType: .mov)
        // When the app is closed by force, all but the last seconds can still be seen.
        writer.movieFragmentInterval = CMTime(seconds: 4, preferredTimescale: 600)
    }

    /// `time` is on the clock of the device.
    func add(_ picture: CVPixelBuffer, at time: CMTime) {
        if input == nil {
            let width = CVPixelBufferGetWidth(picture), height = CVPixelBufferGetHeight(picture)
            let input = AVAssetWriterInput(mediaType: .video, outputSettings: [
                AVVideoCodecKey: AVVideoCodecType.h264, AVVideoWidthKey: width, AVVideoHeightKey: height,
                AVVideoCompressionPropertiesKey: [AVVideoAverageBitRateKey: max(1_000_000, width * height * 6), AVVideoMaxKeyFrameIntervalDurationKey: 1],
            ])
            input.expectsMediaDataInRealTime = true
            guard writer.canAdd(input) else { return }
            adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: nil)
            writer.add(input)
            guard writer.startWriting() else { return }
            writer.startSession(atSourceTime: time)
            // Time zero of the film, also when this first picture gets lost.
            times.withLock { $0 = (time.seconds, time.seconds) }
            self.input = input
        }
        guard writer.status == .writing, let input, input.isReadyForMoreMediaData, time > last else { return }
        if adaptor?.append(picture, withPresentationTime: time) == true {
            last = time
            times.withLock { $0 = ($0?.first ?? time.seconds, time.seconds) }
        }
    }

    func finish() async -> Double? {
        // When writing has failed, for example on a full device, everything up to the last seconds is still in the file.
        guard writer.status == .writing, let input else { return filmed?.first }
        input.markAsFinished()
        await writer.finishWriting()
        return filmed?.first
    }
}

/// The camera of the device. Its session leaves the sound alone: the app sets that up for the microphone and the music.
@MainActor
final class DeviceCamera: Camera {
    /// Lives on a queue of its own, because starting a camera takes a while.
    private final class Rig: NSObject, AVCaptureVideoDataOutputSampleBufferDelegate, @unchecked Sendable {
        let session = AVCaptureSession()
        let queue = DispatchQueue(label: "VoxHarmony.camera")
        private let output = AVCaptureVideoDataOutput()
        private var writer: FilmWriter? { didSet { let new = writer; shown.withLock { $0 = new } } }
        private let shown = OSAllocatedUnfairLock<FilmWriter?>(initialState: nil)

        func set(_ device: AVCaptureDevice) -> Bool {
            session.beginConfiguration()
            defer { session.commitConfiguration() }
            session.automaticallyConfiguresApplicationAudioSession = false
            let old = session.inputs
            old.forEach { session.removeInput($0) }
            guard let input = try? AVCaptureDeviceInput(device: device), session.canAddInput(input) else {
                old.forEach { if session.canAddInput($0) { session.addInput($0) } }
                return false
            }
            session.addInput(input)
            // Enough for a grid, and small enough for ten minutes.
            session.sessionPreset = session.canSetSessionPreset(.hd1280x720) ? .hd1280x720 : .high
            if session.outputs.isEmpty {
                output.setSampleBufferDelegate(self, queue: queue)
                output.alwaysDiscardsLateVideoFrames = true
                guard session.canAddOutput(output) else { return false }
                session.addOutput(output)
            }
            return true
        }

        /// The pictures are turned as they come in, so the film needs no note about it.
        func turn(_ angle: CGFloat) {
            guard writer == nil, let connection = output.connection(with: .video), connection.isVideoRotationAngleSupported(angle) else { return }
            connection.videoRotationAngle = angle
        }

        /// The camera can have been turned since it was opened, so the angle is set once more right before the first picture.
        func write(to url: URL, angle: CGFloat?) throws {
            let new = try FilmWriter(url)
            queue.sync { if let angle { turn(angle) }; writer = new }
        }

        /// Asked many times a second on the main thread, which must not wait for the queue of the camera.
        var filmed: (first: Double, last: Double)? { shown.withLock { $0 }?.filmed }

        func finish() async -> Double? {
            let done = queue.sync { () -> FilmWriter? in defer { writer = nil }; return writer }
            return await done?.finish()
        }

        func captureOutput(_ output: AVCaptureOutput, didOutput sample: CMSampleBuffer, from connection: AVCaptureConnection) {
            guard let writer, let picture = CMSampleBufferGetImageBuffer(sample) else { return }
            let host = CMClockGetHostTimeClock(), time = CMSampleBufferGetPresentationTimeStamp(sample)
            writer.add(picture, at: session.synchronizationClock.map { CMSyncConvertTime(time, from: $0, to: host) } ?? time)
        }
    }

    /// The layer turns with the screen, and tells the camera.
    private final class Preview: UIView {
        override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }
        var layer1: AVCaptureVideoPreviewLayer? { layer as? AVCaptureVideoPreviewLayer }
        var hasTurned: (() -> Void)?
        override func layoutSubviews() { super.layoutSubviews(); hasTurned?() }
    }

    /// Made when they are needed: SwiftUI makes many views, and with them cameras, that it throws away at once.
    private lazy var rig = Rig()
    private lazy var view = makeView()
    private var position = AVCaptureDevice.Position.front
    private var coordinator: AVCaptureDevice.RotationCoordinator?
    private var angles: [NSKeyValueObservation] = []
    private var isFilming = false

    private func makeView() -> Preview {
        let view = Preview()
        view.layer1?.session = rig.session
        view.layer1?.videoGravity = .resizeAspectFill
        view.hasTurned = { [weak self] in self?.follow() }
        return view
    }

    func askForAccess() async -> Bool { await AVCaptureDevice.requestAccess(for: .video) }

    func open() async -> Bool {
        guard let device = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: position) ?? AVCaptureDevice.default(for: .video) else { return false }
        let rig = rig
        let isReady = await withCheckedContinuation { (done: CheckedContinuation<Bool, Never>) in
            rig.queue.async {
                let isSet = rig.set(device)
                if isSet, !rig.session.isRunning { rig.session.startRunning() }
                done.resume(returning: isSet && rig.session.isRunning)
            }
        }
        let coordinator = AVCaptureDevice.RotationCoordinator(device: device, previewLayer: view.layer1)
        self.coordinator = coordinator
        // A device whose screen does not turn can still be held on its side.
        let turned: @Sendable () -> Void = { [weak self] in Task { @MainActor in self?.follow() } }
        angles = [coordinator.observe(\.videoRotationAngleForHorizonLevelCapture) { _, _ in turned() }, coordinator.observe(\.videoRotationAngleForHorizonLevelPreview) { _, _ in turned() }]
        follow()
        return isReady
    }

    private func follow() {
        guard let coordinator, !isFilming else { return }
        let angle = coordinator.videoRotationAngleForHorizonLevelPreview
        if let connection = view.layer1?.connection, connection.isVideoRotationAngleSupported(angle) { connection.videoRotationAngle = angle }
        let film = coordinator.videoRotationAngleForHorizonLevelCapture, rig = rig
        rig.queue.async { rig.turn(film) }
    }

    func flip() async {
        guard !isFilming else { return }
        let before = position
        position = before == .front ? .back : .front
        if await !open() { position = before; _ = await open() }
    }

    func start(writingTo url: URL) throws {
        try rig.write(to: url, angle: coordinator?.videoRotationAngleForHorizonLevelCapture)
        isFilming = true
    }

    var filmed: (first: Double, last: Double)? { rig.filmed }
    func stop() async -> Double? { isFilming = false; return await rig.finish() }
    func close() {
        guard coordinator != nil else { return }
        angles = []; coordinator = nil
        let rig = rig
        rig.queue.async { if rig.session.isRunning { rig.session.stopRunning() } }
    }
    func makePreview() -> UIView { view }
}

#if DEBUG || targetEnvironment(simulator)
/// Films a coloured card, for a simulator without a camera.
@MainActor
final class DemoCamera: Camera {
    var allowsAccess = true
    var color = UIColor(rgb: 0x3B7DD8)
    /// Behaves like a camera that another app takes away after so many seconds.
    var stopsAfter: Double?
    /// Another colour from so many seconds on, so that a moment of the film can be told from another.
    var change: (after: Double, color: UIColor)?
    private var writer: FilmWriter?
    private var ticker: Task<Void, Never>?

    func askForAccess() async -> Bool { allowsAccess }
    func open() async -> Bool { true }
    func flip() async {}
    func close() {}

    func start(writingTo url: URL) throws {
        let writer = try FilmWriter(url), picture = try Self.card(color), change = change, other = try change.map { try Self.card($0.color) }
        self.writer = writer
        ticker = Task {
            let began = Date()
            while !Task.isCancelled, Date().timeIntervalSince(began) < stopsAfter ?? .infinity {
                let isChanged = Date().timeIntervalSince(began) >= change?.after ?? .infinity
                writer.add(isChanged ? other ?? picture : picture, at: CMClockGetTime(CMClockGetHostTimeClock()))
                try? await Task.sleep(for: .milliseconds(50))
            }
        }
    }

    func stop() async -> Double? {
        ticker?.cancel()
        defer { writer = nil }
        return await writer?.finish()
    }

    var filmed: (first: Double, last: Double)? { writer?.filmed }

    func makePreview() -> UIView { let view = UIView(); view.backgroundColor = color; return view }

    private static func card(_ color: UIColor) throws -> CVPixelBuffer {
        var made: CVPixelBuffer?
        CVPixelBufferCreate(nil, 360, 640, kCVPixelFormatType_32BGRA, [kCVPixelBufferIOSurfacePropertiesKey: [:]] as CFDictionary, &made)
        guard let made else { throw RecordingSession.Failure.couldNotStart }
        CIContext().render(CIImage(color: CIColor(color: color)).cropped(to: CGRect(x: 0, y: 0, width: 360, height: 640)), to: made)
        return made
    }
}
#endif

@MainActor
enum AppCamera {
    static func make(_ options: LaunchOptions = .current) -> any Camera {
        #if DEBUG || targetEnvironment(simulator)
        if options.demoMicrophone || options.refuseCamera {
            let demo = DemoCamera()
            demo.allowsAccess = !options.refuseCamera
            return demo
        }
        #endif
        return DeviceCamera()
    }
}

/// A film that is made beside a recording.
@MainActor
struct Filming {
    let camera: any Camera
    let file: (file: String, url: URL)
    private let began = CMClockGetTime(CMClockGetHostTimeClock()).seconds

    private init(camera: any Camera, file: (file: String, url: URL)) { self.camera = camera; self.file = file }

    /// True when no new picture has come for a while: another app took the camera, it became too hot, or the device is full.
    var hasStopped: Bool { CMClockGetTime(CMClockGetHostTimeClock()).seconds - (camera.filmed?.last ?? began + 1.5) > 1.5 }

    /// What can be written down while both are running.
    func footage(recordedFrom sound: Double?, inputDelay: Double) -> Footage? {
        guard let sound, let film = camera.filmed?.first else { return nil }
        return Footage(file: file.file, filmedFrom: film, recordedFrom: sound, inputDelay: inputDelay)
    }

    /// Nil when the camera does not work. The recording goes on without it.
    static func start(_ camera: (any Camera)?, for take: Take, in store: TakeStore) -> Filming? {
        guard let camera, let file = try? store.newClip(of: take, fileExtension: "mov") else { return nil }
        do { try camera.start(writingTo: file.url); return Filming(camera: camera, file: file) } catch { return nil }
    }

    /// `sound` is when the first sample came in. Without that nobody knows how picture and sound belong together.
    func finish(recordedFrom sound: Double?, inputDelay: Double) async -> Footage? {
        // The system lets the app finish the file when the singer leaves right now.
        let work = UIApplication.shared.beginBackgroundTask()
        defer { UIApplication.shared.endBackgroundTask(work) }
        let film = await camera.stop()
        // A film with a picture in it is never thrown away, also when writing it ended early.
        guard let film, let pictures = try? await AVURLAsset(url: file.url).loadTracks(withMediaType: .video), !pictures.isEmpty else {
            try? FileManager.default.removeItem(at: file.url)
            return nil
        }
        return Footage(file: file.file, filmedFrom: film, recordedFrom: sound ?? film, inputDelay: sound == nil ? 0 : inputDelay)
    }
}

struct CameraPreview: UIViewRepresentable {
    let camera: any Camera
    func makeUIView(context: Context) -> UIView { camera.makePreview() }
    func updateUIView(_ view: UIView, context: Context) {}
}

/// Lets the singer find the right place in the picture before anything is recorded.
struct FramingView: View {
    let camera: any Camera
    let start: () -> Void
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @State private var state = State1.opening
    @State private var isFlipping = false
    private enum State1 { case opening, ready, refused, broken }

    var body: some View {
        ZStack {
            Theme.surface.ignoresSafeArea()
            switch state {
            case .opening:
                VStack(spacing: 24) {
                    ProgressView("Opening the camera")
                    Button("Cancel") { camera.close(); dismiss() }.buttonStyle(SecondButtonStyle()).frame(maxWidth: 240)
                }
            case .ready: picture
            case .refused: message("VoxHarmony cannot use the camera.", "Allow it in Settings to film yourself.", hasSettings: true)
            case .broken: message("The camera did not start.", "Another app may be using it. Close it and try again.", hasSettings: false)
            }
        }
        .task {
            guard await camera.askForAccess() else { state = .refused; return }
            let isOpen = await camera.open()
            // Closed while it was opening.
            if Task.isCancelled { camera.close() } else { state = isOpen ? .ready : .broken }
        }
        .interactiveDismissDisabled()
    }

    private var picture: some View {
        CameraPreview(camera: camera)
            .ignoresSafeArea()
            .accessibilityLabel("Camera picture")
            .overlay(alignment: .top) {
                HStack {
                    round("Cancel", "xmark") { camera.close(); dismiss() }
                    Spacer()
                    round("Other camera", "arrow.triangle.2.circlepath.camera") { Task { isFlipping = true; await camera.flip(); isFlipping = false } }.disabled(isFlipping)
                }
                .padding(16)
            }
            .overlay(alignment: .bottom) {
                Button(action: start) { Label("Start", systemImage: "record.circle") }
                    .buttonStyle(MainButtonStyle(fill: Theme.stopButton))
                    .disabled(isFlipping)
                    .accessibilityIdentifier("start-filming")
                    .frame(maxWidth: 560)
                    .padding(16)
            }
    }

    private func round(_ name: String, _ symbol: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) { Image(systemName: symbol).font(.headline).frame(width: 48, height: 48).background(.regularMaterial, in: Circle()) }
            .accessibilityLabel(name)
    }

    private func message(_ title: String, _ text: String, hasSettings: Bool) -> some View {
        VStack(spacing: 16) {
            Image(systemName: "video.slash").font(.largeTitle).foregroundStyle(Theme.indigo).accessibilityHidden(true)
            Text(title).font(.title2.bold()).foregroundStyle(Theme.ink)
            Text(text).foregroundStyle(Theme.secondary)
            if hasSettings { Button("Open Settings") { if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) } }.buttonStyle(MainButtonStyle()) }
            Button("Close") { camera.close(); dismiss() }.buttonStyle(SecondButtonStyle())
        }
        .multilineTextAlignment(.center)
        .padding(16)
        .frame(maxWidth: 560)
    }
}
