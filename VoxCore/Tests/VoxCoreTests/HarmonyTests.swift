import XCTest
@testable import VoxCore
import VoxDemo

final class HarmonyTests: XCTestCase {
    private func line(_ midi: [Int], step: Double = 0.5, gap: Double = 0) -> [SungNote] {
        midi.enumerated().map { SungNote(start: Double($0.offset) * step, end: Double($0.offset + 1) * step - gap, midi: $0.element) }
    }

    private func plan(_ midi: [Int], _ style: String, _ key: Key) -> [[Int]] {
        HarmonyPlanner.plan(line(midi), style: .with(id: style), key: key).map { $0.map(\.target) }
    }

    /// The owner's rule: mi, re, do is answered by sol, fa, mi above and do, la, sol below (E03-REQ-02, INV-7).
    func testTheSignatureRuleHoldsInEveryMajorKey() {
        for up in 0..<12 {
            let key = Key(tonic: up, mode: .major)
            let voices = plan([64 + up, 62 + up, 60 + up], "pop-pentatonic", key)
            XCTAssertEqual(voices[0], [67 + up, 65 + up, 64 + up], key.name)
            XCTAssertEqual(voices[1], [60 + up, 57 + up, 55 + up], key.name)
            XCTAssertEqual(voices[0].map { Solfege.syllable($0, in: key) }, ["sol", "fa", "mi"])
            XCTAssertEqual(voices[1].map { Solfege.syllable($0, in: key) }, ["do", "la", "sol"])
        }
    }

    func testEveryStepOfTheScaleHasItsHarmony() {
        let c = Key(tonic: 0, mode: .major), scale = [60, 62, 64, 65, 67, 69, 71, 72]
        XCTAssertEqual(plan(scale, "pop-solfege", c), [[64, 65, 67, 69, 71, 72, 74, 76], [57, 59, 60, 62, 64, 65, 67, 69]])
        // Fa takes la and do, ti takes re and sol: the notes of the chords they usually belong to.
        XCTAssertEqual(plan(scale, "pentatonic", c), [[64, 67, 69, 69, 72, 74, 74, 76], [55, 57, 60, 60, 62, 64, 67, 67]])
        let a = Key(tonic: 9, mode: .minor), minor = [57, 59, 60, 62, 64, 65, 67, 69]
        XCTAssertEqual(plan(minor, "pop-solfege", a)[0], [60, 62, 64, 65, 67, 69, 71, 72])
        XCTAssertEqual(plan(minor, "pentatonic", a)[1], [52, 55, 55, 57, 60, 60, 62, 64])
    }

    func testNotesOutsideTheScaleFollowTheirNeighbour() {
        let c = Key(tonic: 0, mode: .major), a = Key(tonic: 9, mode: .minor)
        XCTAssertEqual(plan([60, 61, 62], "pop-solfege", c)[0], [64, 64, 65], "di moves on to re")
        XCTAssertEqual(plan([68, 69], "pop-solfege", a), [[71, 72], [64, 65]], "the raised seventh of a minor key")
        XCTAssertEqual(plan([67, 66, 67], "pentatonic", c)[1], [62, 62, 62])
        for style in Style.all {
            for midi in 55...75 {
                // Jazz voices sing sevenths on purpose.
                for (voice, target) in plan([midi], style.id, c).enumerated() where ![.jazz(1), .jazz(-1)].contains(style.voices[voice].rule) {
                    let gap = abs(target[0] - midi) % 12
                    XCTAssertTrue([0, 3, 4, 5, 7, 8, 9].contains(gap), "\(style.name), voice \(voice): \(gap) semitones from \(midi)")
                }
            }
        }
    }

    /// E03-REQ-11.
    func testVoicesStayInTheRangeOfAVoice() {
        let c = Key(tonic: 0, mode: .major)
        let low = plan([40, 38, 36, 38], "pop-solfege", c)[1]
        XCTAssertEqual(low, [48, 47, 45, 47], "the phrase moves up as a whole")
        let high = plan([84, 83, 84], "pop-solfege", c)[0]
        XCTAssertEqual(high, [76, 74, 76])
        for style in Style.all {
            for start in stride(from: 36, through: 84, by: 4) {
                for voice in plan([start, start + 2, start + 4], style.id, c) { for t in voice { XCTAssertTrue(HarmonyPlanner.range.contains(t)) } }
            }
        }
        // Two phrases: only the one that is too low moves.
        var notes = line([40, 38, 36]); notes += line([60, 62, 64]).map { SungNote(start: $0.start + 3, end: $0.end + 3, midi: $0.midi) }
        XCTAssertEqual(HarmonyPlanner.plan(notes, style: .with(id: "pop-solfege"), key: c)[1].map(\.target), [48, 47, 45, 57, 59, 60])
    }

