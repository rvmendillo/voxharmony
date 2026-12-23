// Not in builds for a device: the app never sings with this voice (INV-1, AD-11).
#if DEBUG || targetEnvironment(simulator) || !os(iOS)
import Foundation
import VoxCore

/// Sings notes with a known pitch, so tests can compare what the app hears with the truth.
///
/// A source-filter voice: one band-limited pulse per pitch period, a glottal slope, five moving formants, breath and
/// consonants. It exists for tests, screenshots and measurements. The app never uses it to make a harmony (INV-1).
public struct SyntheticVoice: Sendable {
    public enum Vowel: Int, CaseIterable, Sendable {
        case a, e, i, o, u
        /// Formant centres in Hz for a low voice (Peterson and Barney), with two fixed upper formants.
        public var formants: [Double] {
            switch self {
            case .a: return [730, 1090, 2440, 3400, 4500]
            case .e: return [530, 1840, 2480, 3400, 4500]
            case .i: return [270, 2290, 3010, 3600, 4500]
            case .o: return [570, 840, 2410, 3300, 4500]
            case .u: return [300, 870, 2240, 3300, 4500]
            }
        }
    }

    public enum Consonant: Sendable { case s, t }

    public struct Note: Sendable {
        public var midi: Double
        public var start: Double
        public var duration: Double
        public var vowel: Vowel
        /// Sung just before the vowel.
        public var consonant: Consonant?
        public init(midi: Double, start: Double, duration: Double, vowel: Vowel = .a, consonant: Consonant? = nil) {
            self.midi = midi; self.start = start; self.duration = duration; self.vowel = vowel; self.consonant = consonant
        }
        public var end: Double { start + duration }
    }

    public struct Performance: Sendable {
        public var audio: AudioSamples
        /// The sung pitch in Hz every `step` seconds, 0 where nothing is voiced.
        public var pitch: [Float]
        public let step = 0.001
        public var notes: [Note]
    }

    public var sampleRate = 44_100.0
    public var vibratoCents = 30.0
    public var vibratoRate = 5.5
    /// Time a legato step takes. Singers need about 70 ms for the middle part of a step (Sundberg 1973).
    public var glide = 0.1
    public var tuningCents = 0.0
    /// 0 is a pure tone, 1 is a whisper.
    public var breath = 0.05
    /// Above 1 for a smaller head.
    public var formantScale = 1.0
    public var peak: Float = 0.5
    public var seed: UInt64 = 1

    public init() {}

    public func sing(_ notes: [Note], tail: Double = 0.3) -> Performance {
        let notes = notes.sorted { $0.start < $1.start }
        let count = Int((((notes.map(\.end).max() ?? 0) + tail) * sampleRate).rounded(.up))
        var out = [Float](repeating: 0, count: count)
        var pitch = [Float](repeating: 0, count: Int(Double(count) / sampleRate / 0.001) + 1)
        guard !notes.isEmpty else { return Performance(audio: AudioSamples(sampleRate: sampleRate, channels: [out]), pitch: pitch, notes: notes) }
        var random = SeededRandom(seed: seed)

        var pulses = [Double](repeating: 0, count: count + 32)
        var noise = [Double](repeating: 0, count: count)
        var phase = 0.0, wander = 0.0
        var index = 0
        for n in 0..<count {
            let t = Double(n) / sampleRate
            while index + 1 < notes.count, t >= notes[index + 1].start { index += 1 }
            let note = notes[index]
            let level = envelope(at: t, notes, index)
            if n % 64 == 0 { wander = wander * 0.995 + (random.unit() - 0.5) * 0.8 }
            let midi = pitchLine(at: t, notes, index) + (vibrato(at: t - note.start) + tuningCents + wander) / 100
            let f = 440 * pow(2, (midi - 69) / 12)
            if level > 0 {
                let before = phase
                phase += f / sampleRate
                if floor(phase) > floor(before) {
                    // The pulse falls between two samples. Placing it exactly keeps the pitch free of rounding.
                    let late = (phase - floor(phase)) / (f / sampleRate)
                    addPulse(to: &pulses, at: Double(n) - late + 16, amplitude: level * (1 - breath) * (1 + 0.03 * (random.unit() - 0.5)))
                }
                noise[n] = level * breath * 0.12 * (random.unit() * 2 - 1) * (0.4 + 0.6 * pow(sin(.pi * (phase - floor(phase))), 2))
                let k = Int((t / 0.001).rounded())
                if level > 0.05, k < pitch.count { pitch[k] = Float(f) }
            }
        }

        // Glottal slope: falls by 6 dB per octave from 200 Hz and by 6 dB more from 3.5 kHz.
        let slope1 = exp(-2 * .pi * 200 / sampleRate), slope2 = exp(-2 * .pi * 3_500 / sampleRate)
        var y1 = 0.0, y2 = 0.0
        var tract = [Resonator](repeating: Resonator(), count: 5)
        index = 0
        for n in 0..<count {
            let t = Double(n) / sampleRate
            while index + 1 < notes.count, t >= notes[index + 1].start { index += 1 }
            if n % 32 == 0 {
                let shape = formants(at: t, notes, index)
                for k in 0..<5 { tract[k].set(frequency: shape[k] * formantScale, bandwidth: [80, 90, 120, 160, 220][k], sampleRate: sampleRate) }
            }
            y1 = (1 - slope1) * pulses[n + 16] * 60 + slope1 * y1
            y2 = (1 - slope2) * y1 + slope2 * y2
            var v = y2 + noise[n]
            for k in 0..<5 { v = tract[k].run(v) }
            out[n] = Float(v)
        }

        let top = out.reduce(0) { max($0, abs($1)) }
        if top > 0 { for n in 0..<count { out[n] *= peak / top } }
        for note in notes { if let c = note.consonant { add(c, before: note.start, to: &out, &random) } }
        return Performance(audio: AudioSamples(sampleRate: sampleRate, channels: [out]), pitch: pitch, notes: notes)
    }

