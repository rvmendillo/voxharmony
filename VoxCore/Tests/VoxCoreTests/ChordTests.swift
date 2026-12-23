import XCTest
@testable import VoxCore
import VoxDemo

final class ChordTests: XCTestCase {
    private let c = Key(tonic: 0, mode: .major)

    private func line(_ midi: [Int], step: Double = 0.5) -> [SungNote] {
        midi.enumerated().map { SungNote(start: Double($0.offset) * step, end: Double($0.offset + 1) * step, midi: $0.element) }
    }

    private func targets(_ midi: [Int], _ style: String, _ chords: [ChordSpan], step: Double = 0.5, key: Key? = nil) -> [[Int]] {
        HarmonyPlanner.plan(line(midi, step: step), style: .with(id: style), key: key ?? c, chords: chords).map { $0.map(\.target) }
    }

    private func over(_ chord: Chord?) -> [ChordSpan] { [ChordSpan(start: 0, end: 100, chord: chord)] }

    // MARK: Reading the melody

    /// E04-REQ-01, OKR-6: public-domain songs, with the key and the beats as the app hears them.
    func testTheSongbookChordIsAmongThreeProposals() throws {
        var first = 0.0, any = 0.0, all = 0.0
        for song in Song.all {
            let notes = song.heard(), key = try XCTUnwrap(KeyFinder.rank(notes).first).key
            let read = MelodyChords.read(notes, key: key, beats: BeatFinder.grid(notes, duration: notes.last!.end + 1))
            XCTAssertEqual(read.progressions.count, 3, song.name)
            let beat = 60 / song.beatsPerMinute
            var time = 0.4 + song.pickup * beat
            for (root, isMinor, beats) in song.chords {
                let truth = Chord(root, isMinor ? .minor : .major)
                for k in 0..<Int(beats) {
                    let now = time + (Double(k) + 0.5) * beat
                    let named = read.progressions.map { p in p.chords.index(at: now).flatMap { p.chords[$0].chord?.triad } }
                    all += 1
                    if named[0] == truth { first += 1 }
                    if named.contains(truth) { any += 1 }
                }
                time += beats * beat
            }
        }
        print(String(format: "OKR-6 songbook chord first on %.1f %% of beats, among three on %.1f %%", 100 * first / all, 100 * any / all))
        XCTAssertGreaterThan(any / all, 0.6)
    }

    func testProposalsDifferAndSayHowSureTheyAre() {
        for song in Song.all.prefix(6) {
            let notes = song.heard(), read = MelodyChords.read(notes, key: song.key, beats: BeatFinder.grid(notes, duration: notes.last!.end + 1))
            let rows = read.progressions.map { $0.chords.map(\.chord) }
            XCTAssertEqual(Set(rows).count, rows.count, "\(song.name): three different ones")
            for p in read.progressions {
                XCTAssertTrue(p.chords.allSatisfy { (0...1).contains($0.confidence) })
                XCTAssertEqual(p.confidence, p.chords.map(\.confidence).reduce(0, +) / Double(p.chords.count), accuracy: 1e-9)
                XCTAssertEqual(p.chords.map(\.start), read.progressions[0].chords.map(\.start), "the same stretches")
                for (a, b) in zip(p.chords, p.chords.dropFirst()) { XCTAssertEqual(a.end, b.start, accuracy: 1e-9) }
            }
            XCTAssertGreaterThanOrEqual(read.progressions[0].confidence, read.progressions[2].confidence)
            XCTAssertEqual(read.options.count, rows[0].count)
            XCTAssertTrue(read.options.allSatisfy { Set($0).count == 3 })
        }
        XCTAssertEqual(MelodyChords.read([], key: c, beats: nil), .none)
        XCTAssertEqual(MelodyChords.read(line([60]), key: c, beats: nil).progressions[0].chords.first?.chord, Chord(0))
    }

