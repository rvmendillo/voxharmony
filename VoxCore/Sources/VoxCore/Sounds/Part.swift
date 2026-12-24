import Foundation

/// A note of an instrument or a drum, counted in beats of the song, so that it stays on its beat when the tempo changes
/// (E10-REQ-09). Beat 0 is the first one of the first whole bar.
public struct PartNote: Codable, Hashable, Identifiable, Sendable {
    public let id: UUID
    public var beat: Double
    public var length: Double
    public var midi: Int
    /// 0 to 1.
    public var level: Double

    public static let shortest = 0.0625

    public init(id: UUID = UUID(), beat: Double, length: Double, midi: Int, level: Double = 0.8) {
        self.id = id; self.beat = beat; self.length = length; self.midi = midi; self.level = level
    }
}

/// Notes for one instrument.
public struct InstrumentPart: Codable, Hashable, Sendable {
    /// General MIDI number, 0 to 127.
    public var program: Int
    /// Notes stand for drums and not for pitches.
    public var isDrums: Bool
    public var notes: [PartNote]
    public init(program: Int, isDrums: Bool = false, notes: [PartNote] = []) { self.program = program; self.isDrums = isDrums; self.notes = notes }

    /// The ones that the app offers first. An imported MIDI file can bring any other.
    public static let usual: [(program: Int, name: String)] = [
        (0, "Piano"), (4, "Electric Piano"), (16, "Organ"), (24, "Guitar"), (33, "Bass"), (38, "Synth Bass"), (48, "Strings"), (52, "Choir Aahs"), (53, "Voice Oohs"),
        (89, "Warm Pad"), (11, "Vibraphone"), (56, "Trumpet"), (65, "Saxophone"), (73, "Flute"),
    ]
    public static func name(_ program: Int) -> String { usual.first { $0.program == program }?.name ?? "Instrument \(program + 1)" }

    @discardableResult
    public mutating func add(_ midi: Int, at beat: Double, length: Double = 1) -> UUID {
        let note = PartNote(beat: max(0, beat), length: max(PartNote.shortest, length), midi: min(127, max(0, midi)))
        notes.append(note)
        return note.id
    }
    public mutating func edit(_ id: UUID, _ change: (inout PartNote) -> Void) {
        guard let i = notes.firstIndex(where: { $0.id == id }) else { return }
        change(&notes[i])
        notes[i].beat = max(0, notes[i].beat); notes[i].length = max(PartNote.shortest, notes[i].length); notes[i].midi = min(127, max(0, notes[i].midi))
    }
    public mutating func remove(_ id: UUID) { notes.removeAll { $0.id == id } }
}

/// Patterns for drums, and where in the song they play (E10-REQ-01 to 03).
public struct DrumPart: Codable, Hashable, Sendable {
    public enum Kit: String, Codable, CaseIterable, Sendable {
        case mouth, studio, electric
        public var name: String { switch self { case .mouth: "Mouth"; case .studio: "Studio"; case .electric: "Electric" } }
        var program: Int { self == .electric ? 24 : 0 }
    }

    /// The rows of the sequencer with their General MIDI notes.
    public static let sounds: [(name: String, midi: Int)] = [
        ("Kick", 36), ("Snare", 38), ("Hat", 42), ("Open hat", 46), ("Clap", 39), ("Snap", 37), ("Low tom", 45), ("High tom", 50), ("Shaker", 70), ("Crash", 49),
    ]
    public static let steps = 16
    public static let mostPatterns = 4

    public struct Pattern: Codable, Hashable, Sendable {
        /// Level of every step, 0 for silence. One row for each sound.
        public var rows: [[Double]]
        public init() { rows = [[Double]](repeating: [Double](repeating: 0, count: DrumPart.steps), count: DrumPart.sounds.count) }
        public init(_ hits: [String: String]) {
            self.init()
            // "x" is a hit, "o" a soft one.
            for (name, line) in hits {
                guard let row = DrumPart.sounds.firstIndex(where: { $0.name == name }) else { continue }
                let marks = line.filter { $0 != " " }.prefix(DrumPart.steps)
                for (i, mark) in marks.enumerated() { rows[row][i] = mark == "x" ? 1 : mark == "o" ? 0.5 : 0 }
            }
        }
        public var isEmpty: Bool { rows.allSatisfy { $0.allSatisfy { $0 == 0 } } }
        /// Nothing, a hit, a soft one, and nothing again.
        public mutating func tap(_ row: Int, _ step: Int) { rows[row][step] = rows[row][step] == 0 ? 1 : rows[row][step] == 1 ? 0.5 : 0 }
    }

    public var kit: Kit
    public var patterns: [Pattern]
    /// The pattern of each bar, or nil for silence. Later bars repeat the last ones: see `pattern(ofBar:)`.
    public var bars: [Int?]
    /// 0 to 1. At 1 every second step comes a third of a step late, as in a shuffle.
    public var swing: Double

