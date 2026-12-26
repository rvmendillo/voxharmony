import AVFoundation
import VoxCore
#if DEBUG || targetEnvironment(simulator)
import VoxDemo
#endif

/// What the recording screen needs from a microphone. Tests and screenshots use a stand-in.
@MainActor
protocol Microphone: AnyObject {
    func askForAccess() async -> Bool
    func start(writingTo url: URL) throws
    func stop()
    /// False once the recorder has stopped, also when nobody asked it to.
    var isRecording: Bool { get }
    /// Seconds recorded so far.
    var time: Double { get }
    /// Current level, 0 to 1, where 1 is the loudest the device can record.
    var level: Float { get }
    /// When the first sample came in, in seconds of the device's clock. Nil when nobody measured it.
    var startedAt: Double? { get }
    /// True when it stopped because nothing more could be written.
    var isOutOfSpace: Bool { get }
    /// The last moments of sound, for a pitch that is shown while the singer sings. `end` is when its last sample came in, on
    /// the clock of the device. Sound comes in blocks, so that can be a tenth of a second ago.
    func latest(_ seconds: Double) -> (sound: [Float], sampleRate: Double, end: Double)?
    /// True while the singer hears the own voice.
    var isPlayingBack: Bool { get }
    /// How the singer hears the own voice in wired headphones. Counts from the next start.
    func play(back monitor: VoiceMonitor)
}

/// The own voice in the headphones, while it is sung (E11-REQ-13). It is never recorded with the effect, so everything can be
/// changed afterwards.
enum VoiceMonitor: String, CaseIterable, Identifiable, Sendable {
    case off = "Off", plain = "Plain", room = "Room", hall = "Hall", echo = "Echo"
    var id: Self { self }

    /// The effect that the take starts with, so that it sounds as it did in the headphones.
    var effect: EffectChoice? {
        switch self {
        case .off, .plain: nil
        case .room: EffectChoice(id: "studio-room")
        case .hall: EffectChoice(id: "great-hall")
        case .echo: EffectChoice(id: "dream")
        }
    }

    /// Only with a wire. Without one the voice comes back too late, and a speaker would howl.
    static var isPossible: Bool {
        let outputs = AVAudioSession.sharedInstance().currentRoute.outputs
        return !outputs.isEmpty && outputs.allSatisfy { [.headphones, .usbAudio].contains($0.portType) }
    }
}

extension Microphone {
    var startedAt: Double? { nil }
    var isOutOfSpace: Bool { false }
    var isPlayingBack: Bool { false }
    func latest(_ seconds: Double) -> (sound: [Float], sampleRate: Double, end: Double)? { nil }
    func play(back monitor: VoiceMonitor) {}
}

extension Notification.Name {
    /// Sent before the microphone opens, so that nothing plays into the recording.
    static let voxWillRecord = Notification.Name("VoxHarmony.willRecord")
}

enum AudioSession {
    /// Sound for listening. Plays when the ring switch is off.
    static func listen() throws {
        let session = AVAudioSession.sharedInstance()
        try session.setCategory(.playback, mode: .default)
        // Hearing the own voice needs short blocks. A song with many tracks needs time.
        try? session.setPreferredIOBufferDuration(0.023)
        try session.setActive(true)
    }

    /// The built-in or wired microphone, without the system's voice processing. A Bluetooth headset can still play,
    /// but its microphone is not used, because it cuts everything above telephone quality.
    static func record() throws {
        let session = AVAudioSession.sharedInstance()
        try session.setCategory(.playAndRecord, mode: .measurement, options: [.defaultToSpeaker, .allowBluetoothA2DP])
        try session.setPreferredSampleRate(48_000)
        // As for listening. Who hears the own voice asks for less afterwards.
        try? session.setPreferredIOBufferDuration(0.023)
        try session.setActive(true)
    }
}

@MainActor
final class DeviceMicrophone: Microphone {
    private var recorder: AVAudioRecorder?

    func askForAccess() async -> Bool { await AVAudioApplication.requestRecordPermission() }

    func start(writingTo url: URL) throws {
        try AudioSession.record()
        let recorder = try AVAudioRecorder(url: url, settings: [
            AVFormatIDKey: kAudioFormatLinearPCM, AVSampleRateKey: 48_000, AVNumberOfChannelsKey: 1,
            AVLinearPCMBitDepthKey: 24, AVLinearPCMIsFloatKey: false, AVLinearPCMIsBigEndianKey: false,
        ])
        recorder.isMeteringEnabled = true
        guard recorder.record() else { throw RecordingSession.Failure.couldNotStart }
        self.recorder = recorder
    }

    func stop() {
        recorder?.stop()
        recorder = nil
    }

