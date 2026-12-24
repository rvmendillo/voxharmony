import Foundation

/// A harmony note that the singer put on another pitch in the piano roll (E10-REQ-10).
public struct HarmonyEdit: Codable, Hashable, Sendable {
    /// Start of the note in seconds. Notes keep their times as long as the take is heard in the same way.
    public var start: Double
    public var target: Int
    public init(start: Double, target: Int) { self.start = start; self.target = target }

    static func apply(_ edits: [HarmonyEdit], to line: [PlannedNote]) -> [PlannedNote] {
        guard !edits.isEmpty else { return line }
        return line.map { note in
            guard let edit = edits.min(by: { abs($0.start - note.start) < abs($1.start - note.start) }), abs(edit.start - note.start) < 0.04 else { return note }
            var out = note
            out.target = edit.target
            return out
        }
    }
}

extension Take {
    /// Another lead has other notes, so it has changes of its own.
    private func editKey(_ voice: String) -> String { (leadTrack.map { $0.uuidString + "/" } ?? "") + (styleID ?? Style.all[0].id) + "/" + voice }

    public func harmonyEdits(_ voice: String) -> [HarmonyEdit] { harmonyEdits?[editKey(voice)] ?? [] }

    /// The notes of a voice with the singer's changes, before they are sung.
    public func edited(_ line: [PlannedNote], voice: String) -> [PlannedNote] { HarmonyEdit.apply(harmonyEdits(voice), to: line) }

    /// Puts one note of a voice of the style in use on another pitch. Nil gives it back to the app.
    public mutating func moveHarmony(_ voice: String, noteAt start: Double, to target: Int?) {
        var edits = harmonyEdits(voice).filter { abs($0.start - start) >= 0.04 }
        if let target { edits.append(HarmonyEdit(start: start, target: min(HarmonyPlanner.range.upperBound, max(HarmonyPlanner.range.lowerBound, target)))) }
        var all = harmonyEdits ?? [:]
        all[editKey(voice)] = edits.isEmpty ? nil : edits
        harmonyEdits = all.isEmpty ? nil : all
    }
}
