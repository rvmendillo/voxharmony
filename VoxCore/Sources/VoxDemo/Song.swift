// Not in builds for a device: the app never sings with this voice (INV-1, AD-11).
#if DEBUG || targetEnvironment(simulator) || !os(iOS)
import Foundation
import VoxCore

/// A tune in the public domain with the chords that songbooks give it. Tests and screenshots sing it with `SyntheticVoice`.
public struct Song: Sendable {
    public var name: String
    public var key: Key
    public var beatsPerBar: Int
    public var beatsPerMinute: Double
    /// MIDI numbers with lengths in beats. Nil is a rest.
    public var notes: [(midi: Int?, beats: Double)]
    /// Beats before the first bar line.
    public var pickup: Double
    /// Triads with lengths in beats, from the first bar line on.
    public var chords: [(root: Int, isMinor: Bool, beats: Double)]

    /// "E4:1 D4:0.5 -:2" is mi for a beat, re for half a beat and a rest of two beats. "Am:4" is four beats of A minor.
    init(_ name: String, key: Key, beatsPerBar: Int, beatsPerMinute: Double, melody: String, pickup: Double = 0, chords: String) {
        self.name = name; self.key = key; self.beatsPerBar = beatsPerBar; self.beatsPerMinute = beatsPerMinute; self.pickup = pickup
        notes = melody.split(whereSeparator: { $0 == " " || $0 == "|" }).map { word in
            let parts = word.split(separator: ":")
            return (Song.midi(parts[0]), parts.count > 1 ? Double(parts[1])! : 1)
        }
        self.chords = chords.split(separator: " ").map { word in
            let parts = word.split(separator: ":"), isMinor = parts[0].hasSuffix("m")
            return (Song.midi((isMinor ? parts[0].dropLast() : parts[0]) + "4")! % 12, isMinor, Double(parts[1])!)
        }
    }

    private static func midi(_ text: Substring) -> Int? {
        guard let first = text.first, let base = ["C": 0, "D": 2, "E": 4, "F": 5, "G": 7, "A": 9, "B": 11][first] else { return nil }
        let isSharp = text.dropFirst().first == "#"
        return 12 * (Int(text.dropFirst(isSharp ? 2 : 1))! + 1) + base + (isSharp ? 1 : 0)
    }

    public var beats: Double { notes.reduce(0) { $0 + $1.beats } }

    /// The notes with times, for the voice. Consonants and vowels take turns, as in sung words.
    public func sung(transposedBy semitones: Int = 0, speed: Double = 1, leadIn: Double = 0.4) -> [SyntheticVoice.Note] {
        let beat = 60 / (beatsPerMinute * speed)
        var time = leadIn, out: [SyntheticVoice.Note] = []
        for (i, note) in notes.enumerated() {
            let length = note.beats * beat
            if let midi = note.midi {
                out.append(.init(midi: Double(midi + semitones), start: time, duration: length - (i % 4 == 0 ? 0.09 : 0),
                                 vowel: SyntheticVoice.Vowel(rawValue: i % 5)!, consonant: i % 4 == 1 ? .s : nil))
            }
            time += length
        }
        return out
    }

    /// The same notes as the app would hear them from a perfect listener.
    public func heard(transposedBy semitones: Int = 0, speed: Double = 1, leadIn: Double = 0.4) -> [SungNote] {
        sung(transposedBy: semitones, speed: speed, leadIn: leadIn).map { SungNote(start: $0.start, end: $0.end, midi: Int($0.midi)) }
    }

    /// Starts with mi, re, do.
    public static let mary = all[3]

