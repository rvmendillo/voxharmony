import XCTest
import VoxCore
import VoxDemo
@testable import VoxHarmony

/// Added tracks in the open song (E09).
@MainActor
final class TracksTests: XCTestCase {
    private var folder: URL!
    private var library: TakeLibrary!

    override func setUp() async throws {
        folder = FileManager.default.temporaryDirectory.appendingPathComponent("tracks-\(UUID().uuidString)", isDirectory: true)
        library = TakeLibrary(store: try TakeStore(root: folder.appendingPathComponent("VoxHarmony", isDirectory: true)))
    }

    override func tearDown() async throws { try? FileManager.default.removeItem(at: folder) }

    private func open() async throws -> (StudioModel, Take.ID) {
        let sound = SyntheticVoice().sing(Array(Song.mary.sung().prefix(7))).audio
        var (take, audio) = try library.store.prepare(name: "Song", origin: .recorded, fileExtension: "wav")
        try WAVFile.write(sound, to: audio)
        take.duration = sound.duration
        try library.store.save(take)
        library.add(take)
        let model = StudioModel()
        await model.open(take, in: library)
        return (model, take.id)
    }

    private func current(_ id: Take.ID) throws -> Take { try XCTUnwrap(library.takes.first { $0.id == id }) }

    private func wait(_ what: String, _ isDone: () -> Bool) async throws {
        for _ in 0..<600 where !isDone() { try await Task.sleep(for: .milliseconds(50)) }
        XCTAssertTrue(isDone(), what)
    }

    private func file(_ name: String, _ x: [Float], rate: Double = 44_100) throws -> URL {
        let url = folder.appendingPathComponent(name)
        try WAVFile.write(AudioSamples(sampleRate: rate, channels: [x]), to: url)
        return url
    }

    private func tone(_ seconds: Double, rate: Double = 44_100) -> [Float] { (0..<Int(seconds * rate)).map { (n: Int) -> Float in 0.3 * Float(sin(2 * Double.pi * 330 * Double(n) / rate)) } }

    func testAnImportedSoundJoinsTheMixAndTheExport() async throws {
        let (model, id) = try await open()
        try await wait("voices") { !model.isSinging }
        let before = try XCTUnwrap(model.mixer).frameCount
        await library.addTrack(from: try file("Drums.wav", tone(8, rate: 48_000), rate: 48_000), to: id, at: 2)
        model.update(try current(id))
        try await wait("the track") { model.mixer?.trackCount == 1 }
        let mixer = try XCTUnwrap(model.mixer), take = try current(id)
        XCTAssertEqual(take.trackList[0].name, "Drums"); XCTAssertEqual(take.trackList[0].clips[0].start, 2)
        XCTAssertGreaterThan(mixer.frameCount, before); XCTAssertEqual(Double(mixer.frameCount) / mixer.sampleRate, 10, accuracy: 0.01)
        XCTAssertGreaterThan(mixer.trackStem(0, model.controls).rms, 0.05)
        XCTAssertNotNil(model.tracks.outlines[take.trackList[0].clips[0].file])
        let files = try Exporter.export(.stems, mixer, model.controls, names: ["You", "High", "Low"], tracks: ["Drums"], title: "Song", to: folder)
        XCTAssertEqual(files.last?.lastPathComponent, "Song - Drums.wav"); XCTAssertEqual(files.count, 4)
        // Level and mute need no new sound; undo brings all of it back.
        library.change(id) { $0.edit(take.trackList[0].id) { $0.strip.isMuted = true } }
        model.update(try current(id))
        XCTAssertTrue(model.mixer === mixer); XCTAssertFalse(model.controls.isTrackAudible(0))
        library.undo(id); library.undo(id)
        XCTAssertTrue(try current(id).trackList.isEmpty); XCTAssertFalse(library.canUndo(id))
        model.update(try current(id))
        try await wait("no track") { model.mixer?.trackCount == 0 }
        library.redo(id)
        XCTAssertEqual(try current(id).trackList.count, 1)
        // What was undone and redone is on disk too.
        XCTAssertEqual(TakeLibrary(store: library.store).takes.first?.trackList.count, 1)
    }

    /// Harmonies become tracks, and then another part can lead: that is how a choir grows.
    func testKeptVoicesStayWhenAnotherTrackLeads() async throws {
        let (model, id) = try await open()
        try await wait("voices") { !model.isSinging }
        await model.keepVoices(in: library)
        XCTAssertEqual(try current(id).trackList.map(\.name), ["High", "Low"])
        XCTAssertTrue(try current(id).style.voices.isEmpty)
        let second = SyntheticVoice().sing(Array(Song.mary.sung(transposedBy: 5).prefix(7))).audio
        let url = folder.appendingPathComponent("Verse 2.wav")
        try WAVFile.write(second, to: url)
        await library.addTrack(from: url, to: id, at: 1)
        let verse = try current(id).trackList[2]
        library.change(id) { $0.styleID = "pop-pentatonic" }
        library.lead(with: verse.id, of: id)
        model.update(try current(id))
        try await wait("the new lead") { model.analysis != nil && model.lead?.id == verse.id && !model.isSinging && model.voices.count == 2 }
        XCTAssertEqual(try current(id).trackList.map(\.name), ["High", "Low", "Verse 2", "First take"], "the first recording stays in the song")
        XCTAssertEqual(try XCTUnwrap(model.analysis?.notes.first).midi, try XCTUnwrap(Song.mary.notes[0].midi) + 5)
        XCTAssertEqual(try XCTUnwrap(model.analysis?.notes.first).start, 1.4, accuracy: 0.2)
        try await wait("three tracks") { model.mixer?.trackCount == 3 }
        XCTAssertNotNil(library.store.analysis(of: try current(id), lead: verse))
        library.lead(with: nil, of: id)
        model.update(try current(id))
        try await wait("the first lead") { model.analysis?.notes.first?.midi == Song.mary.notes[0].midi && !model.isSinging }
        XCTAssertEqual(try current(id).trackList.count, 3)
    }

