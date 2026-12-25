import AVFoundation
import XCTest
import VoxCore
import VoxDemo
@testable import VoxHarmony

/// Karaoke, filming and videos, with the system's own writers and readers (E11).
@MainActor
final class KaraokeVideoTests: XCTestCase {
    private var folder: URL!
    private var library: TakeLibrary!

    override func setUp() async throws {
        folder = FileManager.default.temporaryDirectory.appendingPathComponent("karaoke-\(UUID().uuidString)", isDirectory: true)
        library = TakeLibrary(store: try TakeStore(root: folder.appendingPathComponent("VoxHarmony", isDirectory: true)))
    }

    override func tearDown() async throws { try? FileManager.default.removeItem(at: folder) }

    private func wait(_ what: String, _ isDone: () -> Bool) async throws {
        for _ in 0..<600 where !isDone() { try await Task.sleep(for: .milliseconds(50)) }
        XCTAssertTrue(isDone(), what)
    }

    private func tone(_ hz: Double, _ seconds: Double) -> [Float] { (0..<Int(seconds * 44_100)).map { (n: Int) -> Float in 0.2 * Float(sin(2 * Double.pi * hz * Double(n) / 44_100)) } }

    /// Four seconds: something else on each side, and the same tone in the middle.
    private func songFile(_ name: String = "Song.wav") throws -> URL {
        let url = folder.appendingPathComponent(name), middle = tone(440, 4), left = tone(200, 4), right = tone(700, 4)
        try WAVFile.write(AudioSamples(sampleRate: 44_100, channels: [zip(middle, left).map(+), zip(middle, right).map(+)]), to: url)
        return url
    }

    func testASongIsAddedAndKept() async throws {
        let songs = SongLibrary(root: library.store.root)
        let added = await songs.add(try songFile()), song = try XCTUnwrap(added)
        XCTAssertEqual(song.title, "Song"); XCTAssertEqual(song.duration, 4, accuracy: 0.01); XCTAssertTrue(song.canLowerVoice)
        let words = folder.appendingPathComponent("w.lrc"), midi = folder.appendingPathComponent("m.mid"), empty = folder.appendingPathComponent("e.txt")
        try Data("[00:01.00]Hey\n[00:02.00]You".utf8).write(to: words)
        try MIDIFile(parts: [.init(name: "Melody", program: 0, notes: [PartNote(beat: 2, length: 2, midi: 64)])]).data().write(to: midi)
        try Data().write(to: empty)
        songs.readWords(words, for: song.id); songs.readGuide(midi, for: song.id)
        XCTAssertNil(songs.problem)
        songs.readWords(empty, for: song.id)
        XCTAssertEqual(songs.problem, .noWords)
        let read = try XCTUnwrap(SongLibrary(root: library.store.root).song(song.id))
        XCTAssertEqual(read.lyrics?.lines.map(\.text), ["Hey", "You"]); XCTAssertEqual(try XCTUnwrap(read.guide?.notes.first).start, 1, accuracy: 0.01)
        songs.delete(read)
        XCTAssertTrue(SongLibrary(root: library.store.root).songs.isEmpty)
    }

    /// E11-REQ-07: the voice becomes a take with the song under it, exactly where it was heard.
    func testSingingGivesATakeWithTheSongUnderIt() async throws {
        let songs = SongLibrary(root: library.store.root)
        let added = await songs.add(try songFile()), id = try XCTUnwrap(added).id
        songs.change(id) { song in
            song.isVoiceDown = true
            song.lyrics = Lyrics("[00:01.00]Hey\n[00:02.00]You")
            song.guide = PitchGuide([.init(start: 0.5, end: 3.5, midi: 64)])
        }
        let song = try XCTUnwrap(songs.song(id)), heard = await songs.sound(of: song), sound = try XCTUnwrap(heard)
        let session = KaraokeSession(song, audio: sound, original: try songs.book.url(of: song), store: library.store, microphone: DemoMicrophone(), camera: DemoCamera(), monitor: .hall, correction: 0)
        // A whole second, because documents keep no less.
        await session.begin(now: Date(timeIntervalSince1970: 1_000_000))
        XCTAssertEqual(session.phase, .singing)
        XCTAssertLessThan(session.time, 0, "there is time to get ready")
        // Nobody stops it: the song ends by itself.
        try await wait("the end of the song") { if case .finished = session.phase { true } else { false } }
        guard case .finished(let take, let score, let problems) = session.phase else { return XCTFail("\(session.phase)") }
        XCTAssertEqual(problems, [], "nothing is missing"); XCTAssertEqual(score?.isWhole, true)
        XCTAssertNotNil(score); XCTAssertGreaterThan(session.heard.compactMap(\.midi).count, 20)
        let track = try XCTUnwrap(take.trackList.first), clip = try XCTUnwrap(track.clips.first)
        XCTAssertEqual(track.name, "Song"); XCTAssertEqual(take.name, "Song"); XCTAssertEqual(take.leadEffect?.id, "great-hall")
        XCTAssertEqual(clip.start - clip.from, KaraokeSession.wait, accuracy: 0.6, "after the time to get ready")
        XCTAssertEqual(try XCTUnwrap(take.lyrics?.lines.first?.start), clip.start - clip.from + 1, accuracy: 1e-6, "the words moved with the song")
        // The copy is the song with the voice down: the middle is gone, the sides are there.
        let copy = try AudioImporter.read(library.store.clipURL(clip.file, of: take))
        XCTAssertLessThan(copy.rms, 0.8 * (try AudioImporter.read(songs.book.url(of: song))).rms)
        let film = try XCTUnwrap(take.footage)
        XCTAssertTrue(FileManager.default.fileExists(atPath: try library.store.clipURL(film.file, of: take).path))
        XCTAssertLessThan(abs(film.offset), 0.5, "both began together")
        XCTAssertEqual(library.store.load(), [take])
        // The take is whole without the song.
        songs.delete(song)
        let model = StudioModel()
        library.reload()
        await model.open(take, in: library)
        try await wait("the song in the mix") { model.mixer?.trackCount == 1 }
        XCTAssertGreaterThan(try XCTUnwrap(model.mixer).trackStem(0, model.controls).rms, 0.02)
    }

