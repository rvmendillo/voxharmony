import XCTest
@testable import VoxCore
import VoxDemo

/// The score and the files for other programs (E08).
final class ScoreTests: XCTestCase {
    /// Set to a folder to keep the files for checks with other tools.
    private static let keep = ProcessInfo.processInfo.environment["SCORE_OUT"].map { URL(fileURLWithPath: $0, isDirectory: true) }

    /// The beats of each demo song as the app hears them. Listening takes a while, so it happens once.
    private static let grids: [String: BeatGrid] = {
        var out = [BeatGrid?](repeating: nil, count: Song.all.count)
        out.withUnsafeMutableBufferPointer { slots in
            nonisolated(unsafe) let slots = slots
            DispatchQueue.concurrentPerform(iterations: slots.count) { slots[$0] = Listener.listen(to: SyntheticVoice().sing(Song.all[$0].sung()).audio).beats }
        }
        return Dictionary(uniqueKeysWithValues: zip(Song.all, out).compactMap { s, g in g.map { (s.name, $0) } })
    }()

    private func score(_ song: Song, style: String = "full-acapella", tracks: [Track] = []) -> (Score, SongFrame) {
        let notes = song.heard(), chords = song.chordSpans(), grid = ScoreTests.grids[song.name]
        let frame = SongFrame(beats: grid, chords: chords, length: (notes.last?.end ?? 0) + 0.5)
        let style = Style.with(id: style), plan = HarmonyPlanner.plan(notes, style: style, key: song.key, chords: chords)
        return (Score(title: "\(song.name) <&> \"x\"", lead: notes, voices: zip(style.voices, plan).map { ($0.name, $1) }, key: song.key, song: frame, hasBeat: true, tracks: tracks), frame)
    }

    /// E08-REQ-02.
    func testBarsAreFullAndNotesKeepTheirOrder() {
        for song in Song.all {
            let (s, _) = score(song)
            XCTAssertEqual(s.parts.count, 5)
            for part in s.parts {
                XCTAssertTrue(zip(part.notes, part.notes.dropFirst()).allSatisfy { $0.end <= $1.start }); XCTAssertTrue(part.notes.allSatisfy { $0.length > 0 })
                XCTAssertEqual(part.notes.count, part.sung.count)
                var heads = 0
                for bar in 0..<s.barCount {
                    let symbols = s.symbols(part, bar: bar)
                    XCTAssertEqual(symbols.reduce(0) { $0 + $1.length }, s.barLength, song.name)
                    XCTAssertTrue(symbols.allSatisfy { [1, 2, 3, 4, 6, 8, 12, 16].contains($0.length) })
                    heads += symbols.filter { $0.midi != nil && !$0.isContinued }.count
                }
                XCTAssertEqual(heads, part.notes.count, "\(song.name): every note is written once")
            }
        }
    }

    func testMaryIsWrittenAsInASongbook() {
        let song = Song.mary, notes = song.notes
        var at = 0.0
        var sung: [SungNote] = [], lengths: [Int] = []
        for n in notes {
            if let midi = n.midi { sung.append(SungNote(start: at * 0.5, end: (at + n.beats) * 0.5 - 0.03, midi: midi)); lengths.append(Int(n.beats * 4)) }
            at += n.beats
        }
        let s = Score(title: "Mary", lead: sung, voices: [], key: song.key, song: SongFrame(beats: BeatGrid(beatsPerMinute: 120, beatsPerBar: 4, downbeat: 0, duration: 20), chords: [], length: at / 2), hasBeat: true)
        XCTAssertEqual(s.parts[0].notes.map(\.length), lengths)
        XCTAssertEqual(s.symbols(s.parts[0], bar: 0).map(\.value), [4, 4, 4, 4]); XCTAssertEqual(s.parts[0].notes.prefix(3).map(\.syllable), ["mi", "re", "do"])
        XCTAssertEqual(s.firstNumber, 1); XCTAssertEqual(s.tempos.count, 1); XCTAssertEqual(s.tempos[0].bpm, 120, accuracy: 1e-6)
    }