    /// While a removed track is still in the sound, names and levels stay with their own tracks.
    func testNamesStayWithTheirSoundsWhenATrackGoes() async throws {
        let (model, id) = try await open()
        for name in ["One", "Two"] { await library.addTrack(from: try file("\(name).wav", tone(2)), to: id, at: 0) }
        model.update(try current(id))
        try await wait("two tracks") { model.mixer?.trackCount == 2 }
        library.change(id) { $0.removeTrack($0.trackList[0].id) }
        model.update(try current(id))
        XCTAssertTrue(model.tracks.isWorking)
        XCTAssertEqual(model.soundingTracks(try current(id)).map(\.name), ["Removed", "Two"])
        XCTAssertFalse(model.controls.isTrackAudible(0)); XCTAssertTrue(model.controls.isTrackAudible(1))
        try await wait("one track") { !model.tracks.isWorking && model.mixer?.trackCount == 1 }
        XCTAssertEqual(model.soundingTracks(try current(id)).map(\.name), ["Two"])
        // A recording that is gone is named, not hidden.
        let clip = try current(id).trackList[0].clips[0]
        XCTAssertTrue(model.tracks.unreadable.isEmpty)
        try FileManager.default.removeItem(at: try library.store.clipURL(clip.file, of: try current(id)))
        let again = StudioModel()
        await again.open(try current(id), in: library)
        try await wait("the missing file") { again.tracks.unreadable == [clip.file] }
    }

    /// Another track begins to lead, and the singer leaves before it is read. Nobody will hear it, so nothing is made.
    func testNothingIsMadeForAClosedTake() async throws {
        let (model, id) = try await open()
        await library.addTrack(from: try file("Lead.wav", tone(3)), to: id, at: 0)
        library.lead(with: try current(id).trackList[0].id, of: id)
        model.update(try current(id))
        model.close()
        try await Task.sleep(for: .seconds(3))
        XCTAssertNil(model.analysis); XCTAssertFalse(model.isSinging); XCTAssertFalse(model.tracks.isWorking)
    }

    /// The singer was told that everything made from a take goes with it.
    func testATakeThatIsDeletedDuringAnImportStaysAway() async throws {
        let (model, id) = try await open(), take = try current(id), sound = try file("Long.wav", tone(20))
        model.close()
        let work = Task { await library.addTrack(from: sound, to: id, at: 0) }
        for _ in 0..<1_000 where !library.isImporting { await Task.yield() }
        library.delete(take)
        await work.value
        XCTAssertTrue(library.takes.isEmpty)
        XCTAssertFalse(FileManager.default.fileExists(atPath: library.store.folder(of: take).path))
    }

    /// Headphones that are pulled out stop the music. What was sung so far is kept, and the singer does not go on alone.
    func testARecordingEndsWithTheMusic() async throws {
        let (model, id) = try await open()
        let sound = StudioSound(try XCTUnwrap(model.mixer).copy(), beats: BeatGrid(beatsPerMinute: 240, beatsPerBar: 4, downbeat: 0, duration: 10), isClicking: false, countIn: true)
        let player = TakePlayer(isWithRecording: true)
        let session = OverdubSession(try current(id), store: library.store, sound: sound, controls: model.controls, microphone: DemoMicrophone(), player: player, correction: 0)
        await session.begin()
        try await wait("the recording") { session.phase == .recording && session.time > 1 }
        player.pause()
        try await wait("the end") { session.phase == .finished }
        XCTAssertGreaterThan(try XCTUnwrap(session.clip).length, 0.5)
    }

    /// E09-REQ-13 to 15.
    func testARecordingOverTheMusicFindsItsPlace() async throws {
        let (model, id) = try await open()
        try await wait("voices") { !model.isSinging }
        let take = try current(id), grid = BeatGrid(beatsPerMinute: 120, beatsPerBar: 4, downbeat: 0, duration: 10)
        let sound = StudioSound(try XCTUnwrap(model.mixer).copy(), beats: grid, isClicking: true, countIn: true, from: 1)
        let session = OverdubSession(take, store: library.store, sound: sound, controls: model.controls, microphone: DemoMicrophone(), correction: 0)
        await session.begin()
        XCTAssertEqual(session.phase, .countIn)
        try await wait("the music after two seconds of counting") { session.phase == .recording }
        try await Task.sleep(for: .seconds(2))
        session.stop()
        XCTAssertEqual(session.phase, .finished)
        let clip = try XCTUnwrap(session.clip)
        XCTAssertEqual(clip.start, 0.75, accuracy: 0.01, "a breath before the first note")
        // The stand-in starts with its first note right away, two seconds before the music and a moment before the player.
        XCTAssertEqual(clip.start - clip.from, -1, accuracy: 0.6)
        XCTAssertGreaterThan(clip.length, 1)
        XCTAssertTrue(FileManager.default.fileExists(atPath: try library.store.clipURL(clip.file, of: take).path))
    }
}
