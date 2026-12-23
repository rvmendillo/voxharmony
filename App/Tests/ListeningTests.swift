import XCTest
import VoxCore
import VoxDemo
@testable import VoxHarmony

/// Listening with the real model, and what the app keeps of it.
@MainActor
final class ListeningTests: XCTestCase {
    private var folder: URL!
    private var store: TakeStore!

    override func setUp() async throws {
        folder = FileManager.default.temporaryDirectory.appendingPathComponent("listening-\(UUID().uuidString)", isDirectory: true)
        store = try TakeStore(root: folder)
    }

    override func tearDown() async throws { try? FileManager.default.removeItem(at: folder) }

    private func add(_ sound: AudioSamples, named name: String = "Take") throws -> Take {
        var (take, audio) = try store.prepare(name: name, origin: .recorded, fileExtension: "wav")
        try WAVFile.write(sound, to: audio)
        take.duration = sound.duration
        try store.save(take)
        return take
    }

    /// The model runs, and tells one voice from three (E02-REQ-06).
    func testTheModelHearsOneVoiceAndThree() async throws {
        let one = Listener.analysisSound(DemoTakes.solo()), three = Listener.analysisSound(DemoTakes.three())
        let model = try NoteModel()
        let heard = try model.notes(in: one)
        XCTAssertGreaterThan(heard.count, 20)
        XCTAssertFalse(Listener.listen(to: one, trace: PitchTracker.trace(one), events: heard).hasSeveralVoices)
        XCTAssertTrue(Listener.listen(to: three, trace: PitchTracker.trace(three), events: try model.notes(in: three)).hasSeveralVoices)
        XCTAssertEqual(try model.notes(in: [Float](repeating: 0, count: 22_050)).count, 0)
        // A few windows from all over the take tell the same.
        XCTAssertFalse(Listener.listen(to: one, trace: PitchTracker.trace(one), events: try model.notes(in: one, mostWindows: 4)).hasSeveralVoices)
        XCTAssertTrue(Listener.listen(to: three, trace: PitchTracker.trace(three), events: try model.notes(in: three, mostWindows: 4)).hasSeveralVoices)
    }

    /// The same tune with and without the model (E02-REQ-08).
    func testTheMelodyIsFoundWithoutTheModel() async throws {
        let sound = DemoTakes.solo()
        let with = await Listening.listen(to: sound), without = Listener.listen(to: sound)
        let sung = Song.mary.notes.compactMap(\.midi)
        XCTAssertEqual(with.notes.map(\.midi), sung)
        XCTAssertEqual(without.keys.first?.key, Song.mary.key)
        func joined(_ v: [Int]) -> [Int] { v.enumerated().filter { $0.offset == 0 || v[$0.offset - 1] != $0.element }.map(\.element) }
        XCTAssertEqual(joined(without.notes.map(\.midi)), joined(sung))
    }

    /// E02-REQ-09 and OKR-7, measured where it runs.
    func testAMinuteIsHeardInTime() async throws {
        let song = DemoTakes.solo().channels[0]
        let minute = AudioSamples(sampleRate: 44_100, channels: [Array((song + song + song + song).prefix(60 * 44_100))])
        var heard: Analysis?
        // 16 paces without the note model. A phone needs less than 0.1 s for a pace.
        let paces = await Machine.paces("listening to 60 s") { heard = await Listening.listen(to: minute) }
        XCTAssertGreaterThan(heard?.notes.count ?? 0, 70)
        XCTAssertLessThan(paces, 60)
    }

    func testATakeIsHeardOnceAndTheChoicesStay() async throws {
        let sound = DemoTakes.solo(), take = try add(sound)
        let library = TakeLibrary(store: store)
        async let first = library.analysis(of: take, audio: sound)
        async let second = library.analysis(of: take, audio: sound) // the singer left and came back
        let (a, b) = await (first, second)
        XCTAssertEqual(a, b)
        let kept = try XCTUnwrap(store.analysis(of: take))
        XCTAssertEqual(kept.notes, a.notes)

        library.change(take.id) { $0.chosenKey = Key(tonic: 7, mode: .major); $0.chosenBeat = BeatChoice(beatsPerMinute: 88) }
        let after = TakeLibrary(store: store)
        let opened = try XCTUnwrap(after.takes.first)
        try FileManager.default.removeItem(at: store.folder(of: take).appendingPathComponent("analysis.json"))
        let again = await after.analysis(of: opened, audio: sound)
        XCTAssertEqual(opened.key(again)?.name, "G major")
        XCTAssertEqual(try XCTUnwrap(opened.beats(again)).beatsPerMinute, 88, accuracy: 1e-9)
    }

    /// Listening goes on in the background. A take that is deleted meanwhile stays deleted.
    func testADeletedTakeLeavesNothingBehind() async throws {
        let sound = DemoTakes.solo(), take = try add(sound)
        let library = TakeLibrary(store: store)
        async let heard = library.analysis(of: take, audio: sound)
        await Task.yield()
        library.delete(take)
        _ = await heard
        XCTAssertFalse(FileManager.default.fileExists(atPath: store.folder(of: take).path))
    }

    func testNoiseHasNoMelody() async {
        let heard = await Listening.listen(to: DemoTakes.noise())
        XCTAssertFalse(heard.hasMelody)
        XCTAssertTrue(heard.keys.isEmpty)
        XCTAssertNil(heard.beats)
    }

    func testTheStudioOpensATake() async throws {
        let take = try add(DemoTakes.solo()), library = TakeLibrary(store: store), model = StudioModel()
        await model.open(take, in: library)
        XCTAssertEqual(model.phase, .ready)
        XCTAssertEqual(model.analysis?.notes.count, Song.mary.notes.count)
        XCTAssertEqual(model.player.duration, try XCTUnwrap(take.duration), accuracy: 0.001)
        let damaged = try add(DemoTakes.noise(), named: "Damaged")
        try Data("no sound".utf8).write(to: store.audioURL(of: damaged))
        let other = StudioModel()
        await other.open(damaged, in: library)
        XCTAssertEqual(other.phase, .unreadable)
    }
}
