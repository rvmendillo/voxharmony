import Foundation

/// A tune in the public domain, written as notes. Tests and screenshots sing it with `SyntheticVoice`.
public struct Melody: Sendable {
    public var name: String
    public var beatsPerMinute: Double
    /// A MIDI number and a length in beats. Nil is a rest.
    public var notes: [(midi: Int?, beats: Double)]

    public init(name: String, beatsPerMinute: Double, notes: [(midi: Int?, beats: Double)]) {
        self.name = name; self.beatsPerMinute = beatsPerMinute; self.notes = notes
    }

    /// The notes with times. Consonants and vowels take turns, as in sung words.
    public func sung(transposedBy semitones: Int = 0, leadIn: Double = 0.4) -> [SyntheticVoice.Note] {
        let beat = 60 / beatsPerMinute
        var time = leadIn, out: [SyntheticVoice.Note] = []
        for (i, n) in notes.enumerated() {
            let length = n.beats * beat
            if let midi = n.midi {
                let detached = i % 4 == 0
                out.append(.init(midi: Double(midi + semitones), start: time, duration: length - (detached ? 0.09 : 0),
                                 vowel: SyntheticVoice.Vowel(rawValue: i % 5)!, consonant: i % 4 == 1 && i > 0 ? .s : nil))
            }
            time += length
        }
        return out
    }

    /// Starts with mi, re, do.
    public static let mary = Melody(name: "Mary Had a Little Lamb", beatsPerMinute: 100, notes: [
        (64, 1), (62, 1), (60, 1), (62, 1), (64, 1), (64, 1), (64, 2),
        (62, 1), (62, 1), (62, 2), (64, 1), (67, 1), (67, 2),
        (64, 1), (62, 1), (60, 1), (62, 1), (64, 1), (64, 1), (64, 1), (64, 1),
        (62, 1), (62, 1), (64, 1), (62, 1), (60, 4),
    ])
}