    public static let all: [Song] = [
        Song("Twinkle, Twinkle, Little Star", key: Key(tonic: 0, mode: .major), beatsPerBar: 4, beatsPerMinute: 100,
             melody: "C4 C4 G4 G4 | A4 A4 G4:2 | F4 F4 E4 E4 | D4 D4 C4:2 | G4 G4 F4 F4 | E4 E4 D4:2 | G4 G4 F4 F4 | E4 E4 D4:2 | "
                 + "C4 C4 G4 G4 | A4 A4 G4:2 | F4 F4 E4 E4 | D4 D4 C4:2",
             chords: "C:4 F:2 C:2 F:2 C:2 G:2 C:2 C:2 F:2 C:2 G:2 C:2 F:2 C:2 G:2 C:4 F:2 C:2 F:2 C:2 G:2 C:2"),
        Song("Ode to Joy", key: Key(tonic: 0, mode: .major), beatsPerBar: 4, beatsPerMinute: 112,
             melody: "E4 E4 F4 G4 | G4 F4 E4 D4 | C4 C4 D4 E4 | E4:1.5 D4:0.5 D4:2 | E4 E4 F4 G4 | G4 F4 E4 D4 | C4 C4 D4 E4 | "
                 + "D4:1.5 C4:0.5 C4:2 | D4 D4 E4 C4 | D4 E4:0.5 F4:0.5 E4 C4 | D4 E4:0.5 F4:0.5 E4 D4 | C4 D4 G3:2 | "
                 + "E4 E4 F4 G4 | G4 F4 E4 D4 | C4 C4 D4 E4 | D4:1.5 C4:0.5 C4:2",
             chords: "C:4 G:4 C:4 G:4 C:4 G:4 C:4 G:2 C:2 G:2 C:2 G:2 C:2 G:2 E:2 Am:2 G:2 C:4 G:4 C:4 G:2 C:2"),
        Song("Amazing Grace", key: Key(tonic: 0, mode: .major), beatsPerBar: 3, beatsPerMinute: 84,
             melody: "G3 | C4:2 E4:0.5 C4:0.5 | E4:2 D4 | C4:2 A3 | G3:2 G3 | C4:2 E4:0.5 C4:0.5 | E4:2 D4 | G4:5 E4 | "
                 + "G4:2 E4:0.5 C4:0.5 | E4:2 D4 | C4:2 A3 | G3:2 G3 | C4:2 E4:0.5 C4:0.5 | E4:2 D4 | C4:5", pickup: 1,
             chords: "C:6 F:3 C:3 C:6 G:6 C:6 F:3 C:3 C:3 G:3 C:5"),
        Song("Mary Had a Little Lamb", key: Key(tonic: 0, mode: .major), beatsPerBar: 4, beatsPerMinute: 104,
             melody: "E4 D4 C4 D4 | E4 E4 E4:2 | D4 D4 D4:2 | E4 G4 G4:2 | E4 D4 C4 D4 | E4 E4 E4 E4 | D4 D4 E4 D4 | C4:4", chords: "C:8 G:4 C:4 C:8 G:4 C:4"),
        Song("London Bridge", key: Key(tonic: 0, mode: .major), beatsPerBar: 4, beatsPerMinute: 108,
             melody: "G4:1.5 A4:0.5 G4 F4 | E4 F4 G4:2 | D4 E4 F4:2 | E4 F4 G4:2 | G4:1.5 A4:0.5 G4 F4 | E4 F4 G4:2 | D4:2 G4:2 | E4 C4:3", chords: "C:8 G:4 C:4 C:8 G:4 C:4"),
        Song("Frère Jacques", key: Key(tonic: 0, mode: .major), beatsPerBar: 4, beatsPerMinute: 104,
             melody: "C4 D4 E4 C4 | C4 D4 E4 C4 | E4 F4 G4:2 | E4 F4 G4:2 | G4:0.5 A4:0.5 G4:0.5 F4:0.5 E4 C4 | "
                 + "G4:0.5 A4:0.5 G4:0.5 F4:0.5 E4 C4 | C4 G3 C4:2 | C4 G3 C4:2", chords: "C:32"),
        Song("When the Saints Go Marching In", key: Key(tonic: 0, mode: .major), beatsPerBar: 4, beatsPerMinute: 120,
             melody: "C4 E4 F4 | G4:4 | -:1 C4 E4 F4 | G4:4 | -:1 C4 E4 F4 | G4:2 E4:2 | C4:2 E4:2 | D4:4 | -:1 E4 E4 D4 | C4:3 C4 | "
                 + "E4:2 G4:2 | G4 F4:3 | -:2 E4 F4 | G4:2 E4:2 | C4:2 D4:2 | C4:4", pickup: 3, chords: "C:24 G:8 C:8 F:8 C:6 G:2 C:4"),
        Song("Auld Lang Syne", key: Key(tonic: 0, mode: .major), beatsPerBar: 4, beatsPerMinute: 92,
             melody: "G3 | C4:1.5 C4:0.5 C4 E4 | D4:1.5 C4:0.5 D4 E4 | C4:1.5 C4:0.5 E4 G4 | A4:3 A4 | G4:1.5 E4:0.5 E4 C4 | "
                 + "D4:1.5 C4:0.5 D4 E4 | C4:1.5 A3:0.5 A3 G3 | C4:3", pickup: 1, chords: "C:4 G:4 C:4 F:4 C:4 G:4 F:2 G:2 C:3"),
        Song("Oh! Susanna", key: Key(tonic: 0, mode: .major), beatsPerBar: 4, beatsPerMinute: 116,
             melody: "C4:0.5 D4:0.5 | E4 G4 G4:1.5 A4:0.5 | G4 E4 C4:1.5 D4:0.5 | E4 E4 D4 C4 | D4:3 C4:0.5 D4:0.5 | "
                 + "E4 G4 G4:1.5 A4:0.5 | G4 E4 C4:1.5 D4:0.5 | E4 E4 D4 D4 | C4:4 | F4:2 F4:2 | A4 A4:2 A4 | G4 G4 E4 C4 | "
                 + "D4:3 C4:0.5 D4:0.5 | E4 G4 G4:1.5 A4:0.5 | G4 E4 C4:1.5 D4:0.5 | E4 E4 D4 D4 | C4:4", pickup: 1,
             chords: "C:12 G:4 C:8 C:2 G:2 C:4 F:8 C:4 G:4 C:8 C:2 G:2 C:4"),
        Song("Silent Night", key: Key(tonic: 0, mode: .major), beatsPerBar: 3, beatsPerMinute: 88,
             melody: "G4:1.5 A4:0.5 G4 | E4:3 | G4:1.5 A4:0.5 G4 | E4:3 | D5:2 D5 | B4:3 | C5:2 C5 | G4:3 | A4:2 A4 | "
                 + "C5:1.5 B4:0.5 A4 | G4:1.5 A4:0.5 G4 | E4:3 | A4:2 A4 | C5:1.5 B4:0.5 A4 | G4:1.5 A4:0.5 G4 | E4:3 | D5:2 D5 | "
                 + "F5:1.5 D5:0.5 B4 | C5:3 | E5:3 | C5:1.5 G4:0.5 E4 | G4:1.5 F4:0.5 D4 | C4:3",
             chords: "C:12 G:6 C:6 F:6 C:6 F:6 C:6 G:6 C:6 C:3 G:3 C:3"),
        Song("Greensleeves", key: Key(tonic: 9, mode: .minor), beatsPerBar: 3, beatsPerMinute: 108,
             melody: "A4 | C5:2 D5 | E5:1.5 F5:0.5 E5 | D5:2 B4 | G4:1.5 A4:0.5 B4 | C5:2 A4 | A4:1.5 G#4:0.5 A4 | B4:2 G#4 | "
                 + "E4:2 A4 | C5:2 D5 | E5:1.5 F5:0.5 E5 | D5:2 B4 | G4:1.5 A4:0.5 B4 | C5:1.5 B4:0.5 A4 | G#4:1.5 F#4:0.5 G#4 | "
                 + "A4:3 | A4:2", pickup: 1,
             chords: "Am:3 C:3 G:3 Em:3 Am:3 F:3 E:6 Am:3 C:3 G:3 Em:3 Am:3 E:3 Am:5"),
        Song("God Rest Ye Merry, Gentlemen", key: Key(tonic: 4, mode: .minor), beatsPerBar: 4, beatsPerMinute: 116,
             melody: "E4 | E4 B4 B4 A4 | G4 F#4 E4 D4 | E4 F#4 G4 A4 | B4:3 E4 | E4 B4 B4 A4 | G4 F#4 E4 D4 | E4 F#4 G4 A4 | "
                 + "B4:3 B4 | C5 A4 B4 C5 | D5 E5 B4 A4 | G4 E4 F#4 G4 | A4:2 G4 A4 | B4:2 C5 B4 | B4 A4 G4 F#4 | E4:4", pickup: 1,
             chords: "Em:4 Em:4 C:4 B:4 Em:4 Em:4 C:4 B:4 Am:4 G:4 Em:4 D:4 G:4 B:4 Em:4"),
        Song("Drunken Sailor", key: Key(tonic: 2, mode: .minor), beatsPerBar: 4, beatsPerMinute: 120,
             melody: "A4 A4:0.5 A4:0.5 A4 A4:0.5 A4:0.5 | A4 D4 F4 A4 | G4 G4:0.5 G4:0.5 G4 G4:0.5 G4:0.5 | G4 C4 E4 G4 | "
                 + "A4 A4:0.5 A4:0.5 A4 A4:0.5 A4:0.5 | A4 B4 C5 D5 | C5 A4 G4 E4 | D4:2 D4:2", chords: "Dm:8 C:8 Dm:8 C:4 Dm:4"),
        Song("Joshua Fit the Battle of Jericho", key: Key(tonic: 2, mode: .minor), beatsPerBar: 4, beatsPerMinute: 120,
             melody: "D4 C#4 D4 E4 | F4 F4 G4 G4 | A4:4 | G4 G4:3 | A4 A4:3 | D4 C#4 D4 E4 | F4 F4 G4 G4 | A4 A4 G4 F4 | E4:2 D4:2", chords: "Dm:12 C:4 Dm:4 Dm:8 Dm:2 Gm:2 A:2 Dm:2"),
        Song("We Three Kings", key: Key(tonic: 4, mode: .minor), beatsPerBar: 3, beatsPerMinute: 126,
             melody: "B4:2 A4 | G4:2 E4 | F#4 G4 F#4 | E4:3 | B4:2 A4 | G4:2 E4 | F#4 G4 F#4 | E4:3 | G4:2 G4 | A4:2 A4 | B4:2 B4 | "
                 + "D5 C5 B4 | A4 B4 A4 | G4:2 F#4 | E4:3", chords: "Em:6 B:3 Em:3 Em:6 B:3 Em:3 G:3 D:3 G:3 G:3 D:3 B:3 Em:3"),
    ]
}
#endif
