import XCTest
@testable import VoxCore
import VoxDemo

/// E11: songs to sing to, their words, and how well they were hit.
final class KaraokeTests: XCTestCase {
    func testAnLRCFileIsRead() {
        let words = Lyrics("\u{FEFF}[ti:Mary]\r\n[offset:+500]\r\n[00:12.50]Mary had a <00:13.00>little <00:13.40>lamb\r\n[00:05.0][01:05.25] Hey [you]\r\n[00:20]\r\n")
        XCTAssertEqual(words.lines.map(\.text), ["Hey [you]", "Mary had a little lamb", "", "Hey [you]"])
        for (line, time) in zip(words.lines, [4.5, 12, 19.5, 64.75]) { XCTAssertEqual(line.start ?? -1, time, accuracy: 1e-9) }
        XCTAssertTrue(words.isTimed)
        XCTAssertNil(words.index(at: 4)); XCTAssertEqual(words.index(at: 4.5), 0); XCTAssertEqual(words.index(at: 15), 1); XCTAssertEqual(words.index(at: 900), 3)
        XCTAssertEqual(Lyrics(words.lrc(title: "a]b")), words, "what the app writes, it reads")
        for noise in ["", "[", "[]", "[::]", "[00:99", "<", "[1:2:3:4]x", "[nan:inf]x", "[9999999999999:00]x"] { _ = Lyrics(noise).lrc() }
        XCTAssertEqual(Lyrics("[Chorus]\nHey").lines.map(\.text), ["[Chorus]", "Hey"], "a word in brackets is no tag")
    }

    func testLettersOfOldFilesAreRead() throws {
        for text in ["[00:01.00]Déjà vu, señor Müller", "Où est la fête", "Plain"] {
            for encoding in [String.Encoding.utf8, .isoLatin1, .utf16, .utf16LittleEndian, .utf16BigEndian] {
                XCTAssertEqual(try XCTUnwrap(Lyrics(file: try XCTUnwrap(text.data(using: encoding)))), Lyrics(text), "\(text) \(encoding)")
            }
        }
        XCTAssertNil(Lyrics(file: Data())); XCTAssertNil(Lyrics(file: Data([10, 10])))
        // A picture and a sound that were picked by mistake.
        XCTAssertNil(Lyrics(file: Data([0xFF, 0xD8, 0xFF, 0xE0, 0, 16] + Array("JFIF".utf8) + [0, 1, 1, 1, 0, 72, 10, 200, 3, 77])))
        XCTAssertNil(Lyrics(file: Data(Array("ID3".utf8) + [4, 1, 2, 90, 10, 65, 6, 180])))
    }

    func testTimesAreTapped() {
        var words = Lyrics("One\n\n Two \nThree")
        XCTAssertEqual(words.lines.map(\.text), ["One", "Two", "Three"])
        XCTAssertFalse(words.isTimed); XCTAssertNil(words.index(at: 5))
        words.tap(at: 3); words.tap(at: 2); words.tap(at: 9)
        XCTAssertEqual(words.lines.map(\.start), [3, 3, 9], "never before the line above")
        words.tap(at: 20)
        XCTAssertEqual(words.lines.count, 3)
        words.untap()
        XCTAssertEqual(words.nextWithoutTime, 2)
        words.tap(at: 10)
        XCTAssertEqual(words.rewritten(as: "One!\nTwo\nThree").lines.map(\.start), [3, 3, 10], "a new spelling keeps the times")
        XCTAssertEqual(words.rewritten(as: "One\nOne and a half\nTwo\nThree").lines.map(\.start), [3, nil, 3, 10], "only the new line has no time")
        XCTAssertEqual(words.moved(by: -5).lines.map(\.start), [0, 0, 5])
        // Rests are part of the words. Looking at them and saving changes nothing.
        let rests = Lyrics("[00:01]Hey\n[00:05]\n[00:08]You")
        XCTAssertEqual(rests.rewritten(as: rests.plainText), rests)
        XCTAssertEqual(rests.rewritten(as: "Hey!\n\nYou").lines, [.init(start: 1, text: "Hey!"), .init(start: 5, text: ""), .init(start: 8, text: "You")])
        XCTAssertEqual(rests.rewritten(as: "Hey\n\nYou\n\nMe").lines.map(\.start), [1, 5, 8, nil])
        XCTAssertEqual(rests.rewritten(as: "").lines, [])
        var again = words.rewritten(as: "One\nOne and a half\nTwo\nThree")
        again.tap(at: 4)
        XCTAssertEqual(again.lines.map(\.start), [3, 4, nil, 10], "a line that would come too early waits for a new time")
        XCTAssertEqual(again.untap(1), 4); XCTAssertEqual(again.lines.map(\.start), [3, nil, nil, 10], "the line that was tapped, not the last one")
        // Lines with and without a time side by side: nothing is lost.
        let mixed = Lyrics("One\n[00:12.00]Two\nThree\n[00:20:50]Four")
        XCTAssertEqual(mixed.lines, [.init(text: "One"), .init(start: 12, text: "Two"), .init(text: "Three"), .init(start: 20.5, text: "Four")])
        XCTAssertEqual(Lyrics("a\nb\nc").rewritten(as: "a\n[00:05]b\nc").lines.map(\.text), ["a", "b", "c"])
        XCTAssertEqual(Lyrics(file: Data("Words by nobody\n[00:01.00]La\n[00:02.00]Li".utf8))?.isTimed, true, "a head without a time is no line")
        words.clearTimes()
        XCTAssertEqual(words.nextWithoutTime, 0)
    }

