import XCTest
import VoxCore
import VoxDemo
@testable import VoxHarmony

/// Chords in the open take: from its melody, changed by the singer, and from a song.
@MainActor
final class ChordsTests: XCTestCase {
    private var folder: URL!
    private var library: TakeLibrary!

    override func setUp() async throws {
        folder = FileManager.default.temporaryDirectory.appendingPathComponent("chords-\(UUID().uuidString)", isDirectory: true)
        library = TakeLibrary(store: try TakeStore(root: folder.appendingPathComponent("VoxHarmony", isDirectory: true)))
    }

    override func tearDown() async throws { try? FileManager.default.removeItem(at: folder) }

    private static let voice = SyntheticVoice().sing(Array(Song.mary.sung().prefix(13))).audio

    private func open(_ sound: AudioSamples = ChordsTests.voice) async throws -> (StudioModel, Take) {
        var (take, audio) = try library.store.prepare(name: "Take", origin: .recorded, fileExtension: "wav")
        try WAVFile.write(sound, to: audio)
        take.duration = sound.duration
        try library.store.save(take)
        library.add(take)
        let model = StudioModel()
        await model.open(take, in: library)
        try await waitForVoices(model)
        return (model, take)
    }

    private func waitForVoices(_ model: StudioModel) async throws {
        for _ in 0..<400 where model.isSinging { try await Task.sleep(for: .milliseconds(50)) }
        XCTAssertFalse(model.isSinging)
    }

    /// The song as a file: a guitar and a drum, with the take in it 2.5 seconds later.
    private func band(with voice: AudioSamples? = ChordsTests.voice) throws -> URL {
        let beat = 60 / Song.mary.beatsPerMinute
        let roots = [0, 5, 7, 0], bar: Double = 4 * beat
        let chords = (0..<12).map { (k: Int) -> ChordSpan in ChordSpan(start: Double(k) * bar, end: Double(k + 1) * bar, chord: Chord(roots[k % 4])) }
        var sum = SyntheticBand.guitar(chords, beat: beat, level: 0.2)
        let drum = SyntheticBand.drum(beat: beat, seconds: Double(sum.count) / 44_100)
        for i in drum.indices { sum[i] += drum[i] }
        if let voice { for i in 0..<voice.frameCount { sum[i + 110_250] += voice.channels[0][i] } }
        let url = folder.appendingPathComponent("Band.wav")
        try WAVFile.write(AudioSamples(sampleRate: 44_100, channels: [sum]), to: url)
        return url
    }

    /// E04-REQ-02 to 04.
    func testAChangedChordChangesTheVoicesUnderIt() async throws {
        var (model, take) = try await open()
        let before = model.voices, chords = model.chords.chords(nil)
        XCTAssertEqual(model.chords.melody.progressions.count, 3)
        XCTAssertGreaterThan(chords.count, 3)
        let span = try XCTUnwrap(chords.first { $0.start > 1 && $0.chord == Chord(0) }, "a C in the middle")
        var choice = ChordChoice()
        choice.put(Chord(9, .minor), from: span.start, to: span.end, in: .melody)
        take.chordChoice = choice
        model.update(take)
        try await waitForVoices(model)
        for (new, old) in zip(model.voices, before) {
            for (a, b) in zip(new, old) where a != b { XCTAssertTrue(a.end > span.start && a.start < span.end) }
        }
        choice.isFollowed = false
        take.chordChoice = choice
        model.update(take)
        try await waitForVoices(model)
        XCTAssertEqual(model.voices, HarmonyPlanner.plan(try XCTUnwrap(model.analysis).notes, style: take.style, key: Song.mary.key), "only the scale")
    }

