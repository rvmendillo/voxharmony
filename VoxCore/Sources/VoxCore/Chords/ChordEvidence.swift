import Foundation

/// What speaks for the chords of a sound, about eleven times a second. It is small enough to keep, so the chords can be read
/// again whenever the singer changes the tempo or the bars, without listening again (E04-REQ-13).
public struct ChordEvidence: Codable, Equatable, Sendable {
    /// Seconds from one frame to the next.
    static let step = Double(SoundChords.hop) / PitchTracker.analysisRate

    /// For each frame twelve pitch classes in all registers and twelve in the bass: from the spectrum, then from the notes of
    /// the model when it could run. The loudness comes last. Whole numbers, each group as a share of its largest value.
    private let numbers: Data
    public let duration: Double
    let hasNotes: Bool
    /// When something was struck, in seconds, and how hard. Beats that the singer sets are kept on these.
    private let struck: [Float], force: [Float]
    var strokes: [(time: Double, weight: Double)] { zip(struck, force).map { (Double($0), Double($1)) } }
    private let isSilent: Bool

    private static func width(_ hasNotes: Bool) -> Int { hasNotes ? 49 : 25 }
    var frameCount: Int { numbers.count / (2 * Self.width(hasNotes)) }

    /// `x` is what `Listener.analysisSound` returns. `notes` are the note strengths of the Basic Pitch model for the same sound.
    public init(_ x: [Float], notes: [Float]? = nil) { self.init(x, notes: notes, strokes: SoundBeats.strokes(x)) }

    /// `strokes` are those of the same sound, when they are known already.
    init(_ x: [Float], notes: [Float]?, strokes: [(time: Double, weight: Double)]) {
        struck = strokes.map { Float($0.time) }; force = strokes.map { Float($0.weight) }
        duration = Double(x.count) / PitchTracker.analysisRate
        let spectrum = x.isEmpty ? [] : SoundChords.fromSpectrum(x), count = spectrum.count
        let heard = notes.flatMap { $0.count >= BasicPitch.noteBins ? SoundChords.fromNotes($0, frames: count) : nil }
        hasNotes = heard != nil
        let width = Self.width(hasNotes)
        var table = [Double](repeating: 0, count: count * width)
        for t in 0..<count {
            let a = max(0, t * SoundChords.hop - SoundChords.hop / 2), b = min(x.count, a + SoundChords.hop)
            var sum = 0.0
            for i in a..<max(a, b) { sum += Double(x[i]) * Double(x[i]) }
            for i in 0..<24 { table[t * width + i] = spectrum[t][i]; if let heard { table[t * width + 24 + i] = heard[t][i] } }
            table[t * width + width - 1] = (sum / Double(max(1, b - a))).squareRoot()
        }
        // Spectrum, notes and loudness have scales of their own.
        var top = [Double](repeating: 0, count: 3)
        func group(_ i: Int) -> Int { i == width - 1 ? 2 : i / 24 }
        for t in 0..<count { for i in 0..<width { top[group(i)] = max(top[group(i)], table[t * width + i]) } }
        var data = Data(capacity: 2 * table.count)
        for t in 0..<count {
            for i in 0..<width {
                let largest = top[group(i)], v = UInt16(largest > 0 ? (65_535 * table[t * width + i] / largest).rounded() : 0)
                data.append(UInt8(v & 255)); data.append(UInt8(v >> 8))
            }
        }
        numbers = data
        isSilent = top[2] == 0
    }

    /// How strongly the model heard each pitch class in one stretch of time, the strongest as one.
    func notes(from start: Double, to end: Double) -> [Double]? {
        guard hasNotes else { return nil }
        return stretches([start, end], after: start).last.map { Array($0.colours[24..<36]) }
    }

    /// Means over stretches of time: 24 or 48 numbers in which the strongest of each twelve is one, and the loudness.
    /// What lies before `after` is skipped.
    func stretches(_ edges: [Double], after: Double = 0) -> [(colours: [Double], loudness: Double)] {
        let width = Self.width(hasNotes), count = frameCount
        guard !isSilent, count > 0, numbers.count == 2 * width * count else { return [] }
        return numbers.withUnsafeBytes { raw in
            var out: [(colours: [Double], loudness: Double)] = [], at = min(count, max(0, Int(after / Self.step) - 1))
            while at < count, Double(at) * Self.step < after { at += 1 }
            for end in edges.dropFirst() {
                let from = at
                while at < count, Double(at) * Self.step < end { at += 1 }
                // A stretch that is shorter than a frame takes the one before it.
                let frames = at > from ? from..<at : max(0, min(from, count) - 1)..<max(1, min(from, count))
                var sum = [Double](repeating: 0, count: width), power = 0.0
                for t in frames {
                    for i in 0..<width {
                        let k = 2 * (t * width + i), v = Double(UInt16(raw[k]) | UInt16(raw[k + 1]) << 8)
                        if i == width - 1 { power += v * v } else { sum[i] += v }
                    }
                }
                sum.removeLast()
                for g in stride(from: 0, to: sum.count, by: 12) {
                    let top = sum[g..<g + 12].max() ?? 0
                    if top > 0 { for i in g..<g + 12 { sum[i] /= top } }
                }
                out.append((sum, (power / Double(frames.count)).squareRoot()))
            }
            return out
        }
    }
}
