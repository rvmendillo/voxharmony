import XCTest
@testable import VoxCore

/// E11: pictures that belong to recordings, and where they stand.
final class FilmTests: XCTestCase {
    private func take(_ tracks: [Track] = []) -> Take {
        var take = Take(name: "a", createdAt: Date(timeIntervalSince1970: 0), origin: .recorded, duration: 10, audioPath: "a.wav")
        take.tracks = tracks.isEmpty ? nil : tracks
        return take
    }
    private func at(_ plan: FilmPlan, _ tile: Int, _ time: Double) -> Double? {
        plan.tiles[tile].pieces.first { $0.start <= time && time < $0.start + $0.length }.map { $0.from + time - $0.start }
    }

    func testThePictureFollowsItsClip() throws {
        let clip = Clip(file: "a", start: 4, from: 1, length: 6, footage: Footage(file: "f", offset: 0.5))
        var song = take([Track(name: "High", clips: [clip])])
        XCTAssertEqual(try XCTUnwrap(at(FilmPlan(song), 0, 5)), 2.5, accuracy: 1e-9)
        song.moveClip(clip.id, to: 6)
        XCTAssertEqual(try XCTUnwrap(at(FilmPlan(song), 0, 7)), 2.5, accuracy: 1e-9, "moved with the sound")
        song.trimStart(clip.id, to: 8)
        XCTAssertNil(at(FilmPlan(song), 0, 7)); XCTAssertEqual(try XCTUnwrap(at(FilmPlan(song), 0, 9)), 4.5, accuracy: 1e-9)
        let second = try XCTUnwrap(song.splitClip(clip.id, at: 10))
        XCTAssertEqual(FilmPlan(song).tiles[0].pieces.count, 2)
        for time in stride(from: 8.05, to: 11.9, by: 0.05) { XCTAssertEqual(try XCTUnwrap(at(FilmPlan(song), 0, time)), time - 4.5, accuracy: 1e-6) }
        XCTAssertNotNil(song.duplicateClip(second).flatMap { song.clip($0)?.footage })
        let pieces = FilmPlan(song).tiles[0].pieces
        for (a, b) in zip(pieces, pieces.dropFirst()) { XCTAssertGreaterThanOrEqual(b.start, a.start + a.length - 1e-9, "never two at once") }
    }

    /// The words belong to the song: when it is moved under the voice, they go along, in the video too.
    func testTheWordsMoveWithTheirSong() throws {
        let clip = Clip(file: "s", start: 3, length: 20)
        var song = take([Track(name: "Song", clips: [clip])])
        song.lyrics = Lyrics("[00:05]Hey"); song.lyricsSong = .init(clip)
        XCTAssertEqual(song.lyricsInUse?.lines[0].start, 5)
        song.moveClip(clip.id, to: 3.2); XCTAssertEqual(try XCTUnwrap(song.lyricsInUse?.lines[0].start), 5.2, accuracy: 1e-9)
        song.trimStart(clip.id, to: 4); XCTAssertEqual(try XCTUnwrap(song.lyricsInUse?.lines[0].start), 5.2, accuracy: 1e-9, "a trim moves nothing")
        song.splitClip(clip.id, at: 10); XCTAssertEqual(try XCTUnwrap(song.lyricsInUse?.lines[0].start), 5.2, accuracy: 1e-9)
        song.removeTrack(song.trackList[0].id); XCTAssertEqual(song.lyricsInUse?.lines[0].start, 5)
    }

    func testAFilmThatBeganLater() throws {
        let footage = Footage(file: "f", filmedFrom: 100.4, recordedFrom: 100.02, inputDelay: 0.02)
        XCTAssertEqual(footage.offset, -0.4, accuracy: 1e-9)
        var song = take(); song.footage = footage
        let piece = try XCTUnwrap(FilmPlan(song).tiles.first?.pieces.first)
        XCTAssertEqual(piece.start, 0.4, accuracy: 1e-9); XCTAssertEqual(piece.from, 0, accuracy: 1e-9); XCTAssertEqual(piece.length, 9.6, accuracy: 1e-9)
    }