    func testNotesAreSpelledInTheirKey() {
        func names(_ midi: [Int], _ key: Key) -> [String] { midi.map { let s = Spelling($0, in: key); return s.name + (s.alter > 0 ? "#" : s.alter < 0 ? "b" : "") + "\(s.octave)" } }
        XCTAssertEqual(names([60, 61, 63, 66, 68, 70, 71], Key(tonic: 0, mode: .major)), ["C4", "C#4", "Eb4", "F#4", "Ab4", "Bb4", "B4"])
        XCTAssertEqual(names([66, 68, 70, 71, 73, 75, 77], Key(tonic: 6, mode: .major)), ["F#4", "G#4", "A#4", "B4", "C#5", "D#5", "E#5"])
        XCTAssertEqual(names([63, 65, 66, 68, 70, 71, 73], Key(tonic: 3, mode: .minor)), ["Eb4", "F4", "Gb4", "Ab4", "Bb4", "Cb5", "Db5"]); XCTAssertEqual(names([68, 66], Key(tonic: 9, mode: .minor)), ["G#4", "F#4"])
        for key in Key.all {
            for midi in 40...80 {
                let s = Spelling(midi, in: key)
                XCTAssertEqual(12 * (s.octave + 1) + [0, 2, 4, 5, 7, 9, 11][s.letter] + s.alter, midi)
                if key.contains(midi) { XCTAssertEqual(s.alter, Spelling.signature(s.letter, key), "\(key.name): notes of the key need no sign") }
            }
        }
    }

