import Foundation

/// The notes that a singer aims at (E11-REQ-05).
public struct PitchGuide: Codable, Hashable, Sendable {
    public struct Note: Codable, Hashable, Sendable {
        public var start: Double
        public var end: Double
        public var midi: Int
        public init(start: Double, end: Double, midi: Int) { self.start = start; self.end = end; self.midi = midi }
    }

    /// One after the other, never two at once.
    public private(set) var notes: [Note]

    public init(_ notes: [Note]) {
        var out: [Note] = []
        // Where two notes sound together, the higher one is the tune.
        for note in notes.sorted(by: { ($0.start, -$0.midi) < ($1.start, -$1.midi) }) where note.end - note.start > 0.02 {
            guard let last = out.last, note.start < last.end - 0.02 else { out.append(note); continue }
            if note.start - last.start < 0.03 { if note.midi > last.midi { out[out.count - 1] = note }; continue }
            if note.midi < last.midi { continue }
            out[out.count - 1].end = note.start
            out.append(note)
        }
        self.notes = out
    }

    /// The notes of a take that was sung before.
    public init(_ sung: [SungNote]) { self.init(sung.map { Note(start: $0.start, end: $0.end, midi: $0.midi) }) }

    /// The tune in a MIDI file: the part with words, or one that is named after a voice, or the one that a voice could sing best.
    public init?(_ file: MIDIFile) {
        let parts = file.parts.filter { !$0.isDrums && !$0.notes.isEmpty }
        let names = ["vocal", "voice", "melod", "lead", "sing", "gesang"]
        func fits(_ part: MIDIFile.Part) -> Double {
            let notes = part.notes.sorted { $0.beat < $1.beat }
            let alone = zip(notes, notes.dropFirst()).filter { $0.beat + $0.length <= $1.beat + 0.05 }.count
            let inRange = notes.filter { (48...84).contains($0.midi) }.count
            let name = part.name.lowercased(), isNamed = names.contains { name.contains($0) }
            // A single remark is no text to sing.
            let isWorded = 4 * part.words.count >= notes.count
            return (isWorded ? 4 : 0) + (isNamed ? 2 : 0) + Double(alone + 1) / Double(notes.count) + Double(inRange) / Double(notes.count)
        }
        guard let best = parts.map({ (part: $0, score: fits($0)) }).max(by: { $0.score < $1.score })?.part else { return nil }
        let tempos = file.tempos
        /// Seconds at a beat, through every change of tempo.
        func time(_ beat: Double) -> Double {
            var seconds = 0.0, at = 0.0, bpm = 120.0
            for tempo in tempos where tempo.beat < beat || tempo.beat == 0 { seconds += (tempo.beat - at) * 60 / bpm; at = tempo.beat; bpm = tempo.bpm }
            return seconds + (beat - at) * 60 / bpm
        }
        self.init(best.notes.map { Note(start: time($0.beat), end: time($0.beat + $0.length), midi: $0.midi) })
        if notes.isEmpty { return nil }
    }

    /// The notes of a take on the timeline of the song that it was sung to. `song` is the clip of that song under the take.
    public init(_ sung: [SungNote], under song: Clip?) { self = PitchGuide(sung).moved(by: song.map { $0.from - $0.start } ?? 0) }

    public func moved(by seconds: Double) -> PitchGuide { PitchGuide(notes.map { Note(start: $0.start + seconds, end: $0.end + seconds, midi: $0.midi) }) }

    public func note(at time: Double) -> Note? { notes.last { $0.start <= time && time < $0.end } }
}

/// A pitch that was heard while the singer sang. `midi` is nil in a rest.
public struct HeardPitch: Hashable, Sendable {
    public var time: Double
    public var midi: Double?
    public init(time: Double, midi: Double?) { self.time = time; self.midi = midi }
}

/// How well a song was hit, note by note (E11-REQ-06). An octave higher or lower counts as right, because voices differ.
public struct KaraokeScore: Hashable, Sendable {
    /// 0 to 1 for each note of the guide that was reached.
    public let notes: [Double]
    /// 0 to 100.
    public let points: Int
    /// True when the singer sang to the end of the guide. Only then the points can be a best.
    public let isWhole: Bool

