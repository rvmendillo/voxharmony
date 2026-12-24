import XCTest
@testable import VoxCore
import VoxDemo

/// Drums, instruments, backings, MIDI and moved harmony notes (E10).
final class PartTests: XCTestCase {
    private let rate = 44_100.0
    private let song = SongFrame(beats: BeatGrid(beatsPerMinute: 120, beatsPerBar: 4, downbeat: 0, duration: 16), chords: [
        ChordSpan(start: 0, end: 2, chord: Chord(0)), ChordSpan(start: 2, end: 4, chord: Chord(9, .minor)), ChordSpan(start: 4, end: 6, chord: Chord(5)), ChordSpan(start: 6, end: 8, chord: Chord(7, .dominant7)),
    ], length: 8)

    /// The bank with the sounds is not in the repository. Its folder is given in the environment, as in CI.
    private static let font: SoundFont? = ProcessInfo.processInfo.environment["SOUND_BANK"].flatMap { try? SoundFont(url: URL(fileURLWithPath: $0)) }

    func testPatternsLieOnTheSteps() {
        var drums = DrumPart()
        XCTAssertGreaterThanOrEqual(DrumPart.sounds.count, 8)
        let kicks = drums.notes(bar: 1, beatsPerBar: 4).filter { $0.midi == 36 }.map(\.beat)
        XCTAssertEqual(kicks, [4, 6, 6.5])
        drums.patterns[0] = DrumPart.Pattern(["Hat": "xxxx xxxx xxxx xxxx"]); drums.swing = 1
        let hats = drums.notes(bar: 0, beatsPerBar: 4).map(\.beat)
        XCTAssertEqual(hats[1], 1.0 / 3, accuracy: 1e-9, "a third of a step late"); XCTAssertEqual(hats[2], 0.5)
        XCTAssertEqual(drums.notes(bar: 0, beatsPerBar: 3).count, 12)
        drums.patterns.append(DrumPart.first)
        drums.put(1, onBar: 2, of: 4); drums.put(nil, onBar: 3, of: 4)
        XCTAssertEqual((0..<5).map(drums.pattern), [0, 0, 1, nil, 0])
        drums.patterns[0].tap(0, 5); XCTAssertEqual(drums.patterns[0].rows[0][5], 1); drums.patterns[0].tap(0, 5); XCTAssertEqual(drums.patterns[0].rows[0][5], 0.5)
    }

    /// E10-REQ-09.
    func testPartsStayOnTheirBeats() throws {
        var other = song; other.beats = BeatGrid(beatsPerMinute: 90, beatsPerBar: 4, downbeat: 0.3, duration: 16)
        let track = Track(name: "Drums", drums: DrumPart(kit: .mouth, patterns: [DrumPart.Pattern(["Kick": "x... x... x... x..."])]))
        for frame in [song, other] {
            let sound = try XCTUnwrap(PartSound.make(track, frame, font: nil, sampleRate: rate)), x = sound.floats(sound.left, frames: Int(8 * rate))
            for beat in 0..<8 {
                let at = Int(frame.time(ofBeat: Double(beat)) * rate)
                let before = x[max(0, at - 900)..<max(1, at - 100)].map(abs).max() ?? 0, after = x[at..<(at + 800)].map(abs).max()!
                XCTAssertGreaterThan(after, 0.1); XCTAssertLessThan(before, 0.3 * after)
            }
        }
    }

    /// E10-REQ-07 and 08.
    func testABackingPlaysTheChords() {
        let spans: [(start: Double, end: Double, chord: Chord)] = [(0, 4, Chord(0)), (4, 8, Chord(9, .minor)), (8, 12, Chord(5)), (12, 16, Chord(7, .dominant7))]
        for kind in Backing.all {
            let notes = Backing(id: kind.id).notes(spans, beatsPerBar: 4)
            for (start, end, chord) in spans {
                let hand = notes.chords.filter { $0.beat >= start && $0.beat < end }, low = notes.bass.filter { $0.beat >= start && $0.beat < end }
                XCTAssertGreaterThanOrEqual(Set(hand.map { PitchClass.of($0.midi) }).count, 3, kind.id)
                XCTAssertTrue(hand.allSatisfy { chord.contains($0.midi) }, kind.id); XCTAssertTrue(low.allSatisfy { chord.contains($0.midi) })
                XCTAssertEqual(PitchClass.of(low[0].midi), chord.root, "\(kind.id): the bass begins with the root")
                XCTAssertTrue((hand + low).allSatisfy { $0.beat + $0.length <= end + 0.01 }, "\(kind.id): nothing of a chord is left when the next one comes")
            }
        }
    }

