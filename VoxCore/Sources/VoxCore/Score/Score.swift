import Foundation

/// One song as notes on paper. The screen, the PDF and every file for other programs come from it (AD-14).
public struct Score: Equatable, Sendable {
    /// Times in sixteenths from the start of bar one. A pickup counts below zero.
    public struct Note: Equatable, Sendable {
        public var start: Int
        public var length: Int
        public var midi: Int
        public var syllable: String?
        public var end: Int { start + length }
    }

    public struct Part: Equatable, Sendable {
        public var name: String
        public var notes: [Note]
        /// The same notes at the times at which they were sung, in beats.
        public var sung: [PartNote]
        public var program: Int
        public var isDrums: Bool
        /// Low voices are written in the bass clef.
        public var isBass: Bool { notes.isEmpty ? false : notes.map(\.midi).reduce(0, +) / notes.count < 57 }
    }

    public struct Sign: Equatable, Sendable { public var start: Int; public var chord: Chord }

    public var title: String
    public var key: Key?
    public var beatsPerBar: Int
    /// Tempo changes in beats from bar one.
    public var tempos: [(beat: Double, bpm: Double)]
    public var parts: [Part]
    public var chords: [Sign]
    /// False when the singing is free. The notes on paper are then a rough picture.
    public var hasBeat: Bool
    /// The tempo that is printed.
    public var tempo: Double
    /// Seconds from the start of the song to bar one.
    public var firstBar: Double
    /// Times in seconds of the whole beats just before bar one, from the first one with a note. Empty without a pickup.
    public var pickup: [Double] = []

    public static func == (a: Score, b: Score) -> Bool {
        a.title == b.title && a.key == b.key && a.beatsPerBar == b.beatsPerBar && a.parts == b.parts && a.chords == b.chords && a.hasBeat == b.hasBeat && a.firstBar == b.firstBar
            && a.tempos.map(\.bpm) == b.tempos.map(\.bpm) && a.tempos.map(\.beat) == b.tempos.map(\.beat)
    }

    public var barLength: Int { 4 * beatsPerBar }
    /// Bars on paper before bar one: a pickup, or the intro of an instrument.
    public var barsBefore: Int {
        let first = parts.flatMap(\.notes).map(\.start).min() ?? 0
        return first < 0 ? (barLength - 1 - first) / barLength : 0
    }
    /// The number of the first bar: 0 when there is a pickup, otherwise 1. A longer intro is counted from 1 too.
    public var firstNumber: Int { barsBefore == 1 ? 0 : 1 }
    public var barCount: Int {
        let end = max(1, parts.flatMap(\.notes).map(\.end).max() ?? 1)
        return (end + barLength - 1) / barLength + barsBefore
    }
    /// Start of a bar in sixteenths, counted from 0 for the first bar on paper.
    public func start(ofBar bar: Int) -> Int { (bar - barsBefore) * barLength }

    /// The bar on paper at a time of the song, and the time at which a bar begins.
    public func bar(at time: Double, in song: SongFrame) -> Int {
        let beat = song.beat(at: time) - song.beat(at: firstBar)
        return Int((beat * 4 / Double(barLength) + 1e-6).rounded(.down)) + barsBefore
    }
    public func time(ofBar bar: Int, in song: SongFrame) -> Double { max(0, song.time(ofBeat: song.beat(at: firstBar) + Double(start(ofBar: bar)) / 4)) }

    /// The chords that are written over a bar. Of those that sound before the first bar on paper, only the last one still counts there.
    public func signs(inBar bar: Int) -> [Sign] {
        let from = start(ofBar: bar), inside = chords.filter { $0.start >= from && $0.start < from + barLength }
        guard bar == 0, inside.first?.start != from, let early = chords.last(where: { $0.start < from }) else { return inside }
        return [early] + inside
    }

