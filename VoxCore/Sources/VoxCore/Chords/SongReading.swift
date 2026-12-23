import Foundation

/// What the app read in a song that the singer picked for its chords. All times are those of the song.
public struct SongReading: Codable, Equatable, Sendable {
    public static let currentVersion = 1

    public var version = SongReading.currentVersion
    /// As the file was called.
    public var name: String
    public var chords: [ChordSpan]
    public var beats: BeatGrid?
    /// Where the take lies in the song.
    public var place: SongAligner.Place

    public init(name: String, chords: [ChordSpan], beats: BeatGrid?, place: SongAligner.Place) {
        self.name = name; self.chords = chords; self.beats = beats; self.place = place
    }

    /// Reads a song for a take. Both sounds are what `Listener.analysisSound` returns. `strengths` are the note strengths of
    /// the Basic Pitch model for the song.
    public init(name: String, song: [Float], strengths: [Float]?, take: [Float], notes: [SungNote]) {
        let beats = SoundBeats.grid(song)
        self.init(name: name, chords: SoundChords.read(song, notes: strengths, beats: beats?.beats), beats: beats, place: SongAligner.place(of: take, in: song, notes: notes))
    }

    /// The chords in the time of the take. `nudge` is what the singer added to the place, in seconds.
    public func chords(nudge: Double = 0, duration: Double) -> [ChordSpan] {
        let offset = place.offset + nudge
        return chords.compactMap { span in
            let start = max(0, span.start - offset), end = min(duration, span.end - offset)
            return end - start > 0.02 ? ChordSpan(start: start, end: end, chord: span.chord, confidence: span.confidence) : nil
        }
    }

    /// The beats in the time of the take, when the song has a steady beat.
    public func beats(nudge: Double = 0, duration: Double) -> BeatGrid? {
        guard var grid = beats, grid.confidence >= BeatGrid.sure else { return nil }
        let offset = place.offset + nudge, all = grid.beats.map { $0 - offset }
        let gap = 60 / max(1, grid.beatsPerMinute), first = all.firstIndex { $0 > -gap } ?? all.count, last = all.lastIndex { $0 < duration + gap } ?? -1
        guard last - first >= 3 else { return nil }
        grid.beats = Array(all[first...last])
        grid.firstBar = PitchClass.wrap(grid.firstBar - first, grid.beatsPerBar)
        return grid
    }
}

extension Analysis {
    /// Adds what only a take with several voices or instruments has: its own chords, and a beat that players keep better than
    /// a singer (E04-REQ-12).
    public mutating func readChords(in x: [Float], strengths: [Float]?) {
        guard hasSeveralVoices else { return }
        if let strokes = SoundBeats.grid(x), strokes.confidence >= BeatGrid.sure { beats = strokes }
        let read = SoundChords.read(x, notes: strengths, beats: beats?.beats)
        chords = read.contains { $0.chord != nil } ? read : nil
    }
}

/// Neighbours with the same chord, which the screen shows as one.
public struct ChordRun: Equatable, Identifiable, Sendable {
    /// Places in the row of chords.
    public var spans: Range<Int>
    public var start: Double
    public var end: Double
    public var chord: Chord?
    public var isSure: Bool
    public var isChosen: Bool
    public var id: Int { spans.lowerBound }
}

extension [ChordSpan] {
    /// `chosen` are the chords that the singer put in. A chosen chord never joins one that the app read.
    public func runs(chosen: [ChordSpan]) -> [ChordRun] {
        var out: [ChordRun] = []
        for (i, span) in enumerated() {
            let isChosen = chosen.contains { $0.start < span.end - 0.01 && $0.end > span.start + 0.01 && $0.chord == span.chord }
            let isSure = span.confidence >= ChordSpan.sure
            if let last = out.last, last.chord == span.chord, last.isChosen == isChosen, last.isSure == isSure, span.start - last.end < 0.05 {
                out[out.count - 1].spans = last.spans.lowerBound..<(i + 1)
                out[out.count - 1].end = span.end
            } else {
                out.append(ChordRun(spans: i..<(i + 1), start: span.start, end: span.end, chord: span.chord, isSure: isSure, isChosen: isChosen))
            }
        }
        return out
    }
}