    /// E03-REQ-03: the balance that 0.3.0 had.
    func testTheStylesKeepTheirBalance() {
        let expected: [String: [(Double, Double)]] = ["pop-pentatonic": [(0.58, 0.42), (0.54, -0.42)], "pop-solfege": [(0.58, 0.40), (0.50, -0.40)],
                                                      "pentatonic": [(0.50, 0.48), (0.56, -0.48)]]
        for (id, voices) in expected {
            let style = Style.with(id: id)
            XCTAssertEqual(style.id, id)
            XCTAssertEqual(style.voices.count, voices.count)
            for (voice, (level, pan)) in zip(style.voices, voices) {
                XCTAssertEqual(voice.strip.level, level * 0.72, accuracy: 1e-9)
                XCTAssertEqual(voice.strip.pan, pan)
            }
        }
        XCTAssertEqual(Style.with(id: nil).id, "pop-pentatonic", "the first style of a new take")
        XCTAssertEqual(Style.with(id: "unknown").id, "pop-pentatonic")
        XCTAssertTrue(Style.with(id: "solo").voices.isEmpty)
        XCTAssertEqual(Set(Style.all.map(\.id)).count, Style.all.count)
    }

    func testATakeKeepsTheBalanceOfEveryStyle() throws {
        var take = Take(name: "x", createdAt: Date(timeIntervalSince1970: 0), origin: .recorded, audioPath: "Takes/x/audio.wav")
        XCTAssertEqual(take.style.id, "pop-pentatonic")
        XCTAssertEqual(take.strips.count, 3)
        XCTAssertEqual(take.strips[0], .lead)
        take.strips[1].level = 0.1
        take.styleID = "pentatonic"
        XCTAssertEqual(take.strips[1], Style.with(id: "pentatonic").voices[0].strip, "another style has its own balance")
        take.strips[0].isMuted = true
        take.styleID = "pop-pentatonic"
        XCTAssertEqual(take.strips[1].level, 0.1); XCTAssertTrue(take.strips[0].isMuted, "the lead is the same in every style")
        XCTAssertEqual(try TakeStore.decoder.decode(Take.self, from: TakeStore.encoder.encode(take)), take)
        take.voiceStrips = ["pop-pentatonic": [Strip(level: 0.3)]] // written when the style had one voice
        XCTAssertEqual(take.strips.map(\.level), [0.88, 0.3, take.style.voices[1].strip.level])
        take.styleID = "solo"
        XCTAssertEqual(take.strips.count, 1)
    }

    func testAnArrangementChangesWithWhatTheVoicesAreMadeFrom() {
        var take = Take(name: "x", createdAt: Date(timeIntervalSince1970: 0), origin: .recorded, audioPath: "Takes/x/audio.wav")
        var heard = Analysis(version: 1, trace: PitchTrace(step: 0.01, midi: [], clarity: [], level: []), tuning: 0, notes: Song.mary.heard(),
                             hasSeveralVoices: false, keys: [KeyCandidate(key: Song.mary.key, confidence: 0.9)], beats: nil)
        let first = Arrangement(take, heard)
        XCTAssertNotNil(first)
        take.strips[1].level = 0; take.name = "y"
        XCTAssertEqual(Arrangement(take, heard), first, "the balance needs no new voices")
        take.chosenKey = Key(tonic: 5, mode: .major)
        XCTAssertNotEqual(Arrangement(take, heard), first)
        take.styleID = "solo"
        XCTAssertNil(Arrangement(take, heard)); XCTAssertNil(Arrangement(take, nil))
        take.styleID = nil; heard.notes = []
        XCTAssertNil(Arrangement(take, heard))
    }

    func testFileNames() {
        XCTAssertEqual(FileName.safe("Ooh / Aah: 1?"), "Ooh-Aah-1")
        XCTAssertEqual(FileName.safe("  ... "), "VoxHarmony")
        XCTAssertEqual(FileName.safe("Bahay Kubo (take 2)"), "Bahay Kubo (take 2)")
        XCTAssertEqual(FileName.safe("Ang ganda\n♥"), "Ang ganda-♥")
        XCTAssertEqual(FileName.safe(String(repeating: "a", count: 300)).count, 80)
    }

    func testAPlanHasOneNoteForEachSungNote() {
        let notes = Song.mary.heard()
        for voice in HarmonyPlanner.plan(notes, style: .with(id: "pentatonic"), key: Song.mary.key) {
            XCTAssertEqual(voice.map(\.start), notes.map(\.start)); XCTAssertEqual(voice.map(\.lead), notes.map(\.midi))
        }
        XCTAssertEqual(HarmonyPlanner.plan([], style: .with(id: "pentatonic"), key: Song.mary.key).map(\.count), [0, 0])
    }
}