    /// `voices` are the harmonies with their names. `song` gives beats and chords.
    public init(title: String, lead: [SungNote], voices: [(name: String, notes: [PlannedNote])], key: Key?, song: SongFrame, hasBeat: Bool, tracks: [Track] = []) {
        self.title = title; self.key = key; self.hasBeat = hasBeat; tempo = song.beats.beatsPerMinute
        beatsPerBar = max(1, song.beats.beatsPerBar)
        // Bar one is the first whole bar with a note in it.
        let first = lead.first.map { song.beat(at: $0.start) } ?? 0, bar = Double(beatsPerBar)
        var shift = (first / bar).rounded(.down) * bar
        // A pickup of up to half a bar belongs before bar one.
        if first - shift >= bar / 2, first - shift > 0.25 { shift += bar }
        func beat(_ time: Double) -> Double { song.beat(at: time) - shift }
        firstBar = song.time(ofBeat: shift)
        func part(_ name: String, _ notes: [(start: Double, end: Double, midi: Int)], syllables: [String]) -> Part {
            let raw = notes.map { (beat($0.start), beat($0.end), $0.midi) }
            return Part(name: name, notes: Score.rounded(raw, syllables), sung: raw.map { PartNote(beat: $0.0, length: max(PartNote.shortest, $0.1 - $0.0), midi: $0.2) }, program: 53, isDrums: false)
        }
        parts = lead.isEmpty ? [] : [part("You", lead.map { ($0.start, $0.end, $0.midi) }, syllables: key.map { Solfege.syllables(lead, in: $0) } ?? [])]
        for voice in voices where !voice.notes.isEmpty {
            parts.append(part(voice.name, voice.notes.map { ($0.start, $0.end, $0.target) }, syllables: key.map { Solfege.syllables(voice.notes.map(\.asSung), in: $0) } ?? []))
        }
        for track in tracks {
            guard let own = track.part, !own.isDrums, !own.notes.isEmpty else { continue }
            let sorted = own.notes.sorted { ($0.beat, $0.midi) < ($1.beat, $1.midi) }.map { note in var n = note; n.beat -= shift; return n }
            // Paper shows one line for each part. The files hold every note.
            var line: [PartNote] = []
            for note in sorted { if let last = line.last, abs(last.beat - note.beat) < 0.1 { line[line.count - 1] = note } else { line.append(note) } }
            parts.append(Part(name: track.name, notes: Score.rounded(line.map { ($0.beat, $0.beat + $0.length, $0.midi) }, []), sung: sorted, program: own.program, isDrums: false))
        }
        var signs: [Sign] = []
        for span in song.chords {
            guard let chord = span.chord else { continue }
            let at = Int((beat(span.start) * 4).rounded())
            if signs.last?.chord != chord { signs.append(Sign(start: at, chord: chord)) }
        }
        chords = signs
        // A note that is only a little early belongs to bar one.
        let earliest = parts.flatMap(\.sung).map(\.beat).min() ?? 0, early = Int((-earliest - 0.03).rounded(.up))
        if early > 0 { pickup = (0..<early).map { song.time(ofBeat: shift - Double(early - $0)) } }
        tempos = Score.tempos(song, shift: shift, until: max(song.length, lead.last?.end ?? 0))
    }

    /// One tempo for each beat, because singers breathe, and the notes have to stay with the stems.
    private static func tempos(_ song: SongFrame, shift: Double, until end: Double) -> [(beat: Double, bpm: Double)] {
        func tempo(_ beat: Double) -> Double { 60 / max(0.05, song.time(ofBeat: beat + 1) - song.time(ofBeat: beat)) }
        var out: [(beat: Double, bpm: Double)] = [], beat = shift
        while song.time(ofBeat: beat) < end, out.count < 5_000 {
            let bpm = min(400, max(20, tempo(beat)))
            if out.isEmpty || abs(out[out.count - 1].bpm - bpm) > 0.01 { out.append((beat - shift, bpm)) }
            beat += 1
        }
        return out.isEmpty ? [(0, song.beats.beatsPerMinute)] : out
    }

    /// Sung notes on a grid of sixteenths (E08-REQ-02). No two overlap, none gets lost, and a breath shorter than an eighth
    /// is no rest.
    static func rounded(_ notes: [(Double, Double, Int)], _ syllables: [String]) -> [Note] {
        var out: [Note] = []
        for (i, note) in notes.enumerated() {
            var start = Int((note.0 * 4).rounded())
            if let last = out.last, start <= last.start { start = last.start + 1 }
            if !out.isEmpty, out[out.count - 1].end > start || start - out[out.count - 1].end < 2 { out[out.count - 1].length = start - out[out.count - 1].start }
            let end = max(start + 1, Int((note.1 * 4).rounded()))
            out.append(Note(start: start, length: end - start, midi: note.2, syllable: i < syllables.count ? syllables[i] : nil))
        }
        // The last note of a phrase grows to a full eighth, because nobody writes a sixteenth and a rest for it.
        for i in out.indices where out[i].length == 1 && (i + 1 == out.count || out[i + 1].start > out[i].end) { out[i].length = 2 }
        return out
    }

