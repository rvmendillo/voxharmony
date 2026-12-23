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
        let with = await Listening.listen(to: sound).analysis, without = Listener.listen(to: sound)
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
        let paces = await Machine.paces("listening to 60 s") { heard = await Listening.listen(to: minute).analysis }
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

    /// What is stored is used, and not found out again.
    func testAStoredAnalysisIsRead() async throws {
        let sound = DemoTakes.solo(), take = try add(sound)
        var marked = await TakeLibrary(store: store).analysis(of: take, audio: sound)
        marked.tuning = 12.5
        try store.save(marked, of: take)
        let again = await TakeLibrary(store: store).analysis(of: take, audio: sound)
        XCTAssertEqual(again.tuning, 12.5)
    }

    /// E02-REQ-08.
    func testAModelThatCannotRunOnlyCostsTheWarning() async {
        let sound = DemoTakes.solo(), with = await Listening.listen(to: sound)
        let without = await Listening.listen(to: sound) { throw NoteModel.Failure.missing }
        XCTAssertEqual(with.analysis.notes, without.analysis.notes)
        XCTAssertFalse(without.analysis.hasSeveralVoices)
        XCTAssertTrue(with.isWorthKeeping)
        XCTAssertFalse(without.isWorthKeeping, "next time the model is asked again")
    }

    /// Files of any rate become 48 kHz, in full length and in tune.
    func testFilesOfEveryRateAreRead() throws {
        for rate in [8_000.0, 16_000, 22_050, 44_100, 48_000, 96_000, 192_000] {
            let turn = 2 * Double.pi * 440 / rate, tone = (0..<Int(1.5 * rate)).map { (n: Int) -> Float in 0.4 * Float(sin(turn * Double(n))) }
            let url = FileManager.default.temporaryDirectory.appendingPathComponent("rate-\(UUID().uuidString).wav")
            defer { try? FileManager.default.removeItem(at: url) }
            try WAVFile.write(AudioSamples(sampleRate: rate, channels: [tone, tone.map { $0 / 2 }]), to: url)
            let read = try AudioImporter.read(url)
            XCTAssertEqual(read.sampleRate, rate == 44_100 ? 44_100 : 48_000)
            XCTAssertEqual(read.duration, 1.5, accuracy: 0.002, "\(rate)")
            let middle = read.channels[0][10_000..<58_000], up = zip(middle, middle.dropFirst()).filter { $0 < 0 && $1 >= 0 }.count
            XCTAssertEqual(Double(up) * read.sampleRate / 48_000, 440, accuracy: 2, "\(rate)")
            XCTAssertEqual(middle.max()!, 0.4, accuracy: 0.01); XCTAssertEqual(read.channels[1][10_000..<58_000].max()!, 0.2, accuracy: 0.01)
        }
    }

    /// VoiceOver moves a slider and never says that it has let go.
    func testAnUnfinishedChangeIsSavedToo() async throws {
        let take = try add(DemoTakes.noise()), library = TakeLibrary(store: store)
        library.change(take.id, isDone: false) { $0.leadStrip = Strip(level: 0.2) }
        XCTAssertEqual(library.takes.first?.leadStrip?.level, 0.2)
        XCTAssertNil(store.load().first?.leadStrip, "not at every step of the finger")
        try await Task.sleep(for: .milliseconds(1_600))
        XCTAssertEqual(store.load().first?.leadStrip?.level, 0.2)
        library.change(take.id, isDone: false) { $0.leadStrip = Strip(level: 0.3) }
        library.saveChanges()
        XCTAssertEqual(store.load().first?.leadStrip?.level, 0.3)
        library.change(take.id, isDone: false) { $0.leadStrip = Strip(level: 0.4) }
        library.change(take.id) { _ in }
        XCTAssertEqual(store.load().first?.leadStrip?.level, 0.4)
    }

    func testDeletingATakeDeletesItsExports() throws {
        let take = try add(DemoTakes.noise()), library = TakeLibrary(store: store)
        let old = try Exporter.freshFolder(), folder = try Exporter.freshFolder()
        XCTAssertFalse(FileManager.default.fileExists(atPath: old.path))
        try Data("x".utf8).write(to: folder.appendingPathComponent("Take.wav"))
        library.delete(take)
        XCTAssertFalse(FileManager.default.fileExists(atPath: folder.path))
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
        let heard = await Listening.listen(to: DemoTakes.noise()).analysis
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
