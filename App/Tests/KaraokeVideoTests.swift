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
        // A film that was picked by mistake.
        try Data(count: 5_000_000).write(to: empty)
        songs.problem = nil
        songs.readWords(empty, for: song.id)
        XCTAssertEqual(songs.problem, .noWords)
        songs.readGuide(empty, for: song.id)
        XCTAssertEqual(songs.problem, .noMIDI)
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
        // Each line lights up when the singer hears it, and not three seconds later.
        try await wait("the first line") { session.time > 1.1 }
        XCTAssertEqual(session.line, 0)
        try await wait("the second line") { session.time > 2.1 }
        XCTAssertEqual(session.line, 1)
        // Nobody stops it: the song ends by itself.
        try await wait("the end of the song") { if case .finished = session.phase { true } else { false } }
        guard case .finished(let take, let score, let problems) = session.phase else { return XCTFail("\(session.phase)") }
        XCTAssertEqual(problems, [], "nothing is missing"); XCTAssertEqual(score?.isWhole, true)
        XCTAssertNotNil(score); XCTAssertGreaterThan(session.heard.compactMap(\.midi).count, 20)
        XCTAssertEqual(take.points, score?.points)
        let track = try XCTUnwrap(take.trackList.first), clip = try XCTUnwrap(track.clips.first)
        XCTAssertEqual(track.name, "Song"); XCTAssertEqual(take.name, "Song"); XCTAssertEqual(take.leadEffect?.id, "great-hall")
        XCTAssertEqual(clip.start - clip.from, KaraokeSession.wait, accuracy: 0.6, "after the time to get ready")
        // The notes were heard where they were sung: the stand-in sings Mary from the moment the microphone opened.
        let sung = PitchGuide(Song.mary.heard(), under: clip), points = { (late: Double) in KaraokeScore(sung.moved(by: late), heard: session.heard, until: 4)?.points ?? 0 }
        XCTAssertGreaterThan(points(0), 60); XCTAssertLessThan(points(0.6), points(0) - 20, "a guide that comes late does not fit")
        XCTAssertEqual(take.lyricsSong?.clip, clip.id)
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
        XCTAssertLessThan(abs(try XCTUnwrap(take.footage).offset), 0.2)
        // The film goes with the take.
        try library.store.delete(take)
        XCTAssertFalse(FileManager.default.fileExists(atPath: film.path))
    }

    /// Lips fit the sound because both know when they began.
    func testAMicrophoneThatBeganLaterIsKnown() async throws {
        let microphone = DemoMicrophone(), session = RecordingSession(store: library.store, microphone: microphone, camera: DemoCamera())
        microphone.isLateBy = 0.4
        await session.start()
        try await Task.sleep(for: .seconds(1))
        session.stop()
        try await wait("the film") { if case .finished = session.phase { true } else { false } }
        guard case .finished(let take, _) = session.phase else { return XCTFail("\(session.phase)") }
        XCTAssertEqual(try XCTUnwrap(take.footage).offset, 0.4, accuracy: 0.12)
    }

    /// What the singer found by ear moves the song under the voice.
    func testTheCorrectionMovesTheSong() async throws {
        let songs = SongLibrary(root: library.store.root)
        let added = await songs.add(try songFile()), song = try XCTUnwrap(added), heard = await songs.sound(of: song), sound = try XCTUnwrap(heard)
        let session = KaraokeSession(song, audio: sound, original: try songs.book.url(of: song), store: library.store, microphone: DemoMicrophone(), correction: 1)
        await session.begin()
        try await wait("the end") { if case .finished = session.phase { true } else { false } }
        guard case .finished(let take, _, _) = session.phase, let clip = take.trackList.first?.clips.first else { return XCTFail("\(session.phase)") }
        XCTAssertEqual(clip.start - clip.from, KaraokeSession.wait + 1, accuracy: 0.4)
    }

    /// The second part of an a cappella video: filmed to the music, in the picture beside the first one, also after another
    /// track leads.
    func testAPartThatIsFilmedIsInTheVideo() async throws {
        let first = RecordingSession(store: library.store, microphone: DemoMicrophone(), camera: DemoCamera())
        await first.start()
        try await Task.sleep(for: .seconds(2))
        first.stop()
        try await wait("the first part") { if case .finished = first.phase { true } else { false } }
        guard case .finished(let take, _) = first.phase else { return XCTFail("\(first.phase)") }
        library.add(take)
        let mix = Mixer(lead: AudioSamples(sampleRate: 44_100, channels: [tone(300, 3)])), beats = BeatGrid(beatsPerMinute: 240, beatsPerBar: 4, downbeat: 0, duration: 10)
        let session = OverdubSession(take, store: library.store, sound: StudioSound(mix, beats: beats, isClicking: false, countIn: true), controls: MixControls([.lead]), microphone: DemoMicrophone(), camera: DemoCamera(), correction: 0)
        await session.begin()
        try await wait("the recording") { session.phase == .recording && session.time > 0.5 }
        // Once more from the start: the first try leaves nothing behind.
        await session.startOver()
        try await wait("the recording again") { session.phase == .recording && session.time > 1 }
        session.stop()
        try await wait("the second part") { session.phase == .finished }
        let clips = library.store.folder(of: take).appendingPathComponent("clips")
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: clips.path).filter { $0.hasSuffix(".mov") }.count, 2, "the first part and the new try")
        let clip = try XCTUnwrap(session.clip), film = try XCTUnwrap(clip.footage)
        XCTAssertTrue(FileManager.default.fileExists(atPath: try library.store.clipURL(film.file, of: take).path)); XCTAssertLessThan(abs(film.offset), 1)
        let track = Track(name: "Two", clips: [clip])
        library.change(take.id) { $0.addTrack(track) }
        XCTAssertEqual(FilmPlan(try XCTUnwrap(library.selected)).tiles.map(\.name), ["You", "Two"])
        library.lead(with: track.id, of: take.id)
        XCTAssertEqual(FilmPlan(try XCTUnwrap(library.selected)).tiles.count, 2, "the first picture stays")
    }

    func testEveryHeadphoneEffectExists() {
        XCTAssertEqual(VoiceMonitor.allCases.map { $0.effect?.id }, [nil, nil, "studio-room", "great-hall", "dream"])
        for monitor in VoiceMonitor.allCases { if let effect = monitor.effect { XCTAssertNotNil(EffectPreset.with(id: effect.id)) } }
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
    private func film(_ name: String, _ color: UIColor, then other: UIColor? = nil) async throws -> URL {
        let camera = DemoCamera(), url = folder.appendingPathComponent(name)
        camera.color = color
        camera.change = other.map { (1.1, $0) }
        try camera.start(writingTo: url)
        try await Task.sleep(for: .seconds(2.2))
        let began = await camera.stop()
        XCTAssertNotNil(began)
        return url
    }

    /// The sound track of a film.
    private func sound(of film: URL) async -> AudioSamples? { try? await AudioImporter.withSound(of: film, longest: 60) { file, _ in try AudioImporter.read(file) } }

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
        let red = try await film("red.mov", UIColor(red: 0.85, green: 0.1, blue: 0.1, alpha: 1)), 
            // Red as well for its first second. Only from there on it is green.
            green = try await film("green.mov", UIColor(red: 0.85, green: 0.1, blue: 0.1, alpha: 1), then: UIColor(red: 0.1, green: 0.75, blue: 0.1, alpha: 1))
        var take = Take(name: "Film", createdAt: Date(), origin: .recorded, duration: 2, audioPath: "a.wav")
        // The camera began a quarter of a second after the microphone.
        take.footage = Footage(file: "red", offset: -0.25)
        take.addTrack(Track(name: "Two", clips: [Clip(file: "b", start: 1, from: 1.2, length: 0.9, footage: Footage(file: "green", offset: 0))]))
        // A second of silence, then the music.
        let silence = [Float](repeating: 0, count: 44_100)
        let sound = folder.appendingPathComponent("mix.wav"), out = folder.appendingPathComponent("out.mp4")
        try WAVFile.write(AudioSamples(sampleRate: 44_100, channels: [silence + tone(300, 1), silence + tone(300, 1)]), to: sound)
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
        // The mix is the sound of the film, at its time and as loud.
        func level(_ x: AudioSamples, _ from: Double) -> Float { x.slice(from: Int(from * x.sampleRate), count: Int(0.6 * x.sampleRate)).rms }
        let mix = try AudioImporter.read(sound), copy = await self.sound(of: out), heard = try XCTUnwrap(copy)
        XCTAssertLessThan(level(heard, 0.2), 0.01); XCTAssertEqual(level(heard, 1.2), level(mix, 1.2), accuracy: 0.02)
        // Without its first second, everything comes a second earlier.
        let short = folder.appendingPathComponent("short.mp4")
        try await FilmMaker.make(.init(plan: FilmPlan(take), films: films, shape: .wide, lyrics: nil, sound: sound, from: 1), to: short)
        let shorter = try await AVURLAsset(url: short).load(.duration).seconds, soon = try await color(short, at: 0.3, 0.75, 0.3), early2 = await self.sound(of: short)
        XCTAssertEqual(shorter, 1, accuracy: 0.1); XCTAssertGreaterThan(soon[1], 0.5); XCTAssertGreaterThan(level(try XCTUnwrap(early2), 0.2), 0.05)
        // The veil under the words darkens the bottom once a line is sung.
        let before = try await color(out, at: 0.3, 0.02, 0.97), during = try await color(out, at: 1.5, 0.02, 0.97)
        XCTAssertGreaterThan(before[0], during[0] + 0.25)

        let stop = StopSign(); stop.raise()
        do { try await FilmMaker.make(.init(plan: FilmPlan(take), films: films, shape: .tall, lyrics: nil, sound: sound), to: folder.appendingPathComponent("no.mp4"), stop: stop); XCTFail("it was cancelled") } catch { XCTAssertTrue(error is Exporter.Cancelled, "\(error)") }
        XCTAssertFalse(FileManager.default.fileExists(atPath: folder.appendingPathComponent("no.mp4").path))
        do { try await FilmMaker.make(.init(plan: FilmPlan(take), films: [:], shape: .tall, lyrics: nil, sound: sound), to: out); XCTFail("there is no film") } catch { XCTAssertTrue(error is FilmMaker.Failure, "\(error)") }
    }
}