    func testTheFilesAreWritten() throws {
        let folder = ScoreTests.keep ?? FileManager.default.temporaryDirectory.appendingPathComponent("score-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { if ScoreTests.keep == nil { try? FileManager.default.removeItem(at: folder) } }
        for (i, song) in Song.all.enumerated() {
            let tracks = i == 0 ? [Track(name: "Beat & Box", drums: DrumPart()), Track(name: "Piano", part: InstrumentPart(program: 0, notes: [PartNote(beat: 0, length: 4, midi: 60), PartNote(beat: 0, length: 4, midi: 64)]))] : []
            let (s, frame) = score(song, tracks: tracks), midi = s.midi(tracks: tracks, song: frame), name = "\(i)"
            let xml = s.musicXML()
            XCTAssertTrue(xml.contains("&lt;&amp;&gt;"))
            try Data(xml.utf8).write(to: folder.appendingPathComponent(name + ".musicxml"))
            try midi.data().write(to: folder.appendingPathComponent(name + ".mid"))
            // A note in the file sounds when it was sung: walk through the tempo changes.
            let back = try MIDIFile(midi.data())
            func time(_ beat: Double) -> Double {
                var t = 0.0
                for (k, tempo) in back.tempos.enumerated() where tempo.beat < beat { t += (min(beat, k + 1 < back.tempos.count ? back.tempos[k + 1].beat : beat) - tempo.beat) * 60 / tempo.bpm }
                return t
            }
            let lead = song.heard()
            XCTAssertEqual(back.parts[0].notes.count, lead.count)
            let late = zip(back.parts[0].notes, lead).map { abs(time($0.beat) - $1.start) }.max()!
            XCTAssertLessThan(late, 0.02, song.name)
            try "\(lead.map { String($0.midi) }.joined(separator: " "))\n\(song.key.fifths) \(s.beatsPerBar) \(s.parts.count)".write(to: folder.appendingPathComponent(name + ".txt"), atomically: true, encoding: .utf8)
        }
        // A project with two stems.
        let (s, frame) = score(.mary), wav = folder.appendingPathComponent("stem.wav")
        try WAVFile.write(AudioSamples(sampleRate: 44_100, channels: [sine(220, level: 0.3, count: 44_101)]), to: wav)
        try WAVFile.stamp(wav, name: "Vox ä")
        XCTAssertEqual(try WAVFile.read(url: wav).frameCount, 44_101)
        let stems = ["You", "Low & <deep>"].map { DAWProject.Stem(name: $0, path: "audio/\(FileName.safe($0)).wav", duration: 1, sampleRate: 44_100, strip: Strip(level: 0.5, pan: -0.5)) }
        let zip = try ZipWriter(folder.appendingPathComponent("song.dawproject"))
        try zip.add("project.xml", Data(DAWProject.project(s, midi: s.midi(tracks: [], song: frame), stems: stems).utf8))
        try zip.add("metadata.xml", Data(DAWProject.metadata(s.title).utf8))
        for stem in stems { try zip.add(stem.path, file: wav) }
        try zip.close()
    }

    /// E08-REQ-11: free singing keeps its times.
    func testFreeSingingKeepsItsTimes() throws {
        let sung = [SungNote(start: 0.4, end: 1.1, midi: 60), SungNote(start: 1.33, end: 2.9, midi: 64), SungNote(start: 3.71, end: 4, midi: 62)]
        let frame = SongFrame(beats: nil, chords: [], length: 5), s = Score(title: "Free", lead: sung, voices: [], key: nil, song: frame, hasBeat: false), back = try MIDIFile(s.midi().data())
        for (note, wanted) in zip(back.parts[0].notes, sung) { XCTAssertEqual(note.beat * 0.6, wanted.start, accuracy: 0.002) }
    }

    /// E08-REQ-01 and 03.
    func testEverythingLiesOnThePaper() throws {
        for (i, song) in Song.all.enumerated() {
            let (s, _) = score(song, style: i % 2 == 0 ? "full-acapella" : "pop-pentatonic"), page = ScoreLayout(s, width: 108, height: 154), long = ScoreLayout(s, width: 60)
            XCTAssertEqual(long.pages.count, 1); XCTAssertEqual(page.bars.count, s.barCount); XCTAssertEqual(long.bars.count, s.barCount)
            for (layout, width) in [(page, 108.0), (long, 60.0)] {
                var heads = 0, words = 0
                for p in layout.pages {
                    for mark in p.marks {
                        let (x, y): (Double, Double) = switch mark {
                        case .line(let a, let b, let c, let d, _): (max(a, c), max(b, d))
                        case .sign(let c, let a, let b): { if ["\u{E0A2}", "\u{E0A3}", "\u{E0A4}"].contains(c) { heads += 1 }; return (a, b) }()
                        case .text(_, let a, let b, _, _, _): { words += 1; return (a, b) }()
                        case .tie(let a, let b, let c, _): (max(a, c), b)
                        }
                        XCTAssertTrue(x >= 0 && x <= width + 0.5 && y >= 0 && y <= p.height, "\(song.name): \(mark) on \(width) by \(p.height)")
                    }
                }
                XCTAssertGreaterThanOrEqual(heads, s.parts.reduce(0) { $0 + $1.notes.count })
                XCTAssertGreaterThanOrEqual(words, s.parts.reduce(0) { $0 + $1.notes.filter { $0.syllable != nil }.count } + s.chords.count)
            }
            guard let keep = ScoreTests.keep else { continue }
            var svg = "<svg xmlns='http://www.w3.org/2000/svg' viewBox='0 0 108 154'><rect width='108' height='154' fill='white'/>"
            for mark in page.pages[0].marks {
                switch mark {
                case .line(let a, let b, let c, let d, let w): svg += "<line x1='\(a)' y1='\(b)' x2='\(c)' y2='\(d)' stroke='black' stroke-width='\(w)'/>"
                case .sign(let c, let x, let y): svg += "<text x='\(x)' y='\(y)' font-size='4' font-family='Bravura'>\(c)</text>"
                case .text(let t, let x, let y, let h, let isCentred, let isBold): svg += "<text x='\(x)' y='\(y)' font-size='\(h)' font-family='sans-serif' \(isBold ? "font-weight='bold'" : "") \(isCentred ? "text-anchor='middle'" : "")>\(t.replacingOccurrences(of: "&", with: "&amp;").replacingOccurrences(of: "<", with: "&lt;"))</text>"
                case .tie(let a, let y, let b, let side): svg += "<path d='M \(a) \(y) Q \((a + b) / 2) \(y + side * 1.4) \(b) \(y)' fill='none' stroke='black' stroke-width='0.2'/>"
                }
            }
            try (svg + "</svg>").write(to: keep.appendingPathComponent("\(i).svg"), atomically: true, encoding: .utf8)
        }
    }
}