    func testFreeSingingGetsChordsWhereNotesBegin() {
        let notes = Song.mary.heard(), read = MelodyChords.read(notes, key: c, beats: nil).progressions[0].chords
        XCTAssertGreaterThan(read.count, 5)
        XCTAssertEqual(read[0].start, notes[0].start); XCTAssertEqual(read.last!.end, notes.last!.end)
        XCTAssertTrue(read.allSatisfy { span in notes.contains { $0.start == span.start } })
    }

    func testAHeldSeventhIsPartOfTheChord() {
        // Fa for a whole bar of G, between bars of C.
        let grid = BeatGrid(beatsPerMinute: 120, beatsPerBar: 4, downbeat: 0, duration: 6)
        let notes = [SungNote(start: 0, end: 2, midi: 60), SungNote(start: 2, end: 2.6, midi: 67), SungNote(start: 2.6, end: 4, midi: 65), SungNote(start: 4, end: 6, midi: 64)]
        let read = MelodyChords.read(notes, key: c, beats: grid)
        let seen = Set(read.progressions.flatMap { $0.chords.filter { $0.start >= 3 && $0.start < 4 } }.compactMap(\.chord))
        XCTAssertTrue(seen.allSatisfy { $0.contains(65) }, "\(seen.map { $0.name() })")
    }

    // MARK: Harmony over chords

    /// E04-REQ-05.
    func testAClashMovesToTheNextNoteOfTheChord() {
        XCTAssertEqual(targets([67], "pop-solfege", over(Chord(0)))[0], [72], "sol over C: do instead of ti")
        XCTAssertEqual(targets([67], "pop-solfege", [])[0], [71], "without chords, the scale")
        XCTAssertEqual(targets([60], "pop-solfege", over(Chord(0)))[1], [55], "do over C: sol below instead of la")
        XCTAssertEqual(targets([62], "pop-solfege", over(Chord(0))), [[65], [59]], "re only passes by")
        XCTAssertEqual(targets([67], "pop-solfege", over(Chord(0)), step: 0.2)[0], [71], "and so does a short note")
        XCTAssertEqual(targets([69], "pentatonic", over(Chord(5))), [[74], [60]], "mi would rub against fa, so do; re does no harm")
        let a = Key(tonic: 9, mode: .minor)
        XCTAssertEqual(targets([64], "pop-solfege", over(Chord(4)), key: a)[0], [68], "the leading note of the chord that leads home")
        XCTAssertEqual(targets([68], "pop-solfege", over(Chord(4)), key: a), [[71], [64]])
        for root in 0..<12 {
            for kind in Chord.Kind.allCases {
                for midi in 55...75 where Chord(root, kind).contains(midi) {
                    for voice in targets([midi], "pop-solfege", over(Chord(root, kind))) {
                        XCTAssertTrue(Chord(root, kind).contains(voice[0])); XCTAssertTrue((1...12).contains(abs(voice[0] - midi)))
                    }
                }
            }
        }
    }

    /// INV-7: mi, re, do keeps its answer, whatever the chords are.
    func testTheSignatureRuleHoldsOverAnyChord() {
        for up in 0..<12 {
            let key = Key(tonic: up, mode: .major)
            for root in 0..<12 {
                for kind in Chord.Kind.allCases {
                    let voices = targets([64 + up, 62 + up, 60 + up], "pop-pentatonic", over(Chord(root, kind)), step: 1, key: key)
                    XCTAssertEqual(voices, [[67 + up, 65 + up, 64 + up], [60 + up, 57 + up, 55 + up]], "\(key.name), \(Chord(root, kind).name())")
                }
            }
        }
        XCTAssertNotEqual(targets([64, 62, 64], "pop-solfege", over(Chord(9, .minor)), step: 1)[0][0], 67, "only this figure is fixed")
    }