    /// E04-REQ-07, 08, 10 and 11.
    func testASongGivesChordsAndStaysOutOfTheExport() async throws {
        let (model, take) = try await open(), url = try band()
        model.isClicking = true
        await model.pickSong(url, in: library)
        XCTAssertNil(library.problem)
        let song = try XCTUnwrap(model.song)
        XCTAssertEqual(song.name, "Band")
        XCTAssertEqual(song.place.offset, 2.5, accuracy: 0.05)
        XCTAssertGreaterThanOrEqual(song.place.confidence, SongAligner.Place.sure)
        let kept = try XCTUnwrap(library.takes.first)
        XCTAssertEqual(kept.chordChoice?.source, .song)
        XCTAssertEqual(model.chords.chords(kept.chordChoice), model.chords.song)
        XCTAssertEqual(model.clicked, model.beats(kept), "the click follows the beats of the song")
        model.isClicking = false
        try await waitForVoices(model)

        await model.playSong(true, in: library)
        XCTAssertTrue(model.isSongPlaying)
        let mixer = try XCTUnwrap(model.mixer)
        let file = try XCTUnwrap(Exporter.export(.wav, mixer, model.controls, names: ["You"], title: "Mix", to: folder).first)
        var mix: [Float] = []
        mixer.copy().render(model.controls) { mix += $0.channels[0] }
        let exported = try AudioImporter.read(file).channels[0]
        XCTAssertEqual(exported.count, mix.count)
        XCTAssertLessThan(zip(exported, mix).map { abs($0 - $1) }.max()!, 1e-6, "the song is not in it")
        await model.playSong(false, in: library)

        // An older build kept nothing with which the chords could follow the tempo. The song is heard once more.
        var older = try XCTUnwrap(library.store.song(of: kept))
        older.evidence = nil
        try library.store.save(older, of: kept)
        let renewed = StudioModel()
        await renewed.open(kept, in: library)
        XCTAssertNotNil(renewed.song?.evidence); XCTAssertNotNil(library.store.song(of: kept)?.evidence); XCTAssertEqual(renewed.song?.place, song.place)
        renewed.close()

        // The song is still there when the take is opened again, and goes when the singer removes it.
        let again = StudioModel()
        await again.open(kept, in: library)
        XCTAssertEqual(again.song, song)
        library.change(take.id) { $0.chordChoice?.nudge = 0.3 }
        library.change(take.id) { $0.name = "Other" }
        await again.removeSong(in: library)
        XCTAssertNil(again.song); XCTAssertNil(library.store.songURL(of: take))
        XCTAssertNil(library.takes.first?.chordChoice?.source)
        // The file is gone, so Undo brings back the name and nothing of the song.
        library.undo(take.id)
        XCTAssertEqual(library.takes.first?.name, take.name); XCTAssertNil(library.takes.first?.chordChoice?.source); XCTAssertEqual(library.takes.first?.chordChoice?.nudge, 0)
        try await waitForVoices(again)
    }

    /// E04-REQ-09.
    func testASongWithoutTheSingerAsksForHelp() async throws {
        let (model, _) = try await open()
        await model.pickSong(try band(with: nil), in: library)
        XCTAssertLessThan(try XCTUnwrap(model.song).place.confidence, SongAligner.Place.sure)
        XCTAssertNotNil(model.chords.song)
        let text = folder.appendingPathComponent("words.txt")
        try Data("no sound".utf8).write(to: text)
        await model.pickSong(text, in: library)
        XCTAssertEqual(library.problem, .noSound)
        XCTAssertEqual(model.song?.name, "Band", "the song before it stays")
    }

    /// E04-REQ-12: a singer with a guitar.
    func testATakeWithAGuitarHasItsOwnChords() async throws {
        let truth = Song.mary.chordSpans(), beat = 60 / Song.mary.beatsPerMinute, sung = SyntheticVoice().sing(Song.mary.sung()).audio
        var mix = SyntheticBand.guitar(truth, beat: beat, level: 0.12)
        for i in 0..<min(mix.count, sung.frameCount) { mix[i] += 0.8 * sung.channels[0][i] }
        let (model, take) = try await open(AudioSamples(sampleRate: 44_100, channels: [mix]))
        let analysis = try XCTUnwrap(model.analysis)
        XCTAssertTrue(analysis.hasSeveralVoices)
        XCTAssertEqual(model.chords.source(take.chordChoice), .recording)
        let read = try XCTUnwrap(analysis.chords)
        var right = 0, all = 0
        for t in stride(from: 0.6, to: 18.0, by: 0.2) {
            all += 1
            if read.index(at: t).flatMap({ read[$0].chord?.triad }) == truth.index(at: t).flatMap({ truth[$0].chord }) { right += 1 }
        }
        XCTAssertGreaterThan(Double(right) / Double(all), 0.8)
    }
}
