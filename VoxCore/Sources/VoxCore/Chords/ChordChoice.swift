import Foundation

/// Where the chords of a take come from.
public enum ChordSource: String, Codable, CaseIterable, Sendable {
    /// Proposed for the melody alone.
    case melody
    /// Heard in the take itself, for example a guitar or other voices.
    case recording
    /// Heard in a song that the singer picked.
    case song
}

/// What the singer said about the chords. It counts until the singer changes it (AD-7), and every source keeps its own
/// changes (E04-REQ-10).
public struct ChordChoice: Codable, Equatable, Sendable {
    /// Nil until the singer chooses.
    public var source: ChordSource?
    /// Which of the proposals for the melody.
    public var progression = 0
    /// Seconds that the singer added to the place of the take in the song.
    public var nudge = 0.0
    /// False when the harmonies shall sing the scale whatever the chords are.
    public var isFollowed = true
    /// Single chords that the singer replaced, by source.
    private var edits: [String: [ChordSpan]] = [:]

    public init() {}

    private enum Key: String, CodingKey { case source, progression, nudge, isFollowed, edits }

    /// Fields may be missing in a document from an older build.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: Key.self)
        source = try c.decodeIfPresent(ChordSource.self, forKey: .source)
        progression = try c.decodeIfPresent(Int.self, forKey: .progression) ?? 0
        nudge = try c.decodeIfPresent(Double.self, forKey: .nudge) ?? 0
        isFollowed = try c.decodeIfPresent(Bool.self, forKey: .isFollowed) ?? true
        edits = try c.decodeIfPresent([String: [ChordSpan]].self, forKey: .edits) ?? [:]
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: Key.self)
        try c.encodeIfPresent(source, forKey: .source)
        try c.encode(progression, forKey: .progression)
        try c.encode(nudge, forKey: .nudge)
        try c.encode(isFollowed, forKey: .isFollowed)
        try c.encode(edits, forKey: .edits)
    }

    public func edits(_ source: ChordSource) -> [ChordSpan] { edits[source.rawValue] ?? [] }

    /// Puts another chord into a stretch of time. Nil means that nothing is played there.
    public mutating func put(_ chord: Chord?, from start: Double, to end: Double, in source: ChordSource) {
        edits[source.rawValue] = edits(source).covered(by: [ChordSpan(start: start, end: end, chord: chord)])
    }

    /// The song was exchanged or removed. What the singer set for it means nothing for another one.
    public mutating func forgetSong(isRemoved: Bool) {
        nudge = 0
        removeEdits(in: .song)
        if isRemoved, source == .song { source = nil }
    }

    /// Goes back to what the app read.
    public mutating func removeEdits(in source: ChordSource) { edits[source.rawValue] = nil }
}

/// Everything the app read about the chords of a take.
public struct ChordSheet: Equatable, Sendable {
    public var melody: ChordReading
    public var recording: [ChordSpan]?
    /// In the time of the take.
    public var song: [ChordSpan]?
    /// The beats that recording and song were read on. While they stay, nothing has to be read again.
    private var basis: Basis?
    private struct Basis: Equatable, Sendable { var recording: ChordEvidence?, song: ChordEvidence?, beats: BeatGrid?, place: Double; var songChords: [ChordSpan]? }

    public init(melody: ChordReading = .none, recording: [ChordSpan]? = nil, song: [ChordSpan]? = nil) {
        self.melody = melody; self.recording = recording; self.song = song
    }

    /// Reads the melody with the key and the beats in use, and puts the song in its place. When the singer has set the tempo or
    /// the bars, the chords of the recording and of the song are read again on them. `before` is the sheet until now.
    public init(_ take: Take, _ analysis: Analysis, song: SongReading? = nil, before: ChordSheet? = nil) {
        let notes = analysis.notes, beats = take.beats(analysis, song: song), nudge = take.chordChoice?.nudge ?? 0, length = take.leadLength(analysis)
        self.init(melody: take.key(analysis).map { MelodyChords.read(notes, key: $0, beats: beats) } ?? .none, recording: analysis.chords,
                  song: song?.chords(nudge: nudge, duration: length))
        guard take.chosenBeat != nil, let beats, analysis.chordEvidence != nil && analysis.chords != nil || song?.evidence != nil else { return }
        let new = Basis(recording: analysis.chordEvidence, song: song?.evidence, beats: beats, place: (song?.place.offset ?? 0) + nudge)
        if let before, let old = before.basis, old.recording == new.recording, old.song == new.song, old.beats == new.beats, old.place == new.place {
            basis = old
            if analysis.chords != nil { recording = before.recording }
        } else {
            basis = new
            if recording != nil, let evidence = analysis.chordEvidence { recording = SoundChords.read(evidence, beats: beats) }
            basis?.songChords = song?.chords(on: beats, nudge: nudge)
        }
        if var again = song, let chords = basis?.songChords { again.chords = chords; self.song = again.chords(nudge: nudge, duration: length) }
    }

    /// The source in use: the singer's choice where it still exists, or else the take itself when it holds chords.
    public func source(_ choice: ChordChoice?) -> ChordSource {
        if let chosen = choice?.source, has(chosen) { return chosen }
        return recording != nil ? .recording : .melody
    }

    public func has(_ source: ChordSource) -> Bool {
        switch source {
        case .melody: true
        case .recording: recording != nil
        case .song: song != nil
        }
    }

    /// The likeliest chords for a moment: what else the melody allows, or the chords of the key.
    public func options(at time: Double, _ choice: ChordChoice?, key: Key?) -> [Chord] {
        if source(choice) == .melody, let i = melody.progressions.first?.chords.index(at: time) { return melody.options[i] }
        return key.map { Array(Chord.family(of: $0).prefix(6)) } ?? []
    }

    /// The chords in use, with the singer's own laid over them.
    public func chords(_ choice: ChordChoice?) -> [ChordSpan] {
        let source = source(choice), read: [ChordSpan]
        switch source {
        case .melody: read = melody.progressions.isEmpty ? [] : melody.progressions[min(choice?.progression ?? 0, melody.progressions.count - 1)].chords
        case .recording: read = recording ?? []
        case .song: read = song ?? []
        }
        return read.covered(by: choice?.edits(source) ?? [])
    }
}
