import AVFoundation
import Observation
import UIKit
import VoxCore

/// One recording, from asking for the microphone to a finished take.
@MainActor @Observable
final class RecordingSession {
    enum Failure: Error { case couldNotStart }

    enum Phase: Equatable {
        case starting, recording, refused
        /// The film is being closed.
        case saving
        /// Recording could not start, or ended before any sound came in.
        case failed, empty
        /// Done. The problem says why it stopped, when the singer did not stop it.
        case finished(Take, Problem?)
    }

    private(set) var phase = Phase.starting
    private(set) var time = 0.0
    /// Recent levels, newest last, for the moving meter.
    private(set) var levels: [Float] = []

    private let store: TakeStore
    private let microphone: any Microphone
    private let camera: (any Camera)?
    private var filming: Filming?
    /// The camera has stopped while the singer goes on.
    private(set) var isFilmStopped = false
    private var isFilmNoted = false
    private let longest: Double
    private var take: Take?
    private var ticker: Task<Void, Never>?
    private var observers: [any NSObjectProtocol] = []

    /// With a `camera`, the microphone has to know when it began, as `SongMicrophone` does.
    init(store: TakeStore, microphone: any Microphone, camera: (any Camera)? = nil, longest: Double = TakeLibrary.longestTake) {
        self.store = store
        self.microphone = microphone
        self.camera = camera
        self.longest = longest
    }

    var isLoud: Bool { (levels.last ?? 0) > 0.89 }

    func start(now: Date = Date()) async {
        guard phase == .starting, take == nil else { return }
        guard await microphone.askForAccess() else { phase = .refused; camera?.close(); return }
        do {
            NotificationCenter.default.post(name: .voxWillRecord, object: nil)
            let name = "Recording " + now.formatted(.dateTime.day().month(.abbreviated).hour().minute())
            let (take, audio) = try store.prepare(name: name, origin: .recorded, fileExtension: "wav", now: now)
            self.take = take
            filming = Filming.start(camera, for: take, in: store)
            try microphone.start(writingTo: audio)
            phase = .recording
            UIApplication.shared.isIdleTimerDisabled = true
            watchForInterruptions()
            ticker = Task { [weak self] in
                while !Task.isCancelled {
                    self?.tick()
                    try? await Task.sleep(for: .milliseconds(50))
                }
            }
        } catch {
            microphone.stop()
            endFilm()
            discardEmptyTake()
            phase = .failed
        }
    }

    func stop() { finish(because: nil) }

    private func tick() {
        guard phase == .recording else { return }
        // An error or the system can stop the recorder on its own. Then its clock no longer counts.
        guard microphone.isRecording else { finish(because: microphone.isOutOfSpace ? .deviceFull : .interrupted); return }
        time = microphone.time
        if camera != nil { isFilmStopped = filming?.hasStopped ?? true }
        if !isFilmNoted, let take, let footage = filming?.footage(recordedFrom: microphone.startedAt, inputDelay: AVAudioSession.sharedInstance().inputLatency) {
            isFilmNoted = true
            try? store.note(footage, of: take)
        }
        levels.append(microphone.level)
        if levels.count > 240 { levels.removeFirst(levels.count - 240) }
        if time >= longest { finish(because: .fullLength) }
    }

    /// A call, an alarm or another app can take the microphone away. What was sung so far becomes a take.
    private func watchForInterruptions() {
        let center = NotificationCenter.default
        observers.append(center.addObserver(forName: AVAudioSession.interruptionNotification, object: nil, queue: .main) { [weak self] note in
            let began = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt == AVAudioSession.InterruptionType.began.rawValue
            if began { MainActor.assumeIsolated { self?.finish(because: .interrupted) } }
        })
        observers.append(center.addObserver(forName: AVAudioSession.mediaServicesWereResetNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.finish(because: .interrupted) }
        })
    }

    private func finish(because reason: Problem?) {
        guard phase == .recording, var take else { return }
        let began = microphone.startedAt, delay = AVAudioSession.sharedInstance().inputLatency
        microphone.stop()
        ticker?.cancel()
        observers.forEach { NotificationCenter.default.removeObserver($0) }
        observers = []
        UIApplication.shared.isIdleTimerDisabled = false
        guard let audio = try? store.audioURL(of: take), WAVFile.holdsSound(audio) else {
            endFilm()
            discardEmptyTake()
            phase = .empty
            return
        }
        // A recorder that was stopped by force leaves a header without a length.
        _ = try? WAVFile.repair(url: audio)
        take.duration = AudioImporter.duration(of: audio)
        // Without a document the recording is still found by the library, so a failed save loses nothing.
        try? store.save(take)
        let isFilmCut = camera != nil && (filming?.hasStopped ?? true)
        guard let filming else { camera?.close(); phase = .finished(take, reason ?? (isFilmCut ? .filmStopped : nil)); return }
        phase = .saving
        Task {
            take.footage = await filming.finish(recordedFrom: began, inputDelay: delay)
            if take.footage != nil { try? store.save(take) }
            camera?.close()
            phase = .finished(take, reason ?? (isFilmCut || take.footage == nil ? .filmStopped : nil))
        }
    }

    private func endFilm() {
        guard let camera else { return }
        Task { _ = await camera.stop(); camera.close() }
    }

    /// Removes the folder of a recording that never held any sound. A file with sound in it always stays.
    private func discardEmptyTake() {
        if let take, let audio = try? store.audioURL(of: take), !WAVFile.holdsSound(audio) { try? store.delete(take) }
        take = nil
    }
}
