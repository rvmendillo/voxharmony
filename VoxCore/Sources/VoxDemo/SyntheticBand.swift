// Not in builds for a device: the app never plays with this band (AD-11).
#if DEBUG || targetEnvironment(simulator) || !os(iOS)
import Foundation
import VoxCore

/// A guitar and a drum for tests, so that chords can be read from sound without a recording (constitution III).
public enum SyntheticBand {
    /// Strums each chord on every beat: its root in the bass, then the chord in the middle (Karplus-Strong strings).
    public static func guitar(_ chords: [ChordSpan], beat: Double, sampleRate: Double = 44_100, level: Double = 0.12, seed: UInt64 = 1) -> [Float] {
        var random = SeededRandom(seed: seed)
        let end = chords.map(\.end).max() ?? 0
        var out = [Float](repeating: 0, count: Int((end + 1) * sampleRate))
        for span in chords {
            guard let chord = span.chord else { continue }
            let bass = 40 + PitchClass.of(chord.root - 4), classes = chord.classes
            var strings = [bass]
            for i in 0..<4 { strings.append(52 + PitchClass.of(classes[i % classes.count] - 4) + (i == 3 && classes.count == 3 ? 12 : 0)) }
            for k in 0..<max(1, Int(((span.end - span.start) / beat).rounded())) {
                for (i, midi) in strings.enumerated() {
                    pluck(midi, at: span.start + Double(k) * beat + 0.012 * Double(i), for: beat * 1.6, sampleRate, level, &random, into: &out)
                }
            }
        }
        return out
    }

    private static func pluck(_ midi: Int, at time: Double, for seconds: Double, _ rate: Double, _ level: Double, _ random: inout SeededRandom, into out: inout [Float]) {
        let period = rate / (440 * pow(2, Double(midi - 69) / 12)), whole = Int(period - 0.5), part = period - 0.5 - Double(whole)
        var line = (0...whole).map { _ in random.unit() * 2 - 1 }, at = 0, last = 0.0
        let start = Int(time * rate)
        for i in start..<max(start, min(out.count, start + Int(seconds * rate))) {
            let next = line[(at + 1) % line.count], value = line[at] * (1 - part) + next * part
            line[at] = 0.498 * (value + last)
            last = value
            out[i] += Float(level * value)
            at = (at + 1) % line.count
        }
    }

    /// A short burst of noise on every beat, louder on the first of four.
    public static func drum(beat: Double, seconds: Double, sampleRate: Double = 44_100, level: Double = 0.4, seed: UInt64 = 2) -> [Float] {
        var random = SeededRandom(seed: seed)
        var out = [Float](repeating: 0, count: Int(seconds * sampleRate))
        for k in 0..<Int(seconds / beat) {
            let start = Int(Double(k) * beat * sampleRate), loud = level * (k % 4 == 0 ? 1 : 0.6)
            for i in start..<min(out.count, start + Int(0.12 * sampleRate)) {
                out[i] += Float(loud * (random.unit() * 2 - 1) * exp(-Double(i - start) / (0.025 * sampleRate)))
            }
        }
        return out
    }
}

extension Song {
    /// The songbook chords with their times, for a voice that `sung(leadIn:)` sings.
    public func chordSpans(speed: Double = 1, leadIn: Double = 0.4) -> [ChordSpan] {
        let beat = 60 / beatsPerMinute / speed
        var time = leadIn + pickup * beat
        return chords.map { root, isMinor, beats in
            defer { time += beats * beat }
            return ChordSpan(start: time, end: time + beats * beat, chord: Chord(root, isMinor ? .minor : .major))
        }
    }
}
#endif
