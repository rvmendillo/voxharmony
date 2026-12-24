import XCTest
import VoxCore
import VoxDemo
@testable import VoxHarmony

/// Beats, instruments and backings in the open song (E10).
@MainActor
final class PartsTests: XCTestCase {
    private var folder: URL!
    private var library: TakeLibrary!

    override func setUp() async throws {
        folder = FileManager.default.temporaryDirectory.appendingPathComponent("parts-\(UUID().uuidString)", isDirectory: true)
        library = TakeLibrary(store: try TakeStore(root: folder.appendingPathComponent("VoxHarmony", isDirectory: true)))
    }

    override func tearDown() async throws { try? FileManager.default.removeItem(at: folder) }

    private func current() throws -> Take { try XCTUnwrap(library.takes.first) }

    private func wait(_ what: String, _ isDone: () -> Bool) async throws {
        for _ in 0..<600 where !isDone() { try await Task.sleep(for: .milliseconds(50)) }
        XCTAssertTrue(isDone(), what)
    }

    func testBeatInstrumentAndBackingPlay() async throws {
        XCTAssertNotNil(SoundBank.font, "the sounds are in the app")
        let sound = DemoTakes.solo()
        var (take, audio) = try library.store.prepare(name: "Song", origin: .recorded, fileExtension: "wav")
        try WAVFile.write(sound, to: audio)
        take.duration = sound.duration
        try library.store.save(take)
        library.add(take)
        let model = StudioModel()
        await model.open(take, in: library)
        try await wait("voices") { !model.isSinging }
        library.change(take.id) {
            $0.addTrack(Track(name: "Beat", drums: DrumPart()))
            $0.addTrack(Track(name: "Oohs", backing: Backing(id: "oohs")))
            $0.addTrack(Track(name: "Piano", part: InstrumentPart(program: 0, notes: [PartNote(beat: 0, length: 2, midi: 60)])))
        }
        model.update(try current())
        try await wait("three tracks") { model.mixer?.trackCount == 3 }
        let mixer = try XCTUnwrap(model.mixer)
        for i in 0..<3 { XCTAssertGreaterThan(mixer.trackStem(i, model.controls).rms, 0.001, "\(i)") }
        let oohs = mixer.trackStem(1, model.controls), beat = mixer.trackStem(0, model.controls)
        // Another first chord changes the backing and leaves the beat alone.
        let source = model.chords.source(nil), first = try XCTUnwrap(model.chords.chords(nil).first)
        library.change(take.id) { take in
            var choice = ChordChoice()
            choice.put(Chord(9, .minor), from: first.start, to: first.end, in: source)
            take.chordChoice = choice
        }
        model.update(try current())
        try await wait("the new chord") { model.mixer !== mixer && !model.tracks.isWorking && !model.isSinging }
        XCTAssertNotEqual(try XCTUnwrap(model.mixer).trackStem(1, model.controls), oohs)
        XCTAssertEqual(try XCTUnwrap(model.mixer).trackStem(0, model.controls), beat)
        // A slower tempo makes the beat slower.
        library.change(take.id) { $0.chosenBeat = BeatChoice(beatsPerMinute: 60) }
        model.update(try current())
        try await wait("the new tempo") { !model.tracks.isWorking && model.mixer.map { $0.trackStem(0, model.controls) != beat } == true }
    }

    func testAMIDIFileBringsItsParts() throws {
        let (take, audio) = try library.store.prepare(name: "Song", origin: .recorded, fileExtension: "wav")
        try WAVFile.write(AudioSamples(sampleRate: 44_100, channels: [[Float](repeating: 0.1, count: 44_100)]), to: audio)
        try library.store.save(take)
        library.add(take)
        let url = folder.appendingPathComponent("song.midi-file")
        try MIDIFile(parts: [.init(name: "Tune", program: 73, notes: [PartNote(beat: 0, length: 1, midi: 72)]), .init(name: "Drums", program: 0, isDrums: true, notes: [PartNote(beat: 0, length: 1, midi: 36)])]).data().write(to: url)
        library.addMIDI(from: url, to: take.id)
        XCTAssertEqual(try current().trackList.map(\.name), ["Tune", "Drums"])
        XCTAssertEqual(try current().trackList[1].part?.isDrums, true)
        try Data("nothing".utf8).write(to: url)
        library.addMIDI(from: url, to: take.id)
        XCTAssertEqual(library.problem, .noMIDI)
    }
}
