import Foundation

/// A tonic with a major or minor scale.
public struct Key: Codable, Hashable, Sendable {
    public enum Mode: String, Codable, CaseIterable, Sendable {
        case major, minor
        public var steps: [Int] { self == .major ? [0, 2, 4, 5, 7, 9, 11] : [0, 2, 3, 5, 7, 8, 10] }
        public var pentatonicSteps: [Int] { self == .major ? [0, 2, 4, 7, 9] : [0, 3, 5, 7, 10] }
    }

    /// 0 is C, 11 is B.
    public var tonic: Int
    public var mode: Mode

    public init(tonic: Int, mode: Mode) {
        self.tonic = PitchClass.of(tonic)
        self.mode = mode
    }

    public static let all: [Key] = Mode.allCases.flatMap { mode in (0..<12).map { Key(tonic: $0, mode: mode) } }

    /// The pitch class called "do". In a minor key the tonic is la, so its own notes need no altered syllables.
    public var doClass: Int { mode == .major ? tonic : PitchClass.of(tonic + 3) }

    /// Sharps in the key signature, or minus the number of flats.
    /// Six of either are the same keys; musicians write F♯ major but E♭ minor.
    public var fifths: Int { doClass == 6 && mode == .minor ? -6 : [0, -5, 2, -3, 4, -1, 6, 1, -4, 3, -2, 5][doClass] }

    public var name: String { PitchClass.name(tonic, in: self) + (mode == .major ? " major" : " minor") }
    public var shortName: String { PitchClass.name(tonic, in: self) + (mode == .major ? "" : "m") }

    public func contains(_ midi: Int) -> Bool { mode.steps.contains(PitchClass.of(midi - tonic)) }
}

public enum PitchClass {
    /// The pitch class of any MIDI number or offset, 0 to 11.
    public static func of(_ midi: Int) -> Int { wrap(midi, 12) }

    /// Remainder that is never negative.
    public static func wrap(_ value: Int, _ size: Int) -> Int { ((value % size) + size) % size }

    private static let sharps = ["C", "C♯", "D", "D♯", "E", "F", "F♯", "G", "G♯", "A", "A♯", "B"]
    private static let flats = ["C", "D♭", "D", "E♭", "E", "F", "G♭", "G", "A♭", "A", "B♭", "B"]
    private static let usual = ["C", "C♯", "D", "E♭", "E", "F", "F♯", "G", "A♭", "A", "B♭", "B"]

    /// Written as the key signature suggests. Without a key, as most songbooks do.
    public static func name(_ pitchClass: Int, in key: Key? = nil) -> String {
        guard let key else { return usual[of(pitchClass)] }
        let fifths = key.fifths
        return (fifths == 0 ? usual : fifths > 0 ? sharps : flats)[of(pitchClass)]
    }

    /// With its octave: middle C is C4.
    public static func fullName(_ midi: Int, in key: Key? = nil) -> String {
        name(midi, in: key) + String(Int((Double(midi) / 12).rounded(.down)) - 1)
    }
}