    private func tone(_ hz: Double, _ count: Int, _ level: Double = 0.3) -> [Float] { (0..<count).map { (i: Int) -> Float in Float(level * sin(2 * Double.pi * hz * Double(i) / 44_100)) } }

    /// Level of one frequency, in the middle of a sound.
    private func level(_ x: [Float], _ hz: Double) -> Double {
        var a = 0.0, b = 0.0
        let range = 20_000..<x.count - 20_000
        for i in range { let t = 2 * Double.pi * hz * Double(i) / 44_100; a += Double(x[i]) * cos(t); b += Double(x[i]) * sin(t) }
        return 2 * (a * a + b * b).squareRoot() / Double(range.count)
    }

    /// The voice in the middle goes, a bass in the middle and an instrument on one side stay.
    func testTheVoiceInTheMiddleIsTurnedDown() throws {
        let n = 120_000, voice = tone(440, n), bass = tone(60, n), side = tone(1_000, n)
        func sum(_ parts: [[Float]]) -> [Float] { (0..<n).map { i in parts.reduce(Float(0)) { $0 + $1[i] } } }
        let song = AudioSamples(sampleRate: 44_100, channels: [sum([voice, bass, side]), sum([voice, bass])])
        let out = try XCTUnwrap(VoiceDown.process(song))
        XCTAssertEqual(out.frameCount, n)
        for c in 0..<2 {
            XCTAssertLessThan(level(out.channels[c], 440), 0.3 * 0.05, "26 dB softer")
            XCTAssertEqual(level(out.channels[c], 60), 0.3, accuracy: 0.01)
        }
        XCTAssertEqual(level(out.channels[0], 1_000), 0.3, accuracy: 0.01)
        XCTAssertLessThan(level(out.channels[1], 1_000), 0.01, "and it stays on its side")
        // The same on both sides: there is nothing to tell apart, so nothing is taken away.
        let mono = AudioSamples(sampleRate: 44_100, channels: [voice, voice])
        XCTAssertFalse(VoiceDown.isPossible(mono)); XCTAssertEqual(VoiceDown.process(mono), mono)
        let stop = StopSign(); stop.raise()
        XCTAssertNil(VoiceDown.process(song, stop: stop))
    }

    func testLivePitchFollowsAVoice() throws {
        var random = SeededRandom(seed: 3)
        for midi in stride(from: 40.0, through: 81, by: 3.5) {
            let sung = SyntheticVoice().sing([.init(midi: midi, start: 0.1, duration: 0.8)]).audio, x = sung.channels[0]
            var near = 0, all = 0
            for at in stride(from: 0.3, to: 0.7, by: 0.02) {
                let from = Int(at * sung.sampleRate), part = Array(x[from..<from + Int(LivePitch.window * sung.sampleRate)])
                all += 1
                if let heard = LivePitch.read(part, sampleRate: sung.sampleRate), abs(heard - midi) < 0.7 { near += 1 }
            }
            XCTAssertGreaterThan(Double(near) / Double(all), 0.9, "MIDI \(midi)")
        }
        XCTAssertNil(LivePitch.read([Float](repeating: 0, count: 3_000), sampleRate: 48_000))
        XCTAssertNil(LivePitch.read((0..<3_000).map { _ in Float(random.unit() - 0.5) * 0.2 }, sampleRate: 48_000), "noise has no pitch")
        XCTAssertNil(LivePitch.read([], sampleRate: 48_000))
    }