    /// E04-REQ-04.
    func testAChangedChordChangesOnlyTheHarmonyUnderIt() throws {
        let notes = Song.all[0].heard(), sheet = ChordSheet(melody: MelodyChords.read(notes, key: c, beats: BeatFinder.grid(notes, duration: 30)))
        var choice = ChordChoice(), before = HarmonyPlanner.plan(notes, style: .with(id: "pop-solfege"), key: c, chords: sheet.chords(nil))
        let span = try XCTUnwrap(sheet.chords(nil).first { $0.start > 5 && $0.chord == Chord(0) })
        choice.put(Chord(9, .minor), from: span.start, to: span.end, in: .melody)
        let after = HarmonyPlanner.plan(notes, style: .with(id: "pop-solfege"), key: c, chords: sheet.chords(choice))
        XCTAssertNotEqual(after, before)
        for v in before.indices {
            for i in notes.indices where notes[i].end <= span.start || notes[i].start >= span.end { XCTAssertEqual(after[v][i], before[v][i]) }
        }
        choice.removeEdits(in: .melody)
        before = HarmonyPlanner.plan(notes, style: .with(id: "pop-solfege"), key: c, chords: sheet.chords(choice))
        XCTAssertNotEqual(after, before)
    }

    // MARK: What the singer chose

    /// E04-REQ-03 and 10, INV-6.
    func testChosenChordsStay() throws {
        var take = Take(name: "x", createdAt: Date(timeIntervalSince1970: 0), origin: .recorded, audioPath: "a.wav")
        take.duration = 20
        let notes = Song.mary.heard()
        var heard = Analysis(version: 1, trace: PitchTrace(step: 0.01, midi: [], clarity: [], level: []), tuning: 0, notes: notes, hasSeveralVoices: false,
                             keys: [KeyCandidate(key: c, confidence: 0.9)], beats: BeatFinder.grid(notes, duration: 20))
        let song = SongReading(name: "Band", chords: [ChordSpan(start: 0, end: 20, chord: Chord(5), confidence: 0.8)], beats: nil, place: .init(offset: 0, confidence: 1))
        var choice = ChordChoice()
        choice.put(Chord(2, .minor7), from: 1, to: 2, in: .melody)
        choice.put(Chord(10), from: 3, to: 4, in: .song)
        take.chordChoice = choice
        XCTAssertEqual(try TakeStore.decoder.decode(Take.self, from: TakeStore.encoder.encode(take)), take)
        func now(_ time: Double) -> Chord? { ChordSheet(take, heard, song: song).chords(take.chordChoice).chord(from: time, to: time + 0.01) }
        XCTAssertEqual(now(1.5), Chord(2, .minor7))
        take.chosenKey = Key(tonic: 7, mode: .major)
        take.chosenBeat = BeatChoice(beatsPerMinute: 80)
        XCTAssertEqual(now(1.5), Chord(2, .minor7), "another key and tempo")
        heard.notes.removeLast(3)
        XCTAssertEqual(now(1.5), Chord(2, .minor7), "a new analysis")
        take.chordChoice?.progression = 2
        XCTAssertEqual(now(1.5), Chord(2, .minor7), "another progression")
        take.chordChoice?.source = .song
        XCTAssertEqual(now(3.5), Chord(10)); XCTAssertEqual(now(1.5), Chord(5))
        take.chordChoice?.source = .melody
        XCTAssertEqual(now(1.5), Chord(2, .minor7), "each source keeps its own")
        take.chordChoice?.put(Chord(0), from: 1, to: 2, in: .melody)
        XCTAssertEqual(now(1.5), Chord(0)); XCTAssertEqual(take.chordChoice?.edits(.melody).count, 1)
    }

    func testTheTakeItselfComesFirstWhenItHoldsChords() {
        let read = [ChordSpan(start: 0, end: 4, chord: Chord(7), confidence: 0.9)]
        var sheet = ChordSheet(melody: MelodyChords.read(line([60, 64, 67, 72]), key: c, beats: nil), recording: read)
        XCTAssertEqual(sheet.source(nil), .recording); XCTAssertEqual(sheet.chords(nil), read)
        var choice = ChordChoice()
        choice.source = .song
        XCTAssertEqual(sheet.source(choice), .recording, "there is no song")
        choice.source = .melody
        XCTAssertEqual(sheet.source(choice), .melody)
        sheet.recording = nil; choice.source = .recording
        XCTAssertEqual(sheet.source(choice), .melody)
        XCTAssertEqual(ChordSheet().chords(nil), [])
    }

