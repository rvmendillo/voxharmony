import Foundation

/// A piece of a recording on the timeline. The recording itself never changes (AD-17).
public struct Clip: Codable, Hashable, Identifiable, Sendable {
    public let id: UUID
    /// Name of the recording in the folder of the take.
    public var file: String
    /// Seconds from the start of the song.
    public var start: Double
    /// The part of the recording that is heard, in seconds.
    public var from: Double
    public var length: Double
    public var fadeIn: Double
    public var fadeOut: Double
    /// What was filmed while this was sung.
    public var footage: Footage?
    /// Set for a piece that was cut out of a longer fade: the fades of the clip before, and where in it this piece begins.
    public var whole: Whole?
    public struct Whole: Codable, Hashable, Sendable { var from: Double, length: Double, fadeIn: Double, fadeOut: Double }

    /// Shorter fades would click.
    public static let shortestFade = 0.005
    public static let shortest = 0.05

    public init(id: UUID = UUID(), file: String, start: Double, from: Double = 0, length: Double, fadeIn: Double = shortestFade, fadeOut: Double = shortestFade, footage: Footage? = nil) {
        self.footage = footage; self.id = id; self.file = file; self.start = start; self.from = from; self.length = length; self.fadeIn = fadeIn; self.fadeOut = fadeOut
    }

    public var end: Double { start + length }

    /// How loud the clip is at a time of the song, 0 to 1.
    func gain(at time: Double) -> Double {
        let inside = time - start
        guard inside >= 0, inside < length else { return 0 }
        let own = Clip.shape(inside, length, fadeIn, fadeOut)
        return whole.map { own * Clip.shape(inside + $0.from, $0.length, $0.fadeIn, $0.fadeOut) } ?? own
    }

    /// Drops the fades from before a cut. `ifLeft` does so only when the clip now reaches beyond the clip that it was cut from,
    /// because there they would silence what was pulled out.
    mutating func forgetWhole(ifLeft: Bool = false) {
        guard let whole, !ifLeft || whole.from < -1e-6 || whole.from + length > whole.length + 1e-6 else { return }
        self.whole = nil
        fadeIn = max(Clip.shortestFade, fadeIn); fadeOut = max(Clip.shortestFade, fadeOut)
    }

    private static func shape(_ inside: Double, _ length: Double, _ fadeIn: Double, _ fadeOut: Double) -> Double {
        // Two long fades share a short clip.
        let all = fadeIn + fadeOut, squeeze = all > length ? length / all : 1
        let rise = inside / max(1e-9, fadeIn * squeeze), fall = (length - inside) / max(1e-9, fadeOut * squeeze)
        return max(0, min(1, rise, fall))
    }
}

/// One added track of a song: sounds that the singer recorded or imported.
public struct Track: Codable, Hashable, Identifiable, Sendable {
    public let id: UUID
    public var name: String
    public var clips: [Clip]
    public var strip: Strip
    public var effect: EffectChoice?
    /// What the app plays itself on this track: notes for an instrument, drum patterns, or an accompaniment.
    public var part: InstrumentPart?
    public var drums: DrumPart?
    public var backing: Backing?

    public var isPlayed: Bool { part != nil || drums != nil || backing != nil }

    /// As many as a phone holds together with the harmonies.
    public static let most = 12

    public init(id: UUID = UUID(), name: String, clips: [Clip] = [], strip: Strip = .lead, effect: EffectChoice? = nil,
                part: InstrumentPart? = nil, drums: DrumPart? = nil, backing: Backing? = nil) {
        self.part = part; self.drums = drums; self.backing = backing
        self.id = id; self.name = name; self.clips = clips; self.strip = strip; self.effect = effect
    }

    public var end: Double { clips.map(\.end).max() ?? 0 }
}

/// A part of the song that plays again and again.
public struct LoopRange: Codable, Hashable, Sendable {
    public var start: Double
    public var end: Double
    public var isOn: Bool
    public init(start: Double, end: Double, isOn: Bool = true) { self.start = start; self.end = end; self.isOn = isOn }

    /// Whole bars around a time.
    public init(bars: Int, at time: Double, beats: BeatGrid) {
        let bar = beats.beatsPerBar, beat = Int(beats.beat(at: time + 1e-6).rounded(.down))
        let first = beat - PitchClass.wrap(beat - beats.firstBar, bar)
        self.init(start: max(0, beats.time(ofBeat: Double(first))), end: beats.time(ofBeat: Double(first + bars * bar)))
    }

