import Foundation

/// What the harmony voices are made from. As long as it stays the same, voices that were made once can be used again (AD-5).
public struct Arrangement: Hashable, Sendable {
    public let style: Style
    public let key: Key
    public let seed: UInt64
    public let looseness: Double

    /// Nil when the take has no melody or no voices.
    public init?(_ take: Take, _ analysis: Analysis?) {
        guard let analysis, analysis.hasMelody, let key = take.key(analysis), !take.style.voices.isEmpty else { return nil }
        style = take.style; self.key = key; seed = take.seedInUse; looseness = take.loosenessInUse
    }

    public func plan(_ analysis: Analysis) -> [[PlannedNote]] { HarmonyPlanner.plan(analysis.notes, style: style, key: key) }
}
