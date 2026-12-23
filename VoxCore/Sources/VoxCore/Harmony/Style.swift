import Foundation

/// How a harmony voice finds its notes.
public enum VoiceRule: Hashable, Sendable {
    /// Steps of the seven-note scale. Two up is a third above: mi, re, do gives sol, fa, mi.
    case scale(Int)
    /// Steps of the pentatonic scale. Two down: mi, re, do gives do, la, sol. A phrase can end with another number of steps.
    case pentatonic(Int, ending: Int? = nil)
    case octaves(Int)
    /// A note of the chord, counted from the lead, for a lead on its root, its third and its fifth. -1 is the next one below.
    case chord(root: Int, third: Int, fifth: Int)
    /// Thirds, sevenths and ninths of the chord, above the lead with 1 and below it with -1.
    case jazz(Int)
    /// Runs under long notes, and silence in between.
    case improvised
    /// The root of the chord, far below the lead.
    case bass
    /// No notes: a beat made with the mouth.
    case percussion
}

/// One harmony part of a style.
public struct Voice: Hashable, Sendable {
    public var name: String
    /// An SF Symbol, so that voices differ by more than their colour.
    public var symbol: String
    public var rule: VoiceRule
    /// The balance before the singer changes it.
    public var strip: Strip
    /// Below 1 for a larger singer.
    public var formant: Double
    /// Sings with closed lips, without words.
    public var isHummed: Bool

    public init(_ name: String, _ symbol: String, _ rule: VoiceRule, level: Double, pan: Double, formant: Double = 1, isHummed: Bool = false) {
        self.name = name; self.symbol = symbol; self.rule = rule; strip = Strip(level: level, pan: pan)
        self.formant = formant; self.isHummed = isHummed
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

    private static func voice(_ name: String, _ symbol: String, _ rule: VoiceRule, _ level: Double, _ pan: Double, formant: Double = 1, hum: Bool = false) -> Voice {
        Voice(name, symbol, rule, level: level * harmonyLevel, pan: pan, formant: formant, isHummed: hum)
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
        Style(id: "full-acapella", name: "Full Acapella", symbol: "person.3.sequence",
              hint: "A whole group: high, middle, low and a deep bass",
              voices: [voice("High", "arrowtriangle.up.fill", .chord(root: 1, third: 1, fifth: 1), 0.40, 0.46), voice("Middle", "minus", .chord(root: -1, third: -1, fifth: -1), 0.48, -0.46),
                       voice("Low", "arrowtriangle.down.fill", .chord(root: -2, third: -2, fifth: -2), 0.44, 0.18), voice("Bass", "speaker.wave.3.fill", .bass, 0.70, 0, formant: 0.86)]),
        Style(id: "barbershop", name: "Barbershop", symbol: "mustache",
              hint: "Four parts close together, with you as the lead",
              voices: [voice("Tenor", "arrowtriangle.up.fill", .chord(root: 1, third: 1, fifth: 1), 0.42, 0.34), voice("Baritone", "minus", .chord(root: -1, third: -1, fifth: -1), 0.54, -0.34),
                       voice("Bass", "speaker.wave.3.fill", .bass, 0.72, 0, formant: 0.86)]),
        Style(id: "humming-choir", name: "Humming Choir", symbol: "mouth",
              hint: "Closed lips behind your words",
              voices: [voice("High", "arrowtriangle.up.fill", .chord(root: 1, third: 1, fifth: 1), 0.46, 0.60, hum: true), voice("Middle", "minus", .chord(root: -1, third: -1, fifth: -1), 0.56, -0.60, hum: true),
                       voice("Low", "arrowtriangle.down.fill", .chord(root: -2, third: -2, fifth: -2), 0.54, 0.22, hum: true), voice("Bass", "speaker.wave.3.fill", .bass, 0.66, -0.1, formant: 0.86, hum: true)]),
        // The next four follow the interval shares measured in the owner's samples (E05-REQ-05).
        Style(id: "acapella-triad", name: "Acapella Triad", symbol: "person.3.fill",
              hint: "Close chords under your voice",
              voices: [voice("Middle", "minus", .chord(root: -1, third: -1, fifth: -1), 0.60, -0.34), voice("Low", "arrowtriangle.down.fill", .chord(root: -2, third: -2, fifth: -2), 0.58, 0.34)]),
        Style(id: "choir-stack", name: "Choir Stack", symbol: "building.columns.fill",
              hint: "A full chord around you, with octaves",
              // Sol, do, mi and an octave on top: the chord stays where it is while the lead moves in it.
              voices: [voice("High", "arrowtriangle.up.fill", .chord(root: 3, third: 1, fifth: -1), 0.42, 0.50), voice("Middle", "minus", .chord(root: 1, third: -1, fifth: -2), 0.50, -0.50),
                       voice("Low", "arrowtriangle.down.fill", .chord(root: -1, third: -2, fifth: -3), 0.54, 0)]),
        Style(id: "open-tides", name: "Open Tides", symbol: "water.waves",
              hint: "Wide fourths and fifths, calm and open",
              voices: [voice("High", "arrowtriangle.up.fill", .chord(root: 2, third: 2, fifth: 1), 0.46, 0.46), voice("Low", "arrowtriangle.down.fill", .chord(root: -1, third: -1, fifth: -2), 0.56, -0.46)]),
        Style(id: "pentatonic-parallel", name: "Pentatonic Parallel", symbol: "line.3.horizontal",
              hint: "Two voices below that move with you, like a folk choir",
              voices: [voice("Middle", "minus", .pentatonic(-2), 0.56, 0.38), voice("Low", "arrowtriangle.down.fill", .pentatonic(-4, ending: -5), 0.54, -0.38)]),
        Style(id: "wide-halo", name: "Wide Halo", symbol: "person.3.sequence.fill",
              hint: "Harmony with soft octaves around it",
              voices: [voice("Low", "arrowtriangle.down.fill", .pentatonic(-2), 0.42, -0.58), voice("High", "arrowtriangle.up.fill", .scale(2), 0.48, 0.44),
                       voice("Octave below", "chevron.down.2", .octaves(-1), 0.18, -0.18), voice("Octave above", "chevron.up.2", .octaves(1), 0.14, 0.18)]),
        Style(id: "jazz-color", name: "Jazz Color", symbol: "sparkles",
              hint: "Sevenths and ninths of every chord",
              voices: [voice("High", "arrowtriangle.up.fill", .jazz(1), 0.52, 0.44), voice("Low", "arrowtriangle.down.fill", .jazz(-1), 0.46, -0.44)]),
        Style(id: "pop-jazz-stack", name: "Pop + Jazz", symbol: "music.quarternote.3",
              hint: "A pop third above, jazz around it",
              voices: [voice("High", "arrowtriangle.up.fill", .scale(2), 0.52, 0.36), voice("Low", "arrowtriangle.down.fill", .jazz(-1), 0.44, -0.46),
                       voice("Color", "sparkle", .jazz(1), 0.28, 0.62)]),
    ]

    /// An improvised line that can join every style.
    public static let beatbox = voice("Beatbox", "mouth.fill", .percussion, 0.90, 0)
    public static let adLib = voice("Ad-lib", "scribble.variable", .improvised, 0.60, 0.16)

    /// Only the lead.
    public static let solo = Style(id: "solo", name: "Just you", symbol: "person.fill", hint: "The melody alone", voices: [])

    public static func with(id: String?) -> Style {
        if id == solo.id { return solo }
        return all.first { $0.id == id } ?? all[0]
    }
}
