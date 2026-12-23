import XCTest
@testable import VoxCore
import VoxDemo

final class TuneTests: XCTestCase {
    private let c = Key(tonic: 0, mode: .major), rate = 44_100.0

    /// A sung melody with everything that is heard in it.
    private func sung(_ notes: [SyntheticVoice.Note], cents: Double, vibrato: Double = 0) -> (audio: AudioSamples, heard: Analysis) {
        var voice = SyntheticVoice()
        voice.tuningCents = cents; voice.vibratoCents = vibrato
        let audio = voice.sing(notes).audio
        return (audio, Listener.listen(to: audio))
    }

    private func tuned(_ audio: AudioSamples, _ heard: Analysis, _ tune: Tune, formant: Double = 1) -> [Float] {
        let line = Tuner.line(heard.trace, notes: Tuner.corrected(heard.notes, key: c), tune: tune)
        return VoiceRenderer.lead(with: VoiceShifter(audio.channels[0], sampleRate: rate, trace: heard.trace), tune: line, formant: formant)!
    }

    private func trace(_ x: [Float]) -> PitchTrace { PitchTracker.trace(DSP.resample(x, from: rate, to: PitchTracker.analysisRate)) }

    /// How far a held note is from its place, in cents, in the middle of each note.
    private func distances(_ x: [Float], _ notes: [SyntheticVoice.Note]) -> [Double] {
        let trace = trace(x)
        return notes.map { note in
            let frames = (trace.index(at: note.start + 0.25)..<trace.index(at: note.end - 0.08)).filter(trace.isVoiced).map { Double(trace.midi[$0]) }.sorted()
            return 100 * (frames[frames.count / 2] - note.midi)
        }
    }

    private let line = [60.0, 64, 62, 67, 65].enumerated().map { SyntheticVoice.Note(midi: $0.element, start: 0.2 + 0.7 * Double($0.offset), duration: 0.66, vowel: .a) }

    /// E07-REQ-01, 02: strength is the share of the distance that is corrected.
    func testAFlatTakeComesIntoTune() {
        let (audio, heard) = sung(line, cents: -40)
        for (strength, left) in [(0.5, -20.0), (1, 0)] {
            for d in distances(tuned(audio, heard, Tune(strength: strength, speed: 0.02)), line) { XCTAssertEqual(d, left, accuracy: 5, "strength \(strength)") }
        }
        XCTAssertTrue(Tuner.line(heard.trace, notes: heard.notes, tune: .off).isStill)
        for tune in [Tune.gentle, .pop, .hard] {
            let after = distances(tuned(audio, heard, tune), line).map(abs).max()!
            XCTAssertLessThan(after, 40 * (1 - tune.strength) + 5)
        }
    }

    /// E07-REQ-03: the time to 63 % of the way is the speed.
    func testTheSpeedIsTheTimeANoteTakes() {
        let step = 0.0058, flat = PitchTrace(step: step, midi: [Float](repeating: -1, count: 20) + [Float](repeating: 59.5, count: 200),
                                             clarity: [Float](repeating: 1, count: 220), level: [Float](repeating: -20, count: 220))
        let note = [SungNote(start: 20 * step, end: 220 * step, midi: 60)]
        for speed in [0.05, 0.1, 0.2] {
            let moves = Tuner.line(flat, notes: note, tune: Tune(strength: 1, speed: speed)).moves
            let frames = moves.dropFirst(20).firstIndex { $0 >= 0.5 * 0.632 }! - 20
            XCTAssertEqual(Double(frames + 1) * step, speed, accuracy: 0.008)
        }
        XCTAssertEqual(Tuner.line(flat, notes: note, tune: .hard).moves[20], 0.5, "at once")
    }

    /// E07-REQ-04.
    func testASlowTuneKeepsTheVibrato() {
        let note = [SyntheticVoice.Note(midi: 60, start: 0.2, duration: 2.5, vowel: .a)], (audio, heard) = sung(note, cents: -30, vibrato: 50)
        func depth(_ x: [Float]) -> Double {
            let t = trace(x), v = (t.index(at: 1)..<t.index(at: 2.5)).filter(t.isVoiced).map { Double(t.midi[$0]) }.sorted()
            return v[v.count * 95 / 100] - v[v.count * 5 / 100]
        }
        let before = depth(audio.channels[0])
        XCTAssertGreaterThan(depth(tuned(audio, heard, Tune(strength: 1, speed: 0.08))) / before, 0.7)
        XCTAssertGreaterThan(depth(tuned(audio, heard, .gentle)) / before, 0.7)
        XCTAssertLessThan(depth(tuned(audio, heard, .hard)) / before, 0.2, "the hard-tuned sound has none")
    }