    func testAGuideComesFromMIDIAndFromATake() throws {
        let song = Song.mary, sung = song.heard(), guide = PitchGuide(sung)
        XCTAssertEqual(guide.notes.map(\.midi), sung.map(\.midi))
        // The tune is named, the chords are not. In the middle the tempo halves.
        let tune = (0..<8).map { PartNote(beat: Double($0), length: 1, midi: 60 + $0) }, chords = (0..<4).flatMap { b in [48, 52, 55].map { PartNote(beat: Double(b) * 2, length: 2, midi: $0) } }
        let file = MIDIFile(parts: [.init(name: "Piano", program: 0, notes: chords), .init(name: "Drums", program: 0, isDrums: true, notes: tune), .init(name: "Lead Vocal", program: 53, notes: tune)], tempos: [(0, 120), (4, 60)])
        let read = try XCTUnwrap(PitchGuide(try MIDIFile(file.data())))
        XCTAssertEqual(read.notes.map(\.midi), Array(60...67))
        for (note, start) in zip(read.notes, [0, 0.5, 1, 1.5, 2, 3, 4, 5]) { XCTAssertEqual(note.start, start, accuracy: 0.002) }
        // Without a name that tells, the part with words is the tune.
        let worded = MIDIFile(parts: [.init(name: "A", program: 0, notes: tune.map { PartNote(beat: $0.beat, length: 1, midi: $0.midi + 12) }), .init(name: "B", program: 0, notes: tune, words: [0: "la", 3: "lu"])])
        let back = try MIDIFile(worded.data())
        XCTAssertEqual(back.parts[1].words, [0: "la", 3: "lu"]); XCTAssertEqual(PitchGuide(back)?.notes.first?.midi, 60)
        // A remark in the bass is no text, and the name of the other part tells.
        let remark = try MIDIFile(MIDIFile(parts: [.init(name: "Bass", program: 33, notes: tune.map { PartNote(beat: $0.beat, length: 1, midi: 40) }, words: [2: "Fender"]), .init(name: "Lead Vocal", program: 53, notes: tune)]).data())
        XCTAssertEqual(PitchGuide(remark)?.notes.first?.midi, 60)
        let late = MIDIFile(parts: [.init(name: "Vocal", program: 53, notes: tune)], tempos: [(4, 60)])
        XCTAssertEqual(try XCTUnwrap(PitchGuide(late)).notes[4].start, 2, accuracy: 1e-9, "without a word about it, a file begins at 120")
        XCTAssertEqual(PitchGuide([.init(start: 0, end: 1, midi: 60), .init(start: 0.02, end: 1, midi: 72)]).notes.map(\.midi), [72], "the higher one is the tune")
        // Sung to a song that began three seconds into the take.
        let heard = [SungNote(start: 4, end: 5, midi: 60)]
        XCTAssertEqual(PitchGuide(heard, under: Clip(file: "s", start: 3, length: 9)).notes[0].start, 1); XCTAssertEqual(PitchGuide(heard, under: Clip(file: "s", start: 0, from: 2, length: 9)).notes[0].start, 6)
        XCTAssertNil(PitchGuide(MIDIFile(parts: [.init(name: "Drums", program: 0, isDrums: true, notes: tune)])))
        let both = PitchGuide([.init(start: 0, end: 1, midi: 60), .init(start: 0, end: 1, midi: 72), .init(start: 0.5, end: 1.5, midi: 74)])
        XCTAssertEqual(both.notes.map(\.midi), [72, 74]); XCTAssertEqual(both.notes[0].end, 0.5)
        XCTAssertEqual(both.moved(by: 2).note(at: 2.2)?.midi, 72); XCTAssertNil(both.note(at: 2))
    }

    func testPointsFollowThePitch() throws {
        let guide = PitchGuide((0..<8).map { .init(start: Double($0), end: Double($0) + 0.9, midi: 60 + $0) })
        func points(until: Double = 8, _ sing: (Double, Int) -> Double?) -> Int? {
            let heard = stride(from: 0.0, to: until, by: 0.04).map { t in HeardPitch(time: t, midi: guide.note(at: t).flatMap { sing(t, $0.midi) }) }
            return KaraokeScore(guide, heard: heard, until: until)?.points
        }
        XCTAssertEqual(points { _, midi in Double(midi) }, 100)
        XCTAssertEqual(points { _, midi in Double(midi) - 12.3 }, 100, "an octave lower, a little flat")
        XCTAssertEqual(points { _, midi in Double(midi) + 2 }, 0, "beside it")
        XCTAssertEqual(points { _, _ in nil }, 0, "silent")
        XCTAssertEqual(try XCTUnwrap(points { t, midi in t < 4 ? Double(midi) : nil }), 62, accuracy: 3)
        XCTAssertEqual(points(until: 4) { _, midi in Double(midi) }, 100, "who stops early is judged by what was sung")
        XCTAssertEqual(KaraokeScore(guide, heard: [HeardPitch(time: 0.4, midi: 60)], until: 1)?.isWhole, false, "one good note is no best")
        XCTAssertEqual(KaraokeScore(guide, heard: [HeardPitch(time: 0.4, midi: 60)], until: 8)?.isWhole, true)
        XCTAssertEqual(KaraokeScore(guide, heard: [HeardPitch(time: 0.4, midi: 60)], until: 4.9, songEnd: 5)?.isWhole, true, "a guide can be longer than its song")
        var song = KaraokeSong(title: "a", file: "a", duration: 8, guide: guide)
        let right = guide.notes.map { HeardPitch(time: $0.start + 0.5, midi: Double($0.midi)) }
        song.keep(KaraokeScore(guide, heard: right, until: 4)); XCTAssertNil(song.best, "half a song is no best")
        song.keep(KaraokeScore(guide, heard: right, until: 8)); XCTAssertEqual(song.best, 100)
        song.keep(KaraokeScore(guide, heard: Array(right.prefix(3)), until: 8)); XCTAssertEqual(song.best, 100)
        song.beginGuide(at: 2.5); XCTAssertEqual(song.guideInUse?.notes.first?.start, 2.5)
        XCTAssertNil(points(until: 0.5) { _, midi in Double(midi) })
        XCTAssertEqual(KaraokeScore.distance(71.8, 60), -0.2, accuracy: 1e-9); XCTAssertEqual(KaraokeScore.distance(59, 72), -1, accuracy: 1e-9)
    }

