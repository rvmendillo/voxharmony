import Foundation

/// A key with how sure the app is of it.
public struct KeyCandidate: Codable, Equatable, Sendable {
    public var key: Key
    /// Share of the belief among all 24 keys, 0 to 1.
    public var confidence: Double

    public init(key: Key, confidence: Double) { self.key = key; self.confidence = confidence }
}

/// Ranks keys by how well the sung notes fit them.
public enum KeyFinder {
    // How often each scale step sounds in major and minor music (Temperley 1999, revised profiles).
    static let major = [5.0, 2.0, 3.5, 2.0, 4.5, 4.0, 2.0, 4.5, 2.0, 3.5, 1.5, 4.0]
    static let minor = [5.0, 2.0, 3.5, 4.5, 2.0, 4.0, 2.0, 4.5, 3.5, 2.0, 1.5, 4.0]

    /// Share of each pitch class in the sung time.
    static func histogram(_ notes: [SungNote]) -> [Double] {
        var h = [Double](repeating: 0, count: 12)
        for note in notes { h[PitchClass.of(note.midi)] += min(note.duration, 1.5) }
        let total = h.reduce(0, +)
        return total > 0 ? h.map { $0 / total } : h
    }

    public static func rank(_ notes: [SungNote]) -> [KeyCandidate] {
        let h = histogram(notes)
        guard h.contains(where: { $0 > 0 }), let last = notes.last else { return [] }
        let lastClass = PitchClass.of(last.midi)
        let scores = Key.all.map { key -> Double in
            let profile = key.mode == .major ? major : minor
            let turned = (0..<12).map { c -> Double in profile[(c - key.tonic + 12) % 12] }
            var s = correlation(h, turned)
            // Tunes like to end on the tonic.
            if lastClass == key.tonic { s += 0.12 }
            return s
        }
        let sharpness = 12.0, top = scores.max()!
        let belief = scores.map { exp(sharpness * ($0 - top)) }
        let sum = belief.reduce(0, +)
        return zip(Key.all, belief).map { KeyCandidate(key: $0, confidence: $1 / sum) }.sorted { $0.confidence > $1.confidence }
    }

    private static func correlation(_ a: [Double], _ b: [Double]) -> Double {
        let ma = a.reduce(0, +) / 12, mb = b.reduce(0, +) / 12
        var ab = 0.0, aa = 0.0, bb = 0.0
        for i in 0..<12 { let x = a[i] - ma, y = b[i] - mb; ab += x * y; aa += x * x; bb += y * y }
        return aa > 0 && bb > 0 ? ab / (aa * bb).squareRoot() : 0
    }
}