    /// E07-REQ-05: flat notes with vibrato and slides, held like on a keyboard.
    func testAHardTuneHoldsEveryNote() {
        let notes = [60.0, 62, 64, 65, 67].enumerated().map { SyntheticVoice.Note(midi: $0.element, start: 0.2 + 0.5 * Double($0.offset), duration: 0.5, vowel: .a) }
        let (audio, heard) = sung(notes, cents: -25, vibrato: 50)
        let after = trace(tuned(audio, heard, .hard))
        var errors: [Double] = []
        for note in heard.notes {
            for i in after.index(at: note.start + 0.03)..<after.index(at: note.end - 0.03) where after.isVoiced(i) { errors.append(abs(Double(after.midi[i]) - Double(note.midi)) * 100) }
        }
        errors.sort()
        XCTAssertLessThan(errors[errors.count * 95 / 100], 10, "cents, for 95 of 100 moments")
    }

    /// E07-REQ-06.
    func testTheHarmoniesFollowTheTunedLead() throws {
        let (audio, heard) = sung(line, cents: -40), notes = Tuner.corrected(heard.notes, key: c)
        let tune = Tuner.line(heard.trace, notes: notes, tune: .pop), plan = HarmonyPlanner.plan(notes, style: .with(id: "pop-solfege"), key: c)
        let shifter = VoiceShifter(audio.channels[0], sampleRate: rate, trace: heard.trace)
        let stems = try XCTUnwrap(VoiceRenderer.stems(plan, with: shifter, seed: 1, looseness: 0, tune: tune))
        for (stem, planned) in zip(stems, plan) {
            let places = zip(line, planned).map { SyntheticVoice.Note(midi: Double($1.target), start: $0.start, duration: $0.duration) }
            for d in distances(stem, places) { XCTAssertEqual(d, 0, accuracy: 10) }
        }
    }

    func testNotesGoToTheKey() {
        func note(_ midi: Int, _ cents: Double) -> SungNote { SungNote(start: 0, end: 1, midi: midi, cents: cents) }
        XCTAssertEqual(Tuner.corrected([note(60, 30), note(61, 20), note(61, -20), note(66, 1)], key: c).map(\.midi), [60, 62, 60, 67])
        let a = Key(tonic: 9, mode: .minor)
        XCTAssertEqual(Tuner.corrected([note(68, 0), note(67, 0), note(70, -10)], key: a).map(\.midi), [68, 67, 69], "the leading note of a minor key stays")
    }

    func testARestStartsAgainAndOrnamentsStay() {
        let step = 0.01
        let midi = [Float](repeating: 59.5, count: 50) + [Float](repeating: -1, count: 20) + [Float](repeating: 60.5, count: 50) + [Float](repeating: 72, count: 10)
        let trace = PitchTrace(step: step, midi: midi, clarity: midi.map { _ in 1 }, level: midi.map { _ in -20 })
        let notes = [SungNote(start: 0, end: 0.5, midi: 60), SungNote(start: 0.7, end: 1.3, midi: 60)]
        let line = Tuner.line(trace, notes: notes, tune: Tune(strength: 1, speed: 0.1))
        XCTAssertGreaterThan(line.moves[49], 0.4)
        XCTAssertEqual(line.moves[60], 0)
        XCTAssertLessThan(abs(line.moves[70]), 0.06, "it does not start with the correction of the last phrase")
        XCTAssertGreaterThan(line.moves[129], -0.5, "an octave jump is not pulled down")
        XCTAssertEqual(line.value(at: 0.495), Double(line.moves[49] + line.moves[50]) / 2, accuracy: 1e-6)
        XCTAssertEqual(TuneLine.still.value(at: 3), 0)
    }

    /// E07-REQ-09: another voice type, the same notes.
    func testAVoiceTypeMovesTheVowelAndNotTheNotes() {
        let note = [SyntheticVoice.Note(midi: 48, start: 0.1, duration: 1, vowel: .a)], (audio, heard) = sung(note, cents: 0)
        func centre(_ x: [Float]) -> Double {
            // Balance point of the spectrum up to 4 kHz: it follows the resonances.
            let s = DSP.stft(x, sampleRate: rate, nFFT: 4_096, hop: 2_048), t = 8
            var sum = 0.0, weight = 0.0
            for k in 1..<Int(4_000 * 4_096 / rate) { let p = Double(s[t, k] * s[t, k]); sum += p * s.frequency(ofBin: k); weight += p }
            return sum / weight
        }
        let own = centre(audio.channels[0]), deep = tuned(audio, heard, .off, formant: 0.84), bright = tuned(audio, heard, .off, formant: 1.18)
        XCTAssertEqual(centre(deep) / own, 0.84, accuracy: 0.06)
        XCTAssertEqual(centre(bright) / own, 1.18, accuracy: 0.08)
        for x in [deep, bright] { XCTAssertEqual(distances(x, note)[0], distances(audio.channels[0], note)[0], accuracy: 10) }
    }
}