    /// How many bars it holds, for a singer who wants more or fewer.
    public func barCount(_ beats: BeatGrid) -> Int { max(1, Int(((beats.beat(at: end) - beats.beat(at: start)) / Double(max(1, beats.beatsPerBar))).rounded())) }
}

/// Everything that can be done to the tracks of a song. Each edit is a function from one take to the next (AD-17).
extension Take {
    public var trackList: [Track] { tracks ?? [] }

    /// Seconds of the whole song.
    public func songLength(_ lead: Double) -> Double { max(lead, trackList.map(\.end).max() ?? 0) }

    @discardableResult
    public mutating func addTrack(_ track: Track) -> Bool {
        guard trackList.count < Track.most else { return false }
        tracks = trackList + [track]
        return true
    }

    public mutating func removeTrack(_ id: UUID) {
        if leadTrack == id { leadWithFirst() }
        tracks?.removeAll { $0.id == id }
        if tracks?.isEmpty == true { tracks = nil }
    }

    /// While an added track leads, the first recording stands in the song as a track of its own. Its file begins with this.
    public static let firstCopy = "first."

    private func isFirstCopy(_ track: Track) -> Bool { !track.clips.isEmpty && track.clips.allSatisfy { $0.file.hasPrefix(Take.firstCopy) } }

    /// The harmonies are made from this track.
    public mutating func lead(with id: UUID) {
        if leadTrack == nil { for i in trackList.indices where isFirstCopy(trackList[i]) { tracks![i].strip.isMuted = false } }
        leadTrack = id
    }

    /// The first recording leads again, so its copy must not sound a second time. A copy that the singer has worked on is only
    /// muted, because nothing that was made by hand may get lost.
    public mutating func leadWithFirst() {
        leadTrack = nil
        for i in trackList.indices.reversed() where isFirstCopy(trackList[i]) {
            let track = trackList[i], clip = track.clips[0], isWhole = clip.start == 0 && clip.from == 0 && abs(clip.length - (duration ?? clip.length)) < 0.05
            if track.clips.count == 1, isWhole, clip.fadeIn == Clip.shortestFade, clip.fadeOut == Clip.shortestFade, track.effect == nil {
                tracks!.remove(at: i)
            } else {
                tracks![i].strip.isMuted = true
            }
        }
        if tracks?.isEmpty == true { tracks = nil }
    }

    public mutating func edit(_ id: UUID, _ change: (inout Track) -> Void) {
        guard let i = trackList.firstIndex(where: { $0.id == id }) else { return }
        change(&tracks![i])
    }

    public func clip(_ id: UUID) -> Clip? { trackList.lazy.flatMap(\.clips).first { $0.id == id } }

    private mutating func editClip(_ id: UUID, _ change: (inout Clip) -> Void) {
        guard let t = trackList.firstIndex(where: { $0.clips.contains { $0.id == id } }), let c = tracks![t].clips.firstIndex(where: { $0.id == id }) else { return }
        change(&tracks![t].clips[c])
    }

    /// `beats` is given while Snap is on. Then the clip goes to the nearest beat.
    public mutating func moveClip(_ id: UUID, to start: Double, beats: BeatGrid? = nil) {
        editClip(id) { $0.start = max(0, beats.map { $0.time(ofBeat: $0.beat(at: start).rounded()) } ?? start) }
    }

    /// Moves the first edge. The sound stays where it is on the timeline.
    public mutating func trimStart(_ id: UUID, to time: Double) {
        editClip(id) { clip in
            // Not before the recording begins, not before the song begins, and never down to nothing.
            let start = min(clip.end - Clip.shortest, max(0, clip.start - clip.from, time)), step = start - clip.start
            clip.start = start; clip.from += step; clip.length -= step
            clip.whole?.from += step
            clip.forgetWhole(ifLeft: true)
        }
    }

    /// `recording` is the length of the whole recording in seconds.
    public mutating func trimEnd(_ id: UUID, to time: Double, recording: Double) {
        editClip(id) { clip in
            // A recording that is missing or not read yet says nothing about its length.
            guard recording - clip.from >= Clip.shortest else { return }
            clip.length = min(recording - clip.from, max(Clip.shortest, time - clip.start))
            clip.forgetWhole(ifLeft: true)
        }
    }