    /// The song begins where the singer heard it, to the sample.
    func testTheSongLandsUnderTheVoice() throws {
        let song = AudioSamples(sampleRate: 48_000, channels: [[0.1, 0.2, 0.3], [0.4, 0.5, 0.6]]), sound = SongSound(song, lead: 2)
        XCTAssertEqual(sound.frameCount, 96_003); XCTAssertEqual(sound.songTime(2.5), 0.5)
        var l = [Float](repeating: 9, count: 5), r = l
        sound.render(from: 95_999, count: 5, controls: MixControls([.lead]), left: &l, right: &r)
        XCTAssertEqual(l, [0, 0.1, 0.2, 0.3, 0]); XCTAssertEqual(r, [0, 0.4, 0.5, 0.6, 0])
        // At 100 s of the clock the player took song time −1.5. The microphone began half a second before that.
        let timing = OverdubTiming(playedAt: 100, position: -1.5, recordedAt: 99.5, outputDelay: 0.02, inputDelay: 0.01)
        let clip = try XCTUnwrap(timing.songClip(file: "s", length: 60))
        XCTAssertEqual(clip.start, 2.03, accuracy: 1e-9); XCTAssertEqual(clip.from, 0); XCTAssertEqual(clip.length, 60)
        let late = try XCTUnwrap(OverdubTiming(playedAt: 100, position: 0, recordedAt: 101, outputDelay: 0, inputDelay: 0).songClip(file: "s", length: 60))
        XCTAssertEqual([late.start, late.from, late.length], [0, 1, 59])
        XCTAssertNil(OverdubTiming(playedAt: 100, position: 0, recordedAt: 161, outputDelay: 0, inputDelay: 0).songClip(file: "s", length: 60))
    }

    func testTheSongBookKeepsSongs() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let store = try TakeStore(root: root), book = SongBook(root: root), sound = root.appendingPathComponent("In.MP3")
        try Data([1, 2, 3]).write(to: sound)
        XCTAssertEqual(book.load(), [])
        var song = try book.add(sound, title: "b", duration: 3)
        _ = try book.add(sound, title: "A", duration: 3)
        song.lyrics = Lyrics("[00:01]Hey"); song.guide = PitchGuide([.init(start: 0, end: 1, midi: 60)]); song.guideNudge = 0.5; song.best = 80; song.isVoiceDown = true
        try book.save(song)
        XCTAssertEqual(book.load().map(\.title), ["A", "b"])
        let read = try XCTUnwrap(book.load().last)
        XCTAssertEqual(read.lyrics, song.lyrics); XCTAssertEqual(read.guideInUse?.notes.first?.start, 0.5); XCTAssertEqual(read.best, 80); XCTAssertTrue(read.isVoiceDown)
        XCTAssertEqual(try book.url(of: song).lastPathComponent, "song.mp3")
        for bad in ["", "..", "../x", "a/b"] { var other = song; other.file = bad; XCTAssertThrowsError(try book.url(of: other)) }
        XCTAssertEqual(store.load(), [], "songs are no takes")
        XCTAssertThrowsError(try book.add(root.appendingPathComponent("none.wav"), title: "x", duration: 1))
        XCTAssertEqual(book.load().count, 2, "nothing is left of a song that failed")
        try book.delete(song)
        XCTAssertEqual(book.load().map(\.title), ["A"])
    }
}