    func testARecordingWithACameraHasAFilm() async throws {
        let microphone = DemoMicrophone(), session = RecordingSession(store: library.store, microphone: microphone, camera: DemoCamera())
        await session.start()
        try await Task.sleep(for: .seconds(1.5))
        session.stop()
        XCTAssertEqual(session.phase, .saving)
        try await wait("the film") { if case .finished = session.phase { true } else { false } }
        guard case .finished(let take, nil) = session.phase else { return XCTFail("\(session.phase)") }
        let film = try library.store.clipURL(try XCTUnwrap(take.footage).file, of: take), length = try await AVURLAsset(url: film).load(.duration).seconds
        XCTAssertGreaterThan(length, 1)
        XCTAssertEqual(library.store.load().first?.footage, take.footage)
        XCTAssertEqual(FilmPlan(take).tiles.count, 1)
        // The film goes with the take.
        try library.store.delete(take)
        XCTAssertFalse(FileManager.default.fileExists(atPath: film.path))
    }

    /// E11-REQ-14: another app takes the camera away. The singer is told, and both the voice and the film so far are kept.
    func testACameraThatStopsIsToldAndLosesNothing() async throws {
        let camera = DemoCamera()
        camera.stopsAfter = 1
        let session = RecordingSession(store: library.store, microphone: DemoMicrophone(), camera: camera)
        await session.start()
        XCTAssertFalse(session.isFilmStopped)
        try await wait("the news about the camera") { session.isFilmStopped }
        // As after a crash right now: the film is written down already.
        let folders = try FileManager.default.contentsOfDirectory(at: library.store.root.appendingPathComponent("Takes"), includingPropertiesForKeys: nil)
        XCTAssertTrue(FileManager.default.fileExists(atPath: try XCTUnwrap(folders.first).appendingPathComponent("film.json").path))
        session.stop()
        try await wait("the take") { if case .finished = session.phase { true } else { false } }
        guard case .finished(let take, let problem) = session.phase else { return XCTFail("\(session.phase)") }
        XCTAssertEqual(problem, .filmStopped); XCTAssertGreaterThan(try XCTUnwrap(take.duration), 2)
        let film = try library.store.clipURL(try XCTUnwrap(take.footage).file, of: take), length = try await AVURLAsset(url: film).load(.duration).seconds
        XCTAssertEqual(length, 1, accuracy: 0.4)
    }

    /// Who stops in the middle keeps the take, and hears why nothing more came when the music was cut off.
    func testAKaraokeTakeThatEndsEarlyIsExplained() async throws {
        let songs = SongLibrary(root: library.store.root)
        let added = await songs.add(try songFile()), song = try XCTUnwrap(added), heard = await songs.sound(of: song), sound = try XCTUnwrap(heard)
        let player = TakePlayer(isWithRecording: true)
        let session = KaraokeSession(song, audio: sound, original: try songs.book.url(of: song), store: library.store, microphone: DemoMicrophone(), player: player, correction: 0)
        await session.begin()
        try await wait("the song") { session.time > 1 }
        player.pause()
        try await wait("the take") { if case .finished = session.phase { true } else { false } }
        guard case .finished(let take, _, let problems) = session.phase else { return XCTFail("\(session.phase)") }
        XCTAssertEqual(problems, [.partKept]); XCTAssertEqual(take.trackList.count, 1); XCTAssertNil(take.leadEffect)
    }

