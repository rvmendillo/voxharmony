import Foundation

/// Small differences in time, pitch and voice colour. Without them, copies of one recording melt into a single odd voice.
/// The same seed always gives the same differences (AD-8).
public struct Humanizer: Sendable {
    /// Limits at full looseness.
    public static let latest = 0.015, furthest = 8.0

    private struct Wave { var rate: Double, phase: Double, late: Double, cents: Double }
    private var waves: [Wave] = []
    private let late: Double
    /// Above 1 for a voice with a smaller head than the singer's.
    public let formant: Double

    /// `looseness` is 0 for a machine and 1 for a relaxed choir.
    public init(seed: UInt64, voice: Int, looseness: Double) {
        let amount = min(1, max(0, looseness))
        var random = SeededRandom(seed: seed &* 31 &+ UInt64(voice))
        late = amount * random.double(0.005...0.009)
        for k in 0..<3 {
            waves.append(Wave(rate: random.double(0.11...0.24) * Double(1 << k), phase: random.double(0...(2 * .pi)),
                              late: amount * 0.002 / Double(k + 1), cents: amount * 4 / Double(k + 1)))
        }
        formant = 1 + amount * random.double(0.008...0.02) * (voice % 2 == 0 ? 1 : -1)
    }

    /// Seconds behind the lead, 0 to 0.015.
    public func delay(at time: Double) -> Double { waves.reduce(late) { $0 + $1.late * sin(2 * .pi * $1.rate * time + $1.phase) } }

    /// Cents above or below the planned pitch, at most 8.
    public func cents(at time: Double) -> Double { waves.reduce(0) { $0 + $1.cents * cos(2 * .pi * $1.rate * 1.3 * time + $1.phase * 2) } }
}
