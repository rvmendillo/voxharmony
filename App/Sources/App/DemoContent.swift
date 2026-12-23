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
            if options.demo { try addDemoTakes(to: store) }
            #endif
            return TakeLibrary(store: store)
        } catch {
            // Without its folder the app cannot keep anything. This happens only when the device is full or damaged.
            fatalError("The take folder could not be opened: \(error)")
        }
    }

    #if DEBUG || targetEnvironment(simulator)
    private static func addDemoTakes(to store: TakeStore) throws {
        let sung = SyntheticVoice().sing(Melody.mary.sung()).audio
        var (take, audio) = try store.prepare(name: "Mary Had a Little Lamb", origin: .recorded, fileExtension: "wav")
        try WAVFile.write(sung, to: audio)
        take.duration = sung.duration
        try store.save(take)
        // What 0.3.0 left behind. The system reads the sound inside, whatever the ending says.
        try WAVFile.write(sung.slice(from: 0, count: 200_000), to: store.root.appendingPathComponent("Vocal-20260904-025901.wav"))
    }
    #endif
}