    /// The app was closed by force while it filmed. Voice and film are found again, together.
    func testAFilmIsFoundAgain() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let store = try TakeStore(root: root), new = try store.prepare(name: "a", origin: .recorded, fileExtension: "wav"), film = try store.newClip(of: new.take, fileExtension: "mov")
        try WAVFile.write(AudioSamples(sampleRate: 44_100, channels: [[Float](repeating: 0.1, count: 9_000)]), to: new.audio)
        try store.note(Footage(file: film.file, offset: 0.3), of: new.take)
        XCTAssertNil(store.load().first?.footage, "there is no film yet")
        try Data([1, 2, 3]).write(to: film.url)
        XCTAssertEqual(store.load().first?.footage, Footage(file: film.file, offset: 0.3))
        try store.save(new.take)
        XCTAssertEqual(store.load().first?.footage?.file, film.file, "also when the take was saved before the film was closed")
        try store.delete(new.take)
        XCTAssertTrue(store.load().isEmpty)
    }

    func testOnlyWhatIsHeardIsSeen() {
        let film = Footage(file: "f", offset: 0)
        func track(_ name: String, _ strip: Strip = Strip(level: 0.8), _ footage: Footage? = Footage(file: "g", offset: 0)) -> Track { Track(name: name, clips: [Clip(file: "a", start: 0, length: 3, footage: footage)], strip: strip) }
        var song = take([track("A"), track("B", Strip(level: 0.8, isMuted: true)), track("C", .lead, nil)])
        song.footage = film
        XCTAssertEqual(FilmPlan(song).tiles.map(\.name), ["You", "A"])
        song.tracks![1].strip = Strip(level: 0.8, isSoloed: true)
        XCTAssertEqual(FilmPlan(song).tiles.map(\.name), ["B"])
        // The first recording leads no longer. It stands in the song as a track with its own picture, so it is not seen twice.
        song = take([track("First take"), track("A")]); song.footage = film; song.leadTrack = song.tracks![1].id
        XCTAssertEqual(FilmPlan(song).tiles.map(\.name), ["First take", "A"])
        song = take((0..<12).map { track("\($0)") })
        XCTAssertEqual(FilmPlan(song).tiles.count, FilmPlan.most); XCTAssertEqual(FilmPlan(song).leftOut, ["9", "10", "11"])
        XCTAssertTrue(FilmPlan(take()).tiles.isEmpty)
    }

    /// Only silence is cut from a video. What the app plays itself may begin at once.
    func testAVideoBeginsWithTheFirstSound() {
        func sung(_ start: Double, _ strip: Strip = Strip(level: 0.8)) -> Track { Track(name: "A", clips: [Clip(file: "a", start: start, length: 3)], strip: strip) }
        XCTAssertEqual(FilmPlan.beginning(take([sung(6)]), firstNote: 8), 5.3, accuracy: 1e-9)
        XCTAssertEqual(FilmPlan.beginning(take([sung(6, Strip(level: 0.8, isMuted: true))]), firstNote: 8), 7.3, accuracy: 1e-9)
        XCTAssertEqual(FilmPlan.beginning(take([sung(6), sung(7, Strip(level: 0.8, isSoloed: true))]), firstNote: 8), 6.3, accuracy: 1e-9)
        XCTAssertEqual(FilmPlan.beginning(take(), firstNote: 0.9), 0); XCTAssertEqual(FilmPlan.beginning(take(), firstNote: nil), 0)
        var beat = Track(name: "Beat", clips: [], strip: Strip(level: 0.8)); beat.drums = DrumPart(kit: .studio)
        XCTAssertEqual(FilmPlan.beginning(take([beat]), firstNote: 8), 0, "the drums play before the voice")
        beat.strip.isMuted = true
        XCTAssertEqual(FilmPlan.beginning(take([beat]), firstNote: 8), 7.3, accuracy: 1e-9)
    }

    func testPicturesFillTheFrame() {
        for shape in FilmFrame.Shape.allCases {
            let (w, h) = (Double(shape.size.width), Double(shape.size.height))
            for count in 1...FilmPlan.most {
                let boxes = FilmFrame.boxes(count, width: w, height: h)
                XCTAssertEqual(boxes.count, count)
                XCTAssertEqual(boxes.map { $0.x + $0.width }.max() ?? 0, w, accuracy: 1e-6); XCTAssertEqual(boxes.map { $0.y + $0.height }.max() ?? 0, h, accuracy: 1e-6)
                let area = boxes.reduce(0) { $0 + $1.width * $1.height }
                XCTAssertGreaterThan(area, 0.96 * w * h, "\(shape) with \(count)")
                for (i, a) in boxes.enumerated() {
                    XCTAssertTrue((0.3...2.7).contains(a.width / a.height), "\(shape) with \(count): \(a.width / a.height)")
                    for b in boxes.dropFirst(i + 1) { XCTAssertTrue(a.x + a.width <= b.x + 1e-6 || b.x + b.width <= a.x + 1e-6 || a.y + a.height <= b.y + 1e-6 || b.y + b.height <= a.y + 1e-6) }
                }
            }
        }
        XCTAssertEqual(FilmFrame.boxes(4, width: 1_080, height: 1_080).map(\.y).filter { $0 == 0 }.count, 2, "two by two")
        XCTAssertEqual(FilmFrame.boxes(0, width: 1, height: 1), [])
        let part = FilmFrame.filling(.init(x: 5, y: 5, width: 100, height: 100), pictureWidth: 1_280, pictureHeight: 720)
        XCTAssertEqual([part.x, part.y, part.width, part.height], [280, 0, 720, 720])
    }
}
