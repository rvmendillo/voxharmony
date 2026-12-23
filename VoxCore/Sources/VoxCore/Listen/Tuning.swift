import Foundation

/// How far the singer is from concert pitch.
public enum Tuning {
    /// Offset in cents, above -50 and up to 50. Steady moments count, slides do not.
    public static func offset(_ trace: PitchTrace) -> Double {
        var x = 0.0, y = 0.0
        let reach = 4
        for i in reach..<max(reach, trace.count - reach) where trace.isVoiced(i - reach) && trace.isVoiced(i) && trace.isVoiced(i + reach) {
            guard abs(trace.midi[i + reach] - trace.midi[i - reach]) < 0.6 else { continue }
            let angle = 2 * Double.pi * Double(trace.midi[i])
            let weight = Double(trace.clarity[i] * trace.clarity[i])
            x += weight * cos(angle)
            y += weight * sin(angle)
        }
        guard x != 0 || y != 0 else { return 0 }
        return atan2(y, x) / (2 * .pi) * 100
    }
}