    public init(kit: Kit = .mouth, patterns: [Pattern] = [DrumPart.first], bars: [Int?] = [0], swing: Double = 0) {
        self.kit = kit; self.patterns = patterns; self.bars = bars; self.swing = swing
    }

    public static let first = Pattern(["Kick": "x... .... x.x. ....", "Snare": ".... x... .... x...", "Hat": "x.o. x.o. x.o. x.o."])
    public static let ready: [(name: String, pattern: Pattern)] = [
        ("Boots and Cats", first),
        ("Four on the Floor", Pattern(["Kick": "x... x... x... x...", "Open hat": "..x. ..x. ..x. ..x.", "Clap": ".... x... .... x..."])),
        ("Half Time", Pattern(["Kick": "x... .... ..x. ....", "Snare": ".... .... x... ....", "Hat": "x.x. x.x. x.x. x.x."])),
        ("Hip Hop", Pattern(["Kick": "x..x .... ..x. ....", "Snare": ".... x..o .o.. x...", "Hat": "x.x. x.x. x.x. x.xo"])),
        ("Snaps", Pattern(["Snap": ".... x... .... x...", "Shaker": "o.o. o.o. o.o. o.o."])),
    ]

    public func pattern(ofBar bar: Int) -> Int? {
        guard bar >= 0, !bars.isEmpty else { return nil }
        return bar < bars.count ? bars[bar] : bars[bar % bars.count]
    }

    /// Puts a pattern on one bar. The bars before it that only repeated so far are written out.
    public mutating func put(_ pattern: Int?, onBar bar: Int, of count: Int) {
        guard bar >= 0 else { return }
        let all = max(count, bar + 1)
        bars = (0..<all).map { self.pattern(ofBar: $0) }
        bars[bar] = pattern
    }

    /// Takes a pattern away. The bars that played it are silent then, and one pattern always stays.
    public mutating func removePattern(_ pattern: Int) {
        guard patterns.count > 1, patterns.indices.contains(pattern) else { return }
        patterns.remove(at: pattern)
        bars = bars.map { $0 == pattern ? nil : $0.map { $0 > pattern ? $0 - 1 : $0 } }
    }

    /// Everything that sounds in a song.
    func notes(in song: SongFrame) -> [PartNote] {
        (0..<song.barCount).flatMap { notes(bar: $0, beatsPerBar: song.beats.beatsPerBar) }.filter { song.time(ofBeat: $0.beat) < song.length }
    }

    /// One bar as notes. A bar of three beats uses the first twelve steps.
    func notes(bar: Int, beatsPerBar: Int) -> [PartNote] {
        guard let p = pattern(ofBar: bar), patterns.indices.contains(p) else { return [] }
        var out: [PartNote] = []
        for (row, levels) in patterns[p].rows.enumerated() where DrumPart.sounds.indices.contains(row) {
            for step in 0..<(4 * beatsPerBar) {
                let level = levels[step % DrumPart.steps]
                guard level > 0 else { continue }
                let late = step % 2 == 1 ? min(1, max(0, swing)) / 3 : 0
                let beat = Double(bar * beatsPerBar) + (Double(step) + late) / 4
                out.append(PartNote(beat: beat, length: 0.2, midi: DrumPart.sounds[row].midi, level: level))
            }
        }
        return out
    }
}

/// An accompaniment that plays the chord lane (E10-REQ-07, 08).
public struct Backing: Codable, Hashable, Sendable {
    public struct Kind: Identifiable, Sendable {
        public let id: String, name: String, hint: String
        /// Programs of the chord instrument and of the bass.
        let chords: Int, bass: Int
    }

    public var id: String
    public init(id: String) { self.id = id }
    public var kind: Kind? { Backing.all.first { $0.id == id } }

    public static let all: [Kind] = [
        Kind(id: "oohs", name: "Oohs", hint: "A soft choir holds every chord", chords: 53, bass: 53),
        Kind(id: "doo-wop", name: "Doo-Wop", hint: "Short aahs on the off-beats over a walking bass", chords: 52, bass: 32),
        Kind(id: "piano", name: "Piano", hint: "Chords on every beat", chords: 0, bass: 33),
        Kind(id: "ballad", name: "Ballad", hint: "Broken chords on an electric piano", chords: 4, bass: 33),
        Kind(id: "pad", name: "Pad", hint: "Warm and still", chords: 89, bass: 38),
    ]

    /// Everything that sounds in a song.
    func notes(in song: SongFrame) -> (chords: [PartNote], bass: [PartNote]) {
        var spans: [(start: Double, end: Double, chord: Chord)] = []
        for span in song.chords {
            guard let chord = span.chord, span.start < song.length else { continue }
            // Chords begin on beats. A guess that lies beside one is moved onto it.
            let start = max(0, song.beat(at: span.start).rounded()), end = song.beat(at: min(span.end, song.length)).rounded()
            guard end > start else { continue }
            if let last = spans.last, last.chord == chord, last.end == start { spans[spans.count - 1].end = end } else { spans.append((start, end, chord)) }
        }
        return notes(spans, beatsPerBar: song.beats.beatsPerBar)
    }