    /// Semitones from a sung pitch to the nearest octave of a note, −6 to 6.
    public static func distance(_ sung: Double, _ midi: Int) -> Double {
        let d = (sung - Double(midi)).truncatingRemainder(dividingBy: 12)
        return d > 6 ? d - 12 : d < -6 ? d + 12 : d
    }

    /// `until` is where the singer stopped. Notes after it do not count. A guide can be longer than the song, which ends at
    /// `songEnd`. Returns nil when no note was reached.
    public init?(_ guide: PitchGuide, heard: [HeardPitch], until: Double, songEnd: Double = .infinity) {
        let heard = heard.sorted { $0.time < $1.time }
        var hits: [Double] = [], sum = 0.0, weight = 0.0, at = 0
        for note in guide.notes where note.end <= until + 0.05 {
            // A voice glides into a note and lets go of it early.
            let edge = min(0.12, (note.end - note.start) / 4), from = note.start + edge, to = note.end - edge / 2
            while at < heard.count, heard[at].time < from { at += 1 }
            var k = at, count = 0, good = 0.0
            while k < heard.count, heard[k].time <= to {
                count += 1
                if let midi = heard[k].midi {
                    // Right within half a semitone. A whole one beside it gets nothing.
                    good += max(0, min(1, 2 - 2 * abs(Self.distance(midi, note.midi))))
                }
                k += 1
            }
            guard count > 0 else { continue }
            let hit = good / Double(count), length = note.end - note.start
            hits.append(hit); sum += hit * length; weight += length
        }
        guard weight > 0 else { return nil }
        notes = hits
        isWhole = until >= min(songEnd, guide.notes.last?.end ?? 0) - 0.7
        // Four fifths of a note in tune is as good as a singer gets.
        points = Int((100 * min(1, sum / weight / 0.8)).rounded())
    }
}

/// Reads the pitch of a voice while it sings, from a few hundredths of a second. Quick rather than exact: what the app keeps
/// about a take still comes from `PitchTracker`.
public enum LivePitch {
    /// Seconds of sound that it needs.
    public static let window = 0.064

    /// MIDI number with cents, or nil when nobody sings.
    public static func read(_ sound: [Float], sampleRate: Double) -> Double? {
        let step = max(1, Int(sampleRate / 16_000)), rate = sampleRate / Double(step), n = sound.count / step
        guard n > 400 else { return nil }
        var x = [Float](repeating: 0, count: n), sum: Float = 0
        for i in 0..<n {
            var v: Float = 0
            for k in 0..<step { v += sound[i * step + k] }
            x[i] = v / Float(step); sum += x[i]
        }
        let mean = sum / Float(n)
        var power: Float = 0
        for i in 0..<n { x[i] -= mean; power += x[i] * x[i] }
        guard (power / Float(n)).squareRoot() > 0.004 else { return nil }
        // How alike the sound is to itself a moment later. A voice repeats after one period.
        let first = Int(rate / 1_050), last = min(n / 2, Int(rate / 65))
        guard last > first + 2 else { return nil }
        var alike = [Float](repeating: 0, count: last + 2)
        x.withUnsafeBufferPointer { p in
            for lag in max(1, first - 1)...last + 1 {
                var same: Float = 0, size: Float = 0
                for i in 0..<n - lag { let a = p[i], b = p[i + lag]; same += a * b; size += a * a + b * b }
                alike[lag] = size > 0 ? 2 * same / size : 0
            }
        }
        // After the first dip, the first peak that is nearly as good as the best one. A later one would be an octave too low.
        var from = first
        while from < last, alike[from] > 0.3 { from += 1 }
        guard let top = alike[from...last].max(), top > 0.75 else { return nil }
        for lag in max(from, first)...last where alike[lag] >= 0.9 * top && alike[lag] >= alike[lag - 1] && alike[lag] >= alike[lag + 1] {
            let a = alike[lag - 1], b = alike[lag], c = alike[lag + 1], bend = a - 2 * b + c
            let exact = Double(lag) + (bend < 0 ? Double((a - c) / (2 * bend)) : 0)
            return 69 + 12 * log2(rate / exact / 440)
        }
        return nil
    }
}
