import Foundation

/// How loud a take is where somebody sings.
enum Loudness {
    /// Used for a take without sound, so that nothing is divided by zero.
    static let none = 0.05

    /// Root mean square of the passages that count: pauses and soft breaths do not.
    static func of(_ x: [Float], sampleRate: Double) -> Double {
        let size = max(1, Int(0.1 * sampleRate))
        var powers: [Double] = []
        powers.reserveCapacity(x.count / size + 1)
        x.withUnsafeBufferPointer { p in
            var from = 0
            while from < p.count {
                let to = min(p.count, from + size)
                var sum: Float = 0
                for i in from..<to { sum += p[i] * p[i] }
                powers.append(Double(sum) / Double(to - from))
                from = to
            }
        }
        // Ten dB below the mean, as broadcasters do it.
        func mean(above gate: Double) -> Double {
            var sum = 0.0, count = 0.0
            for power in powers where power > gate { sum += power; count += 1 }
            return count > 0 ? sum / count : 0
        }
        let first = mean(above: 1e-7), power = mean(above: first / 10)
        return power > 0 ? power.squareRoot() : none
    }
}