    /// Two clips that together sound as the one before. Returns the second one.
    @discardableResult
    public mutating func splitClip(_ id: UUID, at time: Double) -> UUID? {
        guard let old = clip(id), time > old.start + Clip.shortest, time < old.end - Clip.shortest,
              let t = trackList.firstIndex(where: { $0.clips.contains { $0.id == id } }) else { return nil }
        // The two overlap for the time of a fade and cross over there, which adds up to one.
        let half = Clip.shortestFade / 2
        var first = old, second = Clip(file: old.file, start: time - half, from: old.from + time - half - old.start, length: old.end - time + half, fadeIn: 2 * half, fadeOut: old.fadeOut, footage: old.footage)
        first.length = time + half - old.start; first.fadeOut = 2 * half
        // A cut through a long fade must not change it. Both pieces remember the fades of the clip that they were.
        if old.whole != nil || time - half < old.start + old.fadeIn || time + half > old.end - old.fadeOut {
            let whole = old.whole ?? Clip.Whole(from: 0, length: old.length, fadeIn: old.fadeIn, fadeOut: old.fadeOut)
            first.whole = whole
            second.whole = Clip.Whole(from: whole.from + time - half - old.start, length: whole.length, fadeIn: whole.fadeIn, fadeOut: whole.fadeOut)
            // What the clip before had at its own edges counts once.
            first.fadeIn = old.whole == nil ? 0 : old.fadeIn; second.fadeOut = old.whole == nil ? 0 : old.fadeOut
        }
        tracks![t].clips.removeAll { $0.id == id }
        tracks![t].clips += [first, second]
        return second.id
    }

    /// A copy right after the clip.
    @discardableResult
    public mutating func duplicateClip(_ id: UUID, beats: BeatGrid? = nil) -> UUID? {
        guard let old = clip(id), let t = trackList.firstIndex(where: { $0.clips.contains { $0.id == id } }) else { return nil }
        var copy = Clip(file: old.file, start: old.end, from: old.from, length: old.length, fadeIn: old.fadeIn, fadeOut: old.fadeOut, footage: old.footage)
        copy.whole = old.whole
        tracks![t].clips.append(copy)
        // The next beat that starts after the end.
        if let beats { moveClip(copy.id, to: beats.time(ofBeat: beats.beat(at: old.end - 1e-3).rounded(.up))) }
        return copy.id
    }

    /// The recording stays in the folder of the take, so that Undo can bring the clip back.
    public mutating func removeClip(_ id: UUID) {
        guard let t = trackList.firstIndex(where: { $0.clips.contains { $0.id == id } }) else { return }
        tracks![t].clips.removeAll { $0.id == id }
    }

    public mutating func fadeClip(_ id: UUID, in rise: Double? = nil, out fall: Double? = nil) {
        editClip(id) { clip in
            // Fades set by hand take the place of those from before a cut.
            clip.forgetWhole()
            if let rise { clip.fadeIn = min(clip.length, max(Clip.shortestFade, rise)) }
            if let fall { clip.fadeOut = min(clip.length, max(Clip.shortestFade, fall)) }
        }
    }
}

/// The takes before and after, for Undo and Redo.
public struct History: Sendable {
    public private(set) var past: [Take] = []
    public private(set) var future: [Take] = []
    /// True while a slider moves.
    public private(set) var isMoving = false
    static let most = 100

    public init() {}

    /// Call before a change. While a finger moves a slider, only the first call counts.
    public mutating func willChange(_ take: Take, isDone: Bool) {
        if !isMoving {
            past.append(take)
            if past.count > History.most { past.removeFirst() }
            future = []
        }
        isMoving = !isDone
    }

    /// A slider that rests has ended its change, also when nobody says that it was let go.
    public mutating func rest() { isMoving = false }

    /// Changes every state that Undo and Redo know, for something that they cannot bring back. `now` is the take after that change.
    public mutating func rewrite(_ now: Take, _ change: (inout Take) -> Void) {
        for i in past.indices { change(&past[i]) }
        for i in future.indices { change(&future[i]) }
        // Two states can be the same now, and a step between them would seem to do nothing.
        let (before, after) = (past, future)
        past = before.indices.filter { $0 == 0 || before[$0] != before[$0 - 1] }.map { before[$0] }
        future = after.indices.filter { $0 == 0 || after[$0] != after[$0 - 1] }.map { after[$0] }
        if past.last == now { past.removeLast() }
        if future.last == now { future.removeLast() }
    }

    /// Call after a change that turned out to change nothing.
    public mutating func didNothing(_ take: Take) { if !isMoving, past.last == take { past.removeLast() } }

    public mutating func undo(_ now: Take) -> Take? {
        isMoving = false
        guard let last = past.popLast() else { return nil }
        future.append(now)
        return last
    }

    public mutating func redo(_ now: Take) -> Take? {
        isMoving = false
        guard let next = future.popLast() else { return nil }
        past.append(now)
        return next
    }
}
