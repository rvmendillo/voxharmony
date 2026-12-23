import Foundation

/// One sung note.
public struct SungNote: Codable, Equatable, Sendable {
    public var start: Double
    public var end: Double
    /// Whole MIDI number, after the singer's tuning is taken out.
    public var midi: Int
    /// How far the note sits from that number, in cents, after tuning.
    public var cents: Double
    /// Loudest level in dB relative to full scale.
    public var level: Double

    public init(start: Double, end: Double, midi: Int, cents: Double = 0, level: Double = -20) {
        self.start = start; self.end = end; self.midi = midi; self.cents = cents; self.level = level
    }

    public var duration: Double { end - start }
}

extension Array where Element == SungNote {
    /// The note that sounds at a time, or else the next one. Nil after the last.
    public func index(atOrAfter time: Double) -> Int? {
        var low = 0, high = count
        while low < high {
            let middle = (low + high) / 2
            if self[middle].end > time { high = middle } else { low = middle + 1 }
        }
        return low < count ? low : nil
    }

    /// The note that sounds at a time.
    public func index(at time: Double) -> Int? {
        guard let i = index(atOrAfter: time), self[i].start <= time else { return nil }
        return i
    }
}

/// Turns a pitch trace into notes.
public enum NoteFinder {
    static let shortest = 0.06

    /// `sound` is the recording the trace came from, at `PitchTracker.analysisRate`. `onsets` are times where another
    /// listener heard a note begin. They help to tell apart repeated notes.
    public static func notes(_ trace: PitchTrace, sound: [Float], tuning: Double, onsets: [Double] = []) -> [SungNote] {
        let voiced = (0..<trace.count).filter { trace.isVoiced($0) }
        guard let low = voiced.map({ trace.midi[$0] }).min(), let high = voiced.map({ trace.midi[$0] }).max() else { return [] }
        let shift = Float(tuning / 100)
        let first = Int((low - shift).rounded()) - 1, count = Int((high - shift).rounded()) + 1 - first + 1
        let fullness = fullness(sound)
        let path = decode(trace, shift: shift, first: first, count: count)

        var notes: [SungNote] = []
        var i = 0
        while i < path.count {
            var j = i
            while j < path.count, path[j] == path[i] { j += 1 }
            if path[i] < count {
                for (a, b) in split(i, j, trace, fullness, onsets) { notes.append(note(a, b, midi: first + path[i], trace, shift)) }
            }
            i = j
        }
        return notes.filter { $0.duration >= shortest }
    }

    /// Best path through "singing note n" and "resting". Vibrato and slides cost less than a change of note.
    private static func decode(_ trace: PitchTrace, shift: Float, first: Int, count: Int) -> [Int] {
        let states = count + 1, rest = count, n = trace.count
        let change: Float = 28, breathe: Float = 8, spread: Float = 0.55
        var score = [Float](repeating: 0, count: states), back = [Int16](repeating: 0, count: n * states)
        for s in 0..<count { score[s] = breathe }
        for t in 0..<n {
            var best = 0
            for s in 0..<count where score[s] < score[best] { best = s }
            let fromNote = score[best], fromRest = score[rest]
            let isVoiced = trace.isVoiced(t), pitch = trace.midi[t] - shift
            for s in 0..<count {
                var cost = score[s], from = s
                if fromNote + change < cost { cost = fromNote + change; from = best }
                if fromRest + breathe < cost { cost = fromRest + breathe; from = rest }
                let d = (pitch - Float(first + s)) / spread
                score[s] = cost + (isVoiced ? min(6, 0.5 * d * d) : 2)
                back[t * states + s] = Int16(from)
            }
            var cost = fromRest, from = rest
            if fromNote + breathe < cost { cost = fromNote + breathe; from = best }
            score[rest] = cost + (isVoiced ? change / 2 : 0)
            back[t * states + rest] = Int16(from)
            let least = score.min()!
            for s in 0..<states { score[s] -= least }
        }
        var path = [Int](repeating: 0, count: n)
        var s = score.indices.min { score[$0] < score[$1] }!
        for t in stride(from: n - 1, through: 0, by: -1) { path[t] = s; s = Int(back[t * states + s]) }
        return path
    }

    /// The average level of all bands, in dB. A new syllable makes every band dip at once. Vibrato and vowels move
    /// single bands up and down, which cancels out here.
    static func fullness(_ x: [Float]) -> [Float] {
        let spectrum = DSP.stft(x, sampleRate: PitchTracker.analysisRate, nFFT: 512, hop: PitchTracker.hop, power: true)
        let filters = DSP.melFilterbank(sampleRate: PitchTracker.analysisRate, nFFT: 512, nMels: 20, fMin: 100, fMax: 6_000)
        let bands = DSP.applyFilterbank(spectrum, filters)
        let floor = DSP.percentile(bands.map { $0.max() ?? 0 }, 0.8) * 1e-5 + 1e-12
        return bands.map { band in band.reduce(Float(0)) { $0 + 10 * log10($1 + floor) } / Float(band.count) }
    }

    /// Cuts a held pitch where a new syllable begins on it.
    private static func split(_ a: Int, _ b: Int, _ trace: PitchTrace, _ fullness: [Float], _ onsets: [Double]) -> [(Int, Int)] {
        let margin = Int(shortest / trace.step), reach = 8
        var cuts: [Int] = []
        var i = a + margin
        while i < min(b - margin, fullness.count - reach - 1) {
            let before = fullness[max(a, i - reach)..<i], after = fullness[(i + 1)...(i + reach)]
            let dip = min(before.max()!, after.max()!) - fullness[i]
            let isLowest = fullness[i] <= min(before.min()!, after.min()!)
            let heard = onsets.contains { abs($0 - Double(i) * trace.step) < 0.07 }
            if isLowest, dip > (heard ? 0.6 : 1.5) { cuts.append(i); i += margin }
            i += 1
        }
        let edges = [a] + cuts + [b]
        return zip(edges, edges.dropFirst()).map { ($0, $1) }
    }

    private static func note(_ a: Int, _ b: Int, midi: Int, _ trace: PitchTrace, _ shift: Float) -> SungNote {
        // The middle says where the note sits; its ends slide.
        let trim = (b - a) / 5
        let middle = ((a + trim)..<(b - trim)).filter { trace.isVoiced($0) }.map { Double(trace.midi[$0] - shift) }.sorted()
        let centre = middle.isEmpty ? Double(midi) : middle[middle.count / 2]
        let level = (a..<b).map { trace.level[$0] }.max() ?? -120
        return SungNote(start: Double(a) * trace.step, end: Double(b) * trace.step, midi: midi, cents: 100 * (centre - Double(midi)), level: Double(level))
    }
}