    func testChordsAreLaidOverOthers() {
        let base = [ChordSpan(start: 0, end: 2, chord: Chord(0), confidence: 0.4), ChordSpan(start: 2, end: 4, chord: Chord(7), confidence: 0.6)]
        let out = base.covered(by: [ChordSpan(start: 1, end: 3, chord: Chord(5))])
        XCTAssertEqual(out.map(\.start), [0, 1, 3]); XCTAssertEqual(out.map(\.end), [1, 3, 4])
        XCTAssertEqual(out.map(\.chord), [Chord(0), Chord(5), Chord(7)]); XCTAssertEqual(out.map(\.confidence), [0.4, 1, 0.6])
        XCTAssertEqual(base.covered(by: []), base)
        XCTAssertEqual(base.covered(by: [ChordSpan(start: 0, end: 4, chord: nil)]).map(\.chord), [nil])
        XCTAssertEqual(out.index(at: 0.5), 0); XCTAssertEqual(out.index(at: 1), 1); XCTAssertEqual(out.index(at: 3.9), 2)
        XCTAssertNil(out.index(at: 4)); XCTAssertNil(out.index(at: -1))
        XCTAssertEqual(out.chord(from: 0.8, to: 1.6), Chord(5), "the one that sounds longest"); XCTAssertNil(out.chord(from: 5, to: 6))
    }

    func testNeighboursWithTheSameChordAreShownAsOne() {
        func span(_ start: Double, _ chord: Chord?, _ confidence: Double = 0.8) -> ChordSpan { ChordSpan(start: start, end: start + 1, chord: chord, confidence: confidence) }
        let row = [span(0, Chord(0)), span(1, Chord(0)), span(2, Chord(0), 0.3), span(3, Chord(7)), span(4, Chord(7), 1), span(5, nil)]
        let runs = row.runs(chosen: [span(4, Chord(7), 1)])
        XCTAssertEqual(runs.map(\.spans), [0..<2, 2..<3, 3..<4, 4..<5, 5..<6])
        XCTAssertEqual(runs.map(\.isSure), [true, false, true, true, true]); XCTAssertEqual(runs.map(\.isChosen), [false, false, false, true, false])
        XCTAssertEqual(runs[0].end, 2); XCTAssertNil(runs[4].chord)
        XCTAssertEqual([ChordSpan]().runs(chosen: []), [])
    }

    func testAChoiceFromAnOlderBuildOpens() throws {
        let old = try JSONDecoder().decode(ChordChoice.self, from: Data(#"{"progression":1}"#.utf8))
        XCTAssertEqual(old.progression, 1); XCTAssertTrue(old.isFollowed); XCTAssertEqual(old.nudge, 0); XCTAssertNil(old.source)
    }

    func testNamesAreSpelledInTheKey() {
        XCTAssertEqual(Chord(10).name(in: Key(tonic: 5, mode: .major)), "B♭"); XCTAssertEqual(Chord(10).name(in: Key(tonic: 11, mode: .major)), "A♯")
        XCTAssertEqual(Chord(6, .halfDiminished).name(in: Key(tonic: 7, mode: .major)), "F♯m7♭5")
        XCTAssertEqual(Chord(9, .minor7).spokenName(), "A minor seven")
        XCTAssertEqual(Chord.family(of: c).map { $0.name() }, ["C", "Dm", "Em", "F", "G", "Am", "Bdim"])
        XCTAssertEqual(Chord.family(of: Key(tonic: 9, mode: .minor)).map { $0.name() }, ["Am", "Bdim", "C", "Dm", "Em", "F", "G", "E"])
        for kind in Chord.Kind.allCases { XCTAssertEqual(Set(Chord(3, kind).classes).count, kind.steps.count); XCTAssertEqual(Chord(3, kind).triad.classes.count, 3) }
    }
}