    /// `spans` are the chords of the song in beats.
    func notes(_ spans: [(start: Double, end: Double, chord: Chord)], beatsPerBar: Int) -> (chords: [PartNote], bass: [PartNote]) {
        var chords: [PartNote] = [], bass: [PartNote] = [], hand: [Int] = [55, 60, 64], low = 40
        for (start, end, chord) in spans where end - start > 0.05 {
            hand = Backing.near(hand, chord)
            low = Backing.root(chord, near: low)
            let length = end - start
            // The start, and every whole beat of the song within this chord.
            var beats = [start], next = start.rounded(.up)
            while next < end - 0.01 { if next > start + 0.3 { beats.append(next) }; next += 1 }
            func strike(_ beat: Double, _ time: Double, _ level: Double) {
                for midi in hand { chords.append(PartNote(beat: beat, length: min(time, end - beat), midi: midi, level: level)) }
            }
            func pluck(_ beat: Double, _ time: Double, _ midi: Int, _ level: Double) { bass.append(PartNote(beat: beat, length: min(time, end - beat), midi: midi, level: level)) }
            switch id {
            case "oohs":
                strike(start, length, 0.6)
                pluck(start, length, low + 12, 0.7)
            case "pad":
                strike(start, length, 0.6)
                pluck(start, length, low, 0.7)
            case "doo-wop":
                let walk = [0, 1, 2, 1]
                for (k, beat) in beats.enumerated() {
                    let up = PitchClass.of(chord.classes[walk[k % 4]] - chord.root)
                    pluck(beat, 0.85, low + up, 0.8)
                    if beat + 0.7 < end { strike(beat + 2.0 / 3, 0.28, 0.65) }
                }
            case "ballad":
                let line = [hand[0], hand[1], hand[2], hand[1]]
                var beat = start, k = 0
                while beat < end - 0.01 {
                    chords.append(PartNote(beat: beat, length: min(1.5, end - beat), midi: line[k % 4], level: k % 4 == 0 ? 0.7 : 0.55))
                    beat += 0.5; k += 1
                }
                pluck(start, length, low, 0.7)
            default:
                for beat in beats { strike(beat, 0.9, beat == start ? 0.7 : 0.55) }
                pluck(start, 2, low, 0.8)
                if length > 3 { pluck(start + 2, length, low, 0.7) }
            }
        }
        return (chords, bass)
    }

    /// The root between E1 and D3 that lies closest to the bass note before.
    private static func root(_ chord: Chord, near last: Int) -> Int {
        let places = (28...50).filter { PitchClass.of($0) == chord.root }
        return places.min { abs($0 - last) < abs($1 - last) } ?? 36 + chord.root
    }

    /// The three notes of a chord that lie closest to the hand of now.
    private static func near(_ hand: [Int], _ chord: Chord) -> [Int] {
        // A seventh takes the place of the fifth, which nobody misses.
        let classes = chord.classes.count > 3 ? [chord.classes[0], chord.classes[1], chord.classes[3]] : Array(chord.classes.prefix(3))
        var best: [Int] = [], cost = Int.max
        for bottom in 50...62 where classes.contains(PitchClass.of(bottom)) {
            var new = [bottom]
            for c in classes where c != PitchClass.of(bottom) { new.append(bottom + PitchClass.of(c - bottom)) }
            new.sort()
            var sum = 0
            for (a, b) in zip(new, hand) { sum += abs(a - b) }
            if sum < cost { cost = sum; best = new }
        }
        return best.count == 3 ? best : hand
    }
}

/// Everything about a song that instruments have to know.
public struct SongFrame: Equatable, Sendable {
    public var beats: BeatGrid
    public var chords: [ChordSpan]
    /// Seconds that drums and backings fill.
    public var length: Double

    /// Free singing gets even beats, so that a part has something to count on.
    public init(beats: BeatGrid?, chords: [ChordSpan], length: Double) {
        self.beats = beats ?? BeatGrid(beatsPerMinute: 100, beatsPerBar: 4, downbeat: 0, duration: max(1, length))
        self.chords = chords; self.length = length
    }

    /// The beat of the grid that is beat 0 of a part.
    private var first: Int { PitchClass.wrap(beats.firstBar, max(1, beats.beatsPerBar)) }
    public func time(ofBeat beat: Double) -> Double { beats.time(ofBeat: beat + Double(first)) }
    public func beat(at time: Double) -> Double { beats.beat(at: time) - Double(first) }
    /// Bars that begin before the end.
    public var barCount: Int { max(1, Int((beat(at: length) / Double(max(1, beats.beatsPerBar))).rounded(.up))) }
}