    var isRecording: Bool { recorder?.isRecording ?? false }
    var time: Double { recorder?.currentTime ?? 0 }

    var level: Float {
        guard let recorder else { return 0 }
        recorder.updateMeters()
        return pow(10, recorder.peakPower(forChannel: 0) / 20)
    }
}

/// Records while music plays, and knows exactly when it began (E09-REQ-14).
@MainActor
final class SongMicrophone: Microphone {
    /// A new one for each recording. One that failed, or that lost the audio service of the system, must not spoil the next.
    private var engine = AVAudioEngine()
    private var sink: Sink?
    private var monitor = VoiceMonitor.off
    /// The way back into the headphones: its volume, an echo and a room.
    private var returnPath: (volume: AVAudioMixerNode, echo: AVAudioUnitDelay, room: AVAudioUnitReverb)?
    private var observer: (any NSObjectProtocol)?

    /// Writes what comes in. The system calls it on a thread of its own.
    private final class Sink: @unchecked Sendable {
        private let lock = NSLock()
        private var file: AVAudioFile?
        private let block: AVAudioPCMBuffer
        private var frames = 0, peak: Float = 0, first: Double?, hasFailed = false
        /// The last tenth of a second, and a little more.
        private var recent: [Float] = [], end = 0.0
        let rate: Double

        init(_ url: URL, _ format: AVAudioFormat) throws {
            guard let mono = AVAudioFormat(standardFormatWithSampleRate: format.sampleRate, channels: 1),
                  let block = AVAudioPCMBuffer(pcmFormat: mono, frameCapacity: 65_536) else { throw RecordingSession.Failure.couldNotStart }
            self.block = block
            rate = format.sampleRate
            file = try AVAudioFile(forWriting: url, settings: [
                AVFormatIDKey: kAudioFormatLinearPCM, AVSampleRateKey: format.sampleRate, AVNumberOfChannelsKey: 1,
                AVLinearPCMBitDepthKey: 24, AVLinearPCMIsFloatKey: false, AVLinearPCMIsBigEndianKey: false,
            ], commonFormat: .pcmFormatFloat32, interleaved: false)
        }

        func take(_ sound: AVAudioPCMBuffer, _ time: AVAudioTime) {
            guard let x = sound.floatChannelData?[0], let y = block.floatChannelData?[0] else { return }
            let count = min(Int(sound.frameLength), Int(block.frameCapacity))
            lock.lock()
            defer { lock.unlock() }
            guard let file, count > 0, !hasFailed else { return }
            if first == nil { first = time.isHostTimeValid ? AVAudioTime.seconds(forHostTime: time.hostTime) : nil }
            y.update(from: x, count: count)
            block.frameLength = AVAudioFrameCount(count)
            peak = (0..<count).reduce(Float(0)) { max($0, abs(x[$1])) }
            recent.append(contentsOf: UnsafeBufferPointer(start: x, count: count))
            if recent.count > 65_536 { recent.removeFirst(recent.count - 32_768) }
            if time.isHostTimeValid { end = AVAudioTime.seconds(forHostTime: time.hostTime) + Double(count) / rate }
            // A full disk ends the recording. What is written already stays.
            do { try file.write(from: block); frames += count } catch { hasFailed = true }
        }

        func latest(_ seconds: Double) -> (sound: [Float], sampleRate: Double, end: Double)? {
            lock.lock()
            defer { lock.unlock() }
            let count = Int(seconds * rate)
            return recent.count >= count ? (Array(recent.suffix(count)), rate, end) : nil
        }

        func close() { lock.lock(); file = nil; lock.unlock() }
        var state: (frames: Int, peak: Float, first: Double?, hasFailed: Bool) { lock.lock(); defer { lock.unlock() }; return (frames, peak, first, hasFailed) }
    }

    func askForAccess() async -> Bool { await AVAudioApplication.requestRecordPermission() }

    func start(writingTo url: URL) throws {
        stop()
        engine = AVAudioEngine()
        do { try open(url) } catch { stop(); throw error }
    }

    private func open(_ url: URL) throws {
        try AudioSession.record()
        let input = engine.inputNode, format = input.outputFormat(forBus: 0)
        guard format.sampleRate > 0, format.channelCount > 0 else { throw RecordingSession.Failure.couldNotStart }
        let sink = try Sink(url, format)
        Self.listen(input, format, sink)
        self.sink = sink
        if monitor != .off, VoiceMonitor.isPossible { playBack(input, format) }
        engine.prepare()
        try engine.start()
    }

    func play(back monitor: VoiceMonitor) { self.monitor = monitor }

    func latest(_ seconds: Double) -> (sound: [Float], sampleRate: Double, end: Double)? { sink?.latest(seconds) }
    var isPlayingBack: Bool { returnPath != nil }
    var isOutOfSpace: Bool { sink?.state.hasFailed == true }

