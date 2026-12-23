import Foundation

/// How a harmony voice finds its notes.
public enum VoiceRule: Hashable, Sendable {
    /// Steps of the seven-note scale. Two up is a third above: mi, re, do gives sol, fa, mi.
    case scale(Int)
    /// Steps of the pentatonic scale. Two down: mi, re, do gives do, la, sol.
    case pentatonic(Int)
    case octaves(Int)
}

/// One harmony part of a style.
public struct Voice: Hashable, Sendable {
    public var name: String
    /// An SF Symbol, so that voices differ by more than their colour.
    public var symbol: String
    public var rule: VoiceRule
    /// The balance before the singer changes it.
    public var strip: Strip

    public init(_ name: String, _ symbol: String, _ rule: VoiceRule, level: Double, pan: Double) {
        self.name = name; self.symbol = symbol; self.rule = rule; strip = Strip(level: level, pan: pan)
    }
}

/// A named set of harmony voices.
public struct Style: Identifiable, Hashable, Sendable {
    public var id: String
    public var name: String
    public var symbol: String
    /// What the listener hears, in one line.
    public var hint: String
    public var voices: [Voice]

    /// How loud 0.3.0 played its harmonies, below the lead.
    static let harmonyLevel = 0.72

    private static func voice(_ name: String, _ symbol: String, _ rule: VoiceRule, _ level: Double, _ pan: Double) -> Voice {
        Voice(name, symbol, rule, level: level * harmonyLevel, pan: pan)
    }

    /// Names, voices, levels and pans are those of version 0.3.0.
    public static let all: [Style] = [
        Style(id: "pop-pentatonic", name: "Pop + Pentatonic", symbol: "wand.and.stars",
              hint: "A third above, open and warm below",
              voices: [voice("High", "arrowtriangle.up.fill", .scale(2), 0.58, 0.42), voice("Low", "arrowtriangle.down.fill", .pentatonic(-2), 0.54, -0.42)]),
        Style(id: "pop-solfege", name: "Pop Solfège", symbol: "music.note.list",
              hint: "Thirds above and below",
              voices: [voice("High", "arrowtriangle.up.fill", .scale(2), 0.58, 0.40), voice("Low", "arrowtriangle.down.fill", .scale(-2), 0.50, -0.40)]),
        Style(id: "pentatonic", name: "Pentatonic Stack", symbol: "circle.grid.cross",
              hint: "Five-note scale on both sides, wide and folky",
              voices: [voice("High", "arrowtriangle.up.fill", .pentatonic(2), 0.50, 0.48), voice("Low", "arrowtriangle.down.fill", .pentatonic(-2), 0.56, -0.48)]),
    ]

    /// Only the lead.
    public static let solo = Style(id: "solo", name: "Just you", symbol: "person.fill", hint: "The melody alone", voices: [])

    public static func with(id: String?) -> Style {
        if id == solo.id { return solo }
        return all.first { $0.id == id } ?? all[0]
    }
}
