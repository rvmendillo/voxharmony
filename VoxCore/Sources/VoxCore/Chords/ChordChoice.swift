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
    /// Single chords that the singer replaced, by source.
    private var edits: [String: [ChordSpan]] = [:]

    public init() {}

    public func edits(_ source: ChordSource) -> [ChordSpan] { edits[source.rawValue] ?? [] }

    /// Puts another chord into a stretch of time. Nil means that nothing is played there.
    public mutating func put(_ chord: Chord?, from start: Double, to end: Double, in source: ChordSource) {
        edits[source.rawValue] = edits(source).covered(by: [ChordSpan(start: start, end: end, chord: chord)])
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

    public init(melody: ChordReading = .none, recording: [ChordSpan]? = nil, song: [ChordSpan]? = nil) {
        self.melody = melody; self.recording = recording; self.song = song
    }

    /// Reads the melody with the key and the beats in use.
    public init(_ take: Take, _ analysis: Analysis, song: [ChordSpan]? = nil) {
        let notes = analysis.notes, key = take.key(analysis)
        self.init(melody: key.map { MelodyChords.read(notes, key: $0, beats: take.beats(analysis)) } ?? .none,
                  recording: analysis.chords, song: song)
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