    // MARK: Bars

    /// A note, a piece of a note, or a rest, as it is written.
    public struct Symbol: Equatable, Sendable {
        /// Sixteenths from the start of the bar.
        public var at: Int
        public var length: Int
        /// Nil for a rest.
        public var midi: Int?
        public var syllable: String?
        /// Tied to the next symbol, or to the one before.
        public var isTied = false, isContinued = false
        /// 16 for a sixteenth, 8, 4, 2, 1 for a whole note.
        public var value: Int { switch length { case 1: 16; case 2, 3: 8; case 4, 6: 4; case 8, 12: 2; default: 1 } }
        public var isDotted: Bool { [3, 6, 12, 24].contains(length) }
    }

    /// What is written in one bar of a part. The lengths always fill the bar.
    public func symbols(_ part: Part, bar: Int) -> [Symbol] {
        let from = start(ofBar: bar), to = from + barLength
        var out: [Symbol] = [], at = from
        func write(_ until: Int, _ note: Note?) {
            var isFirst = true
            while at < until {
                let length = Score.piece(at - from, until - at, bar: barLength)
                let isEnd = note.map { at + length >= $0.end } ?? true, isStart = note.map { at == $0.start } ?? true
                out.append(Symbol(at: at - from, length: length, midi: note?.midi, syllable: isFirst && isStart ? note?.syllable : nil, isTied: !isEnd, isContinued: !isStart))
                at += length
                isFirst = false
            }
        }
        for note in part.notes where note.end > from && note.start < to {
            write(max(from, note.start), nil)
            write(min(to, note.end), note)
        }
        write(to, nil)
        return out
    }

    /// The longest written length that fits and still shows where the beats are.
    private static func piece(_ at: Int, _ left: Int, bar: Int) -> Int {
        if at == 0, left >= bar, [16, 12, 8, 4].contains(bar) { return bar }
        let inBeat = at % 4
        if inBeat != 0 {
            let rest = min(left, 4 - inBeat)
            // An eighth may cross from the middle of one beat to the middle of the next: the usual way to write a syncopation.
            if inBeat == 2, left >= 4, (at / 4) % 2 == 0 { return 4 }
            return rest
        }
        for length in [12, 8, 6, 4, 3, 2, 1] where length <= left {
            if length == 8, at % 8 != 0, bar == 16 { continue }
            return length
        }
        return 1
    }
}

/// The written name of a note.
public struct Spelling: Equatable, Sendable {
    /// 0 is C, 6 is B.
    public var letter: Int
    /// 1 is sharp, -1 flat.
    public var alter: Int
    public var octave: Int

    public init(_ midi: Int, in key: Key?) {
        let fifths = key?.fifths ?? 0
        // Twelve neighbours on the circle of fifths around the notes of the key.
        // A minor key leans to the sharp side, because its seventh is raised.
        let low = key?.mode == .minor ? fifths - 3 : fifths - 4
        let place = (low...low + 11).first { PitchClass.of(7 * $0) == PitchClass.of(midi) }!
        letter = [3, 0, 4, 1, 5, 2, 6][PitchClass.wrap(place + 1, 7)]
        alter = Int((Double(place + 1) / 7).rounded(.down))
        octave = (midi - alter - [0, 2, 4, 5, 7, 9, 11][letter]) / 12 - 1
    }

    public var name: String { ["C", "D", "E", "F", "G", "A", "B"][letter] }
    /// Steps of a staff above C0.
    public var step: Int { 7 * octave + letter }

    /// What the key signature does to this letter.
    public static func signature(_ letter: Int, _ key: Key?) -> Int {
        let fifths = key?.fifths ?? 0, sharps = [3, 0, 4, 1, 5, 2, 6]
        if fifths > 0 { return sharps.prefix(fifths).contains(letter) ? 1 : 0 }
        return sharps.reversed().prefix(-fifths).contains(letter) ? -1 : 0
    }
}