    // MARK: Lines over time

    private func isLegato(_ a: Note, _ b: Note) -> Bool { b.start - a.end < 0.02 && b.consonant == nil }

    private func pitchLine(at t: Double, _ notes: [Note], _ i: Int) -> Double {
        let half = glide / 2
        if i + 1 < notes.count, isLegato(notes[i], notes[i + 1]), t > notes[i + 1].start - half {
            return mix(notes[i].midi, notes[i + 1].midi, (t - notes[i + 1].start + half) / glide)
        }
        if i > 0, isLegato(notes[i - 1], notes[i]), t < notes[i].start + half {
            return mix(notes[i - 1].midi, notes[i].midi, (t - notes[i].start + half) / glide)
        }
        return notes[i].midi
    }

    private func mix(_ a: Double, _ b: Double, _ x: Double) -> Double {
        let p = min(1, max(0, x))
        return a + (b - a) * (0.5 - 0.5 * cos(.pi * p))
    }

    private func vibrato(at t: Double) -> Double {
        let depth = min(1, max(0, (t - 0.2) / 0.2))
        return vibratoCents * depth * sin(2 * .pi * vibratoRate * t)
    }

    private func envelope(at t: Double, _ notes: [Note], _ i: Int) -> Double {
        let note = notes[i]
        guard t >= note.start, t < note.end else { return 0 }
        let joinedBefore = i > 0 && isLegato(notes[i - 1], note)
        let joinedAfter = i + 1 < notes.count && isLegato(note, notes[i + 1])
        let floor = joinedBefore ? 0.35 : 0.0, floorAfter = joinedAfter ? 0.35 : 0.0
        let rise = min(1, (t - note.start) / 0.035), fall = min(1, (note.end - t) / 0.05)
        return (floor + (1 - floor) * rise) * (floorAfter + (1 - floorAfter) * fall)
    }

    private func formants(at t: Double, _ notes: [Note], _ i: Int) -> [Double] {
        let now = notes[i].vowel.formants
        // The mouth takes about 80 ms from one vowel to the next.
        guard i > 0, t < notes[i].start + 0.08 else { return now }
        let x = min(1, max(0, (t - notes[i].start) / 0.08))
        return zip(notes[i - 1].vowel.formants, now).map { mix($0, $1, x) }
    }

    // MARK: Sound

    private func addPulse(to x: inout [Double], at position: Double, amplitude: Double) {
        let centre = Int(position.rounded(.down))
        for k in (centre - 7)...(centre + 8) where k >= 0 && k < x.count {
            let d = Double(k) - position
            let sinc = abs(d) < 1e-9 ? 1 : sin(.pi * d) / (.pi * d)
            x[k] += amplitude * sinc * (0.5 + 0.5 * cos(.pi * d / 8.5))
        }
    }

    private func add(_ c: Consonant, before start: Double, to out: inout [Float], _ random: inout SeededRandom) {
        let length = c == .s ? 0.09 : 0.02, level = c == .s ? 0.22 : 0.3
        let from = Int((start - length) * sampleRate), n = Int(length * sampleRate)
        var low = 0.0
        for k in 0..<n where from + k >= 0 && from + k < out.count {
            let white = random.unit() * 2 - 1
            low += 0.35 * (white - low)
            let x = Double(k) / Double(n)
            let shape = c == .s ? sin(.pi * x) : exp(-6 * x)
            out[from + k] += Float((white - low) * level * shape) * peak
        }
    }

    private struct Resonator {
        var a = 1.0, b = 0.0, c = 0.0, y1 = 0.0, y2 = 0.0
        mutating func set(frequency: Double, bandwidth: Double, sampleRate: Double) {
            let r = exp(-.pi * bandwidth / sampleRate)
            c = -r * r
            b = 2 * r * cos(2 * .pi * min(frequency, sampleRate * 0.45) / sampleRate)
            a = 1 - b - c
        }
        mutating func run(_ x: Double) -> Double {
            let y = a * x + b * y1 + c * y2
            y2 = y1; y1 = y
            return y
        }
    }
}
#endif
