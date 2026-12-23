import Foundation

/// Movable-do syllables.
public enum Solfege {
    private static let plain = ["do", "di", "re", "me", "mi", "fa", "fi", "sol", "si", "la", "te", "ti"]
    private static let rising = ["do", "di", "re", "ri", "mi", "fa", "fi", "sol", "si", "la", "li", "ti"]
    private static let falling = ["do", "ra", "re", "me", "mi", "fa", "se", "sol", "le", "la", "te", "ti"]

    /// `next` is the note that follows. A note outside the scale is named after the way the tune moves on.
    public static func syllable(_ midi: Int, in key: Key, next: Int? = nil) -> String {
        let step = PitchClass.of(midi - key.doClass)
        guard let next, next != midi else { return plain[step] }
        return next > midi ? rising[step] : falling[step]
    }

    public static func syllables(_ notes: [SungNote], in key: Key) -> [String] {
        notes.indices.map { i in syllable(notes[i].midi, in: key, next: i + 1 < notes.count ? notes[i + 1].midi : nil) }
    }
}
