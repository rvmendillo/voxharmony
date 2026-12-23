import Foundation

/// A chord as root and kind.
public struct Chord: Codable, Hashable, Sendable {
    public enum Kind: String, Codable, CaseIterable, Sendable {
        case major, minor, dominant7, major7, minor7, sus4, sus2, diminished, halfDiminished, diminished7, augmented

        /// Semitones above the root.
        public var steps: [Int] {
            switch self {
            case .major: [0, 4, 7]
            case .minor: [0, 3, 7]
            case .dominant7: [0, 4, 7, 10]
            case .major7: [0, 4, 7, 11]
            case .minor7: [0, 3, 7, 10]
            case .sus4: [0, 5, 7]
            case .sus2: [0, 2, 7]
            case .diminished: [0, 3, 6]
            case .halfDiminished: [0, 3, 6, 10]
            case .diminished7: [0, 3, 6, 9]
            case .augmented: [0, 4, 8]
            }
        }

        /// What songbooks write after the root.
        public var suffix: String {
            switch self {
            case .major: ""
            case .minor: "m"
            case .dominant7: "7"
            case .major7: "maj7"
            case .minor7: "m7"
            case .sus4: "sus4"
            case .sus2: "sus2"
            case .diminished: "dim"
            case .halfDiminished: "m7♭5"
            case .diminished7: "dim7"
            case .augmented: "aug"
            }
        }

        /// How a musician says it.
        public var spoken: String {
            switch self {
            case .major: "major"
            case .minor: "minor"
            case .dominant7: "seven"
            case .major7: "major seven"
            case .minor7: "minor seven"
            case .sus4: "suspended four"
            case .sus2: "suspended two"
            case .diminished: "diminished"
            case .halfDiminished: "half diminished"
            case .diminished7: "diminished seven"
            case .augmented: "augmented"
            }
        }
    }

    /// Pitch class, 0 is C.
    public var root: Int
    public var kind: Kind

    public init(_ root: Int, _ kind: Kind = .major) { self.root = PitchClass.of(root); self.kind = kind }

    /// The pitch classes, from the root up.
    public var classes: [Int] { kind.steps.map { PitchClass.of(root + $0) } }

    public func contains(_ midi: Int) -> Bool { kind.steps.contains(PitchClass.of(midi - root)) }

    /// Without its seventh.
    public var triad: Chord {
        switch kind {
        case .dominant7, .major7: Chord(root, .major)
        case .minor7: Chord(root, .minor)
        case .halfDiminished, .diminished7: Chord(root, .diminished)
        default: self
        }
    }

    public func name(in key: Key? = nil) -> String { PitchClass.name(root, in: key) + kind.suffix }

    public func spokenName(in key: Key? = nil) -> String { PitchClass.name(root, in: key) + " " + kind.spoken }

    /// The chords that a key is built from: a triad on each of its notes. A minor key also has the major chord on its fifth
    /// note, which leads home.
    public static func family(of key: Key) -> [Chord] {
        let kinds: [Kind] = key.mode == .major ? [.major, .minor, .minor, .major, .major, .minor, .diminished]
            : [.minor, .diminished, .major, .minor, .minor, .major, .major]
        let triads = zip(key.mode.steps, kinds).map { Chord(key.tonic + $0, $1) }
        return key.mode == .major ? triads : triads + [Chord(key.tonic + 7, .major)]
    }
}

/// A chord and the time in which it sounds.
public struct ChordSpan: Codable, Hashable, Sendable {
    public var start: Double
    public var end: Double
    /// Nil where no chord is played.
    public var chord: Chord?
    /// How sure the app is, 0 to 1. A chord that the singer chose has 1.
    public var confidence: Double

    /// Below this confidence a chord is shown as a guess (E04-REQ-06).
    public static let sure = 0.5

    public init(start: Double, end: Double, chord: Chord?, confidence: Double = 1) {
        self.start = start; self.end = end; self.chord = chord; self.confidence = confidence
    }
}

extension [ChordSpan] {
    /// The place of the span that holds this moment.
    public func index(at time: Double) -> Int? {
        var low = 0, high = count
        while low < high {
            let middle = (low + high) / 2
            if self[middle].start <= time { low = middle + 1 } else { high = middle }
        }
        return low > 0 && time < self[low - 1].end ? low - 1 : nil
    }

    /// The chord that sounds for the longest part of a stretch of time.
    public func chord(from start: Double, to end: Double) -> Chord? {
        var best: (chord: Chord?, time: Double) = (nil, 0), sums: [Chord: Double] = [:]
        for span in self where span.end > start && span.start < end {
            guard let chord = span.chord else { continue }
            let time = Swift.min(span.end, end) - Swift.max(span.start, start) + (sums[chord] ?? 0)
            sums[chord] = time
            if time > best.time { best = (chord, time) }
        }
        return best.chord
    }

    /// These chords with others laid over them. What a new chord covers only in part stays in the rest.
    public func covered(by edits: [ChordSpan]) -> [ChordSpan] {
        var out = self
        for edit in edits where edit.end > edit.start {
            out = out.flatMap { span -> [ChordSpan] in
                guard span.end > edit.start, span.start < edit.end else { return [span] }
                var parts: [ChordSpan] = []
                if span.start < edit.start - 0.01 { parts.append(ChordSpan(start: span.start, end: edit.start, chord: span.chord, confidence: span.confidence)) }
                if span.end > edit.end + 0.01 { parts.append(ChordSpan(start: edit.end, end: span.end, chord: span.chord, confidence: span.confidence)) }
                return parts
            }
            out.append(edit)
            out.sort { $0.start < $1.start }
        }
        return out
    }
}