    /// A film of one colour, two seconds long.
    private func film(_ name: String, _ color: UIColor) async throws -> URL {
        let camera = DemoCamera(), url = folder.appendingPathComponent(name)
        camera.color = color
        try camera.start(writingTo: url)
        try await Task.sleep(for: .seconds(2.2))
        let began = await camera.stop()
        XCTAssertNotNil(began)
        return url
    }

    /// Red, green and blue at a place of the film, 0 to 1 from the top left.
    private func color(_ film: URL, at time: Double, _ x: Double, _ y: Double) async throws -> [Double] {
        let reader = AVAssetImageGenerator(asset: AVURLAsset(url: film))
        reader.requestedTimeToleranceBefore = .zero; reader.requestedTimeToleranceAfter = .zero
        let image = try await reader.image(at: CMTime(seconds: time, preferredTimescale: 600)).image
        var spot = [UInt8](repeating: 0, count: 4)
        let paper = try XCTUnwrap(CGContext(data: &spot, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        let w = CGFloat(image.width), h = CGFloat(image.height)
        paper.draw(image, in: CGRect(x: -x * w, y: -(1 - y) * h, width: w, height: h))
        return spot.prefix(3).map { Double($0) / 255 }
    }

    /// E11-REQ-09 to 12: every part at its place and its time, the words on top, the mix as sound.
    func testAVideoHoldsEveryPartInItsPlace() async throws {
        let red = try await film("red.mov", UIColor(red: 0.85, green: 0.1, blue: 0.1, alpha: 1)), green = try await film("green.mov", UIColor(red: 0.1, green: 0.75, blue: 0.1, alpha: 1))
        var take = Take(name: "Film", createdAt: Date(), origin: .recorded, duration: 2, audioPath: "a.wav")
        // The camera began a quarter of a second after the microphone.
        take.footage = Footage(file: "red", offset: -0.25)
        take.addTrack(Track(name: "Two", clips: [Clip(file: "b", start: 1, length: 1, footage: Footage(file: "green", offset: 0))]))
        let sound = folder.appendingPathComponent("mix.wav"), out = folder.appendingPathComponent("out.mp4")
        try WAVFile.write(AudioSamples(sampleRate: 44_100, channels: [tone(300, 2), tone(300, 2)]), to: sound)
        let films = ["red": red, "green": green], words = Lyrics("[00:00.50]MMMMMMMMMMMMMM")
        try await FilmMaker.make(.init(plan: FilmPlan(take), films: films, shape: .wide, lyrics: words, sound: sound), to: out)
        let asset = AVURLAsset(url: out), track = try await asset.loadTracks(withMediaType: .video).first, size = try await XCTUnwrap(track).load(.naturalSize)
        XCTAssertEqual(size, CGSize(width: 1_920, height: 1_080))
        let length = try await asset.load(.duration).seconds
        XCTAssertEqual(length, 2, accuracy: 0.1)
        let audio = try await asset.loadTracks(withMediaType: .audio)
        XCTAssertEqual(audio.count, 1)
        // Two beside each other. The second part begins after one second, and its place is dark until then.
        let first = try await color(out, at: 0, 0.25, 0.3)
        XCTAssertGreaterThan(first[0], 0.6, "the very first picture is no empty one")
        let left = try await color(out, at: 0.3, 0.25, 0.3), early = try await color(out, at: 0.3, 0.75, 0.3), late = try await color(out, at: 1.5, 0.75, 0.3)
        XCTAssertGreaterThan(left[0], 0.6); XCTAssertLessThan(left[1], 0.35)
        XCTAssertLessThan(early.max() ?? 1, 0.25)
        XCTAssertGreaterThan(late[1], 0.5); XCTAssertLessThan(late[0], 0.4)
        // The veil under the words darkens the bottom once a line is sung.
        let before = try await color(out, at: 0.3, 0.02, 0.97), during = try await color(out, at: 1.5, 0.02, 0.97)
        XCTAssertGreaterThan(before[0], during[0] + 0.25)

        let stop = StopSign(); stop.raise()
        do { try await FilmMaker.make(.init(plan: FilmPlan(take), films: films, shape: .tall, lyrics: nil, sound: sound), to: folder.appendingPathComponent("no.mp4"), stop: stop); XCTFail("it was cancelled") } catch { XCTAssertTrue(error is Exporter.Cancelled, "\(error)") }
        XCTAssertFalse(FileManager.default.fileExists(atPath: folder.appendingPathComponent("no.mp4").path))
        do { try await FilmMaker.make(.init(plan: FilmPlan(take), films: [:], shape: .tall, lyrics: nil, sound: sound), to: out); XCTFail("there is no film") } catch { XCTAssertTrue(error is FilmMaker.Failure, "\(error)") }
    }
}