    /// Sends the voice on into the headphones, with as little delay as the device allows.
    private func playBack(_ input: AVAudioInputNode, _ format: AVAudioFormat) {
        try? AVAudioSession.sharedInstance().setPreferredIOBufferDuration(0.005)
        let volume = AVAudioMixerNode(), echo = AVAudioUnitDelay(), room = AVAudioUnitReverb()
        [volume, echo, room].forEach { engine.attach($0) }
        engine.connect(input, to: volume, format: format)
        let stereo = AVAudioFormat(standardFormatWithSampleRate: format.sampleRate, channels: 2)
        engine.connect(volume, to: echo, format: stereo)
        engine.connect(echo, to: room, format: stereo)
        engine.connect(room, to: engine.mainMixerNode, format: stereo)
        echo.delayTime = 0.28; echo.feedback = 32; echo.lowPassCutoff = 6_000
        echo.wetDryMix = monitor == .echo ? 30 : 0
        room.loadFactoryPreset(monitor == .hall ? .largeHall2 : .mediumRoom)
        room.wetDryMix = monitor == .hall ? 38 : monitor == .room ? 24 : monitor == .echo ? 18 : 0
        returnPath = (volume, echo, room)
        // When the headphones are pulled out, the speaker must not send the voice into the microphone.
        observer = NotificationCenter.default.addObserver(forName: AVAudioSession.routeChangeNotification, object: nil, queue: nil) { _ in
            volume.outputVolume = VoiceMonitor.isPossible ? 1 : 0
        }
    }

    /// Outside the main actor, because the block runs on a thread of the system.
    private nonisolated static func listen(_ input: AVAudioInputNode, _ format: AVAudioFormat, _ sink: Sink) {
        input.installTap(onBus: 0, bufferSize: 2_048, format: format) { sound, time in sink.take(sound, time) }
    }

    func stop() {
        // An engine that was never opened has not asked for the microphone, and must not do so now.
        if sink != nil { engine.inputNode.removeTap(onBus: 0) }
        engine.stop()
        sink?.close()
        if let observer { NotificationCenter.default.removeObserver(observer) }
        observer = nil
        if let returnPath { [returnPath.volume, returnPath.echo, returnPath.room].forEach { engine.detach($0) } }
        returnPath = nil
    }

    var isRecording: Bool { engine.isRunning && sink?.state.hasFailed != true }
    var time: Double { sink.map { Double($0.state.frames) / max(1, $0.rate) } ?? 0 }
    var level: Float { sink?.state.peak ?? 0 }
    var startedAt: Double? { sink?.state.first }
}

#if DEBUG || targetEnvironment(simulator)
/// Records the synthetic voice, for a simulator without a microphone.
@MainActor
final class DemoMicrophone: Microphone {
    var allowsAccess = true
    /// Behaves like a recorder that the system ended by force: it stops by itself and leaves a header without lengths.
    var breaksAfter: Double?
    /// Runs faster than life, so tests do not wait.
    var speed = 1.0
    /// Says that its first sample came in so much later.
    var isLateBy = 0.0
    private var started: Date?
    private var url: URL?
    let voice = SyntheticVoice().sing(Song.mary.sung()).audio

    func askForAccess() async -> Bool { allowsAccess }

    func start(writingTo url: URL) throws {
        self.url = url
        started = Date()
        startedAt = AVAudioTime.seconds(forHostTime: mach_absolute_time()) + isLateBy
    }

    func stop() {
        if let url {
            var file = WAVFile.encode(voice.slice(from: 0, count: Int(time * voice.sampleRate)))
            if breaksAfter != nil { file.replaceSubrange(40..<44, with: [0, 0, 0, 0]) }
            try? file.write(to: url)
        }
        started = nil
        url = nil
    }

    func latest(_ seconds: Double) -> (sound: [Float], sampleRate: Double, end: Double)? {
        let count = Int(seconds * voice.sampleRate), end = Int(time * voice.sampleRate)
        return end >= count ? (voice.slice(from: end - count, count: count).channels[0], voice.sampleRate, AVAudioTime.seconds(forHostTime: mach_absolute_time())) : nil
    }

    private(set) var isPlayingBack = false
    func play(back monitor: VoiceMonitor) { isPlayingBack = monitor != .off }

    var startedAt: Double?
    var isRecording: Bool { started != nil && time < breaksAfter ?? .infinity }
    var time: Double { started.map { min(voice.duration, breaksAfter ?? .infinity, Date().timeIntervalSince($0) * speed) } ?? 0 }

    var level: Float {
        voice.slice(from: Int((time - 0.05) * voice.sampleRate), count: Int(0.05 * voice.sampleRate)).peak
    }
}
#endif
