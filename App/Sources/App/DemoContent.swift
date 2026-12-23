import Foundation
import VoxCore
#if DEBUG || targetEnvironment(simulator)
import VoxDemo
#endif

extension TakeLibrary {
    /// Opens the singer's library, or a temporary one for tests and screenshots.
    static func start(_ options: LaunchOptions) -> TakeLibrary {
        let files = FileManager.default
        var root = files.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("VoxHarmony", isDirectory: true)
        if options.freshLibrary || options.keepLibrary {
            root = files.temporaryDirectory.appendingPathComponent("VoxHarmony-demo", isDirectory: true)
            if options.freshLibrary { try? files.removeItem(at: root) }
        }
        do {
            let store = try TakeStore(root: root)
            #if DEBUG || targetEnvironment(simulator)
            if options.demo { try DemoTakes.add(to: store, hard: options.hardTakes) }
            #endif
            return TakeLibrary(store: store)
        } catch {
            // Without its folder the app cannot keep anything. This happens only when the device is full or damaged.
            fatalError("The take folder could not be opened: \(error)")
        }
    }
}

#if DEBUG || targetEnvironment(simulator)
/// Takes for tests and screenshots, sung by the synthetic voice.
enum DemoTakes {
    static func add(to store: TakeStore, hard: Bool) throws {
        let sung = solo()
        try add(sung, named: "Mary Had a Little Lamb", to: store)
        // What 0.3.0 left behind. The system reads the sound inside, whatever the ending says.
        try WAVFile.write(sung.slice(from: 0, count: 200_000), to: store.root.appendingPathComponent("Vocal-20260904-025901.wav"))
        guard hard else { return }
        try add(three(), named: "Three voices", to: store)
        try add(noise(), named: "Only noise", to: store)
    }

    private static func add(_ sound: AudioSamples, named name: String, to store: TakeStore) throws {
        var (take, audio) = try store.prepare(name: name, origin: .recorded, fileExtension: "wav")
        try WAVFile.write(sound, to: audio)
        take.duration = sound.duration
        try store.save(take)
    }

    static func solo() -> AudioSamples { SyntheticVoice().sing(Song.mary.sung()).audio }

    /// The tune with a voice a fifth above and one a fourth below.
    static func three() -> AudioSamples {
        var sum = AudioSamples(sampleRate: 44_100, channels: [[]])
        for (i, step) in [0, 7, -5].enumerated() {
            var voice = SyntheticVoice()
            voice.seed = UInt64(i + 1); voice.peak = 0.3
            let sung = voice.sing(Array(Song.mary.sung(transposedBy: step).prefix(13))).audio.channels[0]
            if sum.channels[0].isEmpty { sum.channels[0] = sung } else { for k in 0..<min(sung.count, sum.frameCount) { sum.channels[0][k] += sung[k] } }
        }
        return sum
    }

    static func noise() -> AudioSamples {
        var random = SeededRandom(seed: 7)
        return AudioSamples(sampleRate: 44_100, channels: [(0..<176_400).map { _ in Float(random.unit() - 0.5) * 0.2 }])
    }
}
#endif
