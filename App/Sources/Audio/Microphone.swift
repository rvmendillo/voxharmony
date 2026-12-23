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
    let voice = SyntheticVoice().sing(Melody.mary.sung()).audio

    func askForAccess() async -> Bool { allowsAccess }

    func start(writingTo url: URL) throws {
        self.url = url
        started = Date()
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

    var isRecording: Bool { started != nil && time < breaksAfter ?? .infinity }
    var time: Double { started.map { min(voice.duration, breaksAfter ?? .infinity, Date().timeIntervalSince($0) * speed) } ?? 0 }

    var level: Float {
        voice.slice(from: Int((time - 0.05) * voice.sampleRate), count: Int(0.05 * voice.sampleRate)).peak
    }
}
#endif