    func testMovedNotesAreSung() throws {
        let heard = Listener.listen(to: SyntheticVoice().sing(Array(Song.mary.sung().prefix(5))).audio)
        var take = Take(name: "a", createdAt: Date(timeIntervalSince1970: 0), origin: .recorded, audioPath: "a.wav")
        let before = try XCTUnwrap(Arrangement(take, heard)).plan
        take.moveHarmony("Low", noteAt: before[1][2].start, to: 52)
        let after = try XCTUnwrap(Arrangement(take, heard)).plan
        XCTAssertEqual(after[1][2].target, 52); XCTAssertEqual(after[0], before[0])
        XCTAssertEqual(after[1].enumerated().filter { $0.element != before[1][$0.offset] }.map(\.offset), [2])
        take.styleID = "pop-solfege"; XCTAssertTrue(take.harmonyEdits("Low").isEmpty, "each style has its own")
        take.styleID = nil; take.moveHarmony("Low", noteAt: before[1][2].start, to: nil); XCTAssertNil(take.harmonyEdits)
        XCTAssertEqual(try XCTUnwrap(Arrangement(take, heard)).plan, before)
    }

    // MARK: MIDI

    /// E10-REQ-11.
    func testMIDIGoesOutAndComesBack() throws {
        let notes = [PartNote(beat: 0, length: 1, midi: 60, level: 100.0 / 127), PartNote(beat: 1, length: 0.5, midi: 64, level: 0.5), PartNote(beat: 1.5, length: 2, midi: 64, level: 1)]
        let file = MIDIFile(parts: [.init(name: "Melodie ä", program: 73, notes: notes, words: [0: "do"]), .init(name: "Beat", program: 0, isDrums: true, notes: [PartNote(beat: 4, length: 0.25, midi: 38)])],
                            tempos: [(0, 96), (8, 120)], beatsPerBar: 3)
        let back = try MIDIFile(file.data())
        XCTAssertEqual(back.beatsPerBar, 3); XCTAssertEqual(back.tempos.map { $0.beat }, [0, 8]); XCTAssertEqual(back.tempos[0].bpm, 96, accuracy: 1e-3)
        XCTAssertEqual(back.parts.map(\.name), ["Melodie ä", "Beat"]); XCTAssertEqual(back.parts.map(\.program), [73, 0]); XCTAssertEqual(back.parts.map(\.isDrums), [false, true])
        XCTAssertEqual(back.parts[0].notes.map(\.midi), [60, 64, 64]); XCTAssertEqual(back.parts[0].notes.map(\.beat), [0, 1, 1.5]); XCTAssertEqual(back.parts[0].notes.map(\.length), [1, 0.5, 2])
        XCTAssertEqual(back.parts[0].notes[0].level, 100.0 / 127, accuracy: 0.005)
    }

    func testBrokenMIDIDoesNoHarm() {
        XCTAssertThrowsError(try MIDIFile(Data("no midi file at all".utf8)))
        let good = MIDIFile(parts: [.init(name: "x", program: 1, notes: (0..<20).map { PartNote(beat: Double($0), length: 1, midi: 60 + $0) })]).data()
        var random = SeededRandom(seed: 2)
        for _ in 0..<3_000 {
            var bad = [UInt8](good.prefix(random.int(10...good.count)))
            for _ in 0..<random.int(1...6) { bad[random.int(0...(bad.count - 1))] = UInt8(random.int(0...255)) }
            _ = try? MIDIFile(Data(bad))
        }
    }

    // MARK: Real instruments

    func testInstrumentsPlayInTune() throws {
        guard let font = PartTests.font else { throw XCTSkip("SOUND_BANK is not set") }
        for (program, name) in InstrumentPart.usual {
            let midi = program == 33 || program == 38 ? 45 : 64
            let track = Track(name: name, part: InstrumentPart(program: program, notes: [PartNote(beat: 1, length: 3, midi: midi)]))
            let sound = try XCTUnwrap(PartSound.make(track, song, font: font, sampleRate: rate)), x = sound.floats(sound.left, frames: Int(3 * rate))
            XCTAssertEqual(Double(sound.first) / rate, 0.5, accuracy: 1e-4)
            XCTAssertGreaterThan(x.map(abs).max()!, 0.01, name); XCTAssertTrue(x.allSatisfy(\.isFinite))
            let trace = PitchTracker.trace(Listener.analysisSound(AudioSamples(sampleRate: rate, channels: [x]))), sung = (trace.index(at: 0.8)..<trace.index(at: 1.6)).filter { trace.isVoiced($0) }.map { trace.midi[$0] }.sorted()
            let middle = Double(try XCTUnwrap(sung.isEmpty ? nil : sung[sung.count / 2])), off = abs(middle - Double(midi)).truncatingRemainder(dividingBy: 12)
            XCTAssertLessThan(min(off, 12 - off), 0.35, "\(name) at \(middle)")
        }
        for kit in [DrumPart.Kit.studio, .electric] { XCTAssertGreaterThan(try XCTUnwrap(PartSound.make(Track(name: "d", drums: DrumPart(kit: kit)), song, font: font, sampleRate: rate)).end, Int(7 * rate)) }
        for kind in Backing.all { XCTAssertGreaterThan(try XCTUnwrap(PartSound.make(Track(name: "b", backing: Backing(id: kind.id)), song, font: font, sampleRate: rate)).end, Int(7 * rate)) }
    }
}
