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
}

extension Microphone {
    var startedAt: Double? { nil }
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
        try session.setActive(true)
    }

    /// The built-in or wired microphone, without the system's voice processing. A Bluetooth headset can still play,
    /// but its microphone is not used, because it cuts everything above telephone quality.
    static func record() throws {
        let session = AVAudioSession.sharedInstance()
        try session.setCategory(.playAndRecord, mode: .measurement, options: [.defaultToSpeaker, .allowBluetoothA2DP])
        try session.setPreferredSampleRate(48_000)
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
    private let engine = AVAudioEngine()
    private var sink: Sink?

    /// Writes what comes in. The system calls it on a thread of its own.
    private final class Sink: @unchecked Sendable {
        private let lock = NSLock()
        private var file: AVAudioFile?
        private let block: AVAudioPCMBuffer
        private var frames = 0, peak: Float = 0, first: Double?, hasFailed = false

        init(_ url: URL, _ format: AVAudioFormat) throws {
            guard let mono = AVAudioFormat(standardFormatWithSampleRate: format.sampleRate, channels: 1),
                  let block = AVAudioPCMBuffer(pcmFormat: mono, frameCapacity: 65_536) else { throw RecordingSession.Failure.couldNotStart }
            self.block = block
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
            // A full disk ends the recording. What is written already stays.
            do { try file.write(from: block); frames += count } catch { hasFailed = true }
        }

        func close() { lock.lock(); file = nil; lock.unlock() }
        var state: (frames: Int, peak: Float, first: Double?, hasFailed: Bool) { lock.lock(); defer { lock.unlock() }; return (frames, peak, first, hasFailed) }
    }

    func askForAccess() async -> Bool { await AVAudioApplication.requestRecordPermission() }

    func start(writingTo url: URL) throws {
        try AudioSession.record()
        let input = engine.inputNode, format = input.outputFormat(forBus: 0)
        guard format.sampleRate > 0, format.channelCount > 0 else { throw RecordingSession.Failure.couldNotStart }
        let sink = try Sink(url, format)
        Self.listen(input, format, sink)
        self.sink = sink
        engine.prepare()
        try engine.start()
    }

    /// Outside the main actor, because the block runs on a thread of the system.
    private nonisolated static func listen(_ input: AVAudioInputNode, _ format: AVAudioFormat, _ sink: Sink) {
        input.installTap(onBus: 0, bufferSize: 2_048, format: format) { sound, time in sink.take(sound, time) }
    }

    func stop() {
        engine.inputNode.removeTap(onBus: 0)
        engine.stop()
        sink?.close()
    }

    var isRecording: Bool { engine.isRunning && sink?.state.hasFailed != true }
    var time: Double { Double(sink?.state.frames ?? 0) / max(1, engine.inputNode.outputFormat(forBus: 0).sampleRate) }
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
    private var started: Date?
    private var url: URL?
    let voice = SyntheticVoice().sing(Song.mary.sung()).audio

    func askForAccess() async -> Bool { allowsAccess }

    func start(writingTo url: URL) throws {
        self.url = url
        started = Date()
        startedAt = AVAudioTime.seconds(forHostTime: mach_absolute_time())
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

    var startedAt: Double?
    var isRecording: Bool { started != nil && time < breaksAfter ?? .infinity }
    var time: Double { started.map { min(voice.duration, breaksAfter ?? .infinity, Date().timeIntervalSince($0) * speed) } ?? 0 }

    var level: Float {
        voice.slice(from: Int((time - 0.05) * voice.sampleRate), count: Int(0.05 * voice.sampleRate)).peak
    }
}
#endif
