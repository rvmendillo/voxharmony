import Foundation

/// Where the beats are. They need not be even: singers breathe.
public struct BeatGrid: Codable, Equatable, Sendable {
    /// Times of the beats in seconds, rising. At least two.
    public var beats: [Double]
    public var beatsPerBar: Int
    /// Index of a beat that starts a bar.
    public var firstBar: Int
    /// How well the notes agree with the beats, 0 to 1.
    public var confidence: Double

    /// Below this confidence the singing counts as free.
    public static let sure = 0.5

    public init(beats: [Double], beatsPerBar: Int, firstBar: Int, confidence: Double) {
        self.beats = beats; self.beatsPerBar = beatsPerBar; self.firstBar = firstBar; self.confidence = confidence
    }

    /// Even beats, as the singer sets them. `downbeat` is the time of any first beat of a bar.
    public init(beatsPerMinute: Double, beatsPerBar: Int, downbeat: Double, duration: Double) {
        let beat = 60 / beatsPerMinute
        // The grid starts with the last beat at or before zero.
        let before = Int((downbeat / beat - 1e-6).rounded(.up))
        let first = downbeat - Double(before) * beat
        let count = max(2, Int(((duration - first) / beat).rounded(.up)) + 1)
        self.init(beats: (0..<count).map { first + Double($0) * beat }, beatsPerBar: beatsPerBar, firstBar: PitchClass.wrap(before, beatsPerBar), confidence: 1)
    }

    /// Nil when the music may as well be free.
    public var ifSure: BeatGrid? { confidence >= BeatGrid.sure ? self : nil }

    public var beatsPerMinute: Double {
        let gaps = zip(beats.dropFirst(), beats).map { $0 - $1 }.sorted()
        return gaps.isEmpty ? 0 : 60 / gaps[gaps.count / 2]
    }

    /// Time as beats, with fractions. 0 is the first beat of the grid. Goes on evenly before and after it.
    public func beat(at time: Double) -> Double {
        let k = segment { beats[$0] <= time }
        return Double(k) + (time - beats[k]) / (beats[k + 1] - beats[k])
    }

    public func time(ofBeat beat: Double) -> Double {
        let k = segment { Double($0) <= beat }
        return beats[k] + (beat - Double(k)) * (beats[k + 1] - beats[k])
    }

    private func segment(_ isBefore: (Int) -> Bool) -> Int {
        var low = 0, high = beats.count - 2
        while low < high {
            let middle = (low + high + 1) / 2
            if isBefore(middle) { low = middle } else { high = middle - 1 }
        }
        return low
    }

    public func startsBar(_ beat: Int) -> Bool { PitchClass.wrap(beat - firstBar, beatsPerBar) == 0 }
}

extension BeatGrid {
    /// The same music counted at half or double the pace. People often feel a tune at one and the app hears the other.
    ///
    /// At half the pace, the beat nearest to `time` is one of those that stay.
    public func counted(at pace: Pace, keeping time: Double? = nil) -> BeatGrid {
        var out = self
        switch pace {
        case .heard: break
        case .double:
            out.beats = beats.indices.dropLast().flatMap { i -> [Double] in [beats[i], (beats[i] + beats[i + 1]) / 2] }
            out.beats.append(beats[beats.count - 1])
            out.firstBar = 2 * firstBar
        case .half:
            guard beats.count >= 4 else { return self }
            let first = PitchClass.wrap(time.map { Int(beat(at: $0).rounded()) } ?? firstBar, 2)
            out.beats = stride(from: first, to: beats.count, by: 2).map { beats[$0] }
            out.firstBar = firstBar / 2
        }
        return out
    }

    /// The same beats with bars of another length. The beat nearest to `time` starts a bar.
    public func counted(inBarsOf beatsPerBar: Int, from time: Double) -> BeatGrid {
        var out = self
        out.beatsPerBar = beatsPerBar
        out.firstBar = PitchClass.wrap(Int(beat(at: time).rounded()), beatsPerBar)
        return out
    }

    public enum Pace: String, Codable, Sendable { case half, heard, double }
}

/// What the singer said about the beat. It replaces the estimate until the singer changes it (AD-7).
public struct BeatChoice: Codable, Equatable, Sendable {
    /// Even beats at this tempo. Nil follows the singing, which breathes.
    public private(set) var beatsPerMinute: Double?
    public private(set) var pace: BeatGrid.Pace
    /// The tempo that was heard when the singer chose. A later listening may hear half or double of it, and the choice still
    /// means the same beats.
    private var heardTempo: Double?
    public var beatsPerBar: Int
    /// Time of a first beat of a bar, in seconds.
    public var downbeat: Double

    public static let tempos = 30.0...300.0

    public init(beatsPerMinute: Double? = nil, pace: BeatGrid.Pace = .heard, beatsPerBar: Int = 4, downbeat: Double = 0) {
        self.beatsPerMinute = beatsPerMinute.map(BeatChoice.limit)
        self.pace = pace; self.beatsPerBar = beatsPerBar; self.downbeat = downbeat
    }

    /// The choice that changes nothing yet.
    public init(from grid: BeatGrid?) {
        guard let grid, grid.confidence >= BeatGrid.sure else { self.init(beatsPerMinute: grid?.beatsPerMinute.rounded() ?? 100); return }
        self.init(beatsPerBar: grid.beatsPerBar, downbeat: grid.beats[min(grid.firstBar, grid.beats.count - 1)])
        heardTempo = grid.beatsPerMinute
    }

    private static func limit(_ bpm: Double) -> Double { min(tempos.upperBound, max(tempos.lowerBound, bpm)) }

    /// Fewer say nothing about how somebody plays.
    static let fewestStrokes = 8

    /// `strokes` are those of a recording with players in it, or of the song that is sung to. Without them, a tempo that was set
    /// gives even beats.
    func grid(heard: BeatGrid?, duration: Double, strokes: [(time: Double, weight: Double)] = []) -> BeatGrid? {
        if let beatsPerMinute, strokes.count >= BeatChoice.fewestStrokes {
            return SoundBeats.follow(strokes, beatsPerMinute: beatsPerMinute, beatsPerBar: beatsPerBar, downbeat: downbeat, duration: duration)
        }
        if let beatsPerMinute { return BeatGrid(beatsPerMinute: beatsPerMinute, beatsPerBar: beatsPerBar, downbeat: downbeat, duration: duration) }
        guard let heard else { return nil }
        var grid = heard.counted(at: pace(for: heard), keeping: downbeat).counted(inBarsOf: beatsPerBar, from: downbeat)
        grid.confidence = 1
        return grid
    }

    /// The pace that brings `heard` closest to the tempo the singer agreed to.
    private func pace(for heard: BeatGrid) -> BeatGrid.Pace {
        guard let heardTempo, heard.beatsPerMinute > 0 else { return pace }
        func times(_ pace: BeatGrid.Pace) -> Double { pace == .half ? 0.5 : pace == .double ? 2 : 1 }
        let wanted = heardTempo * times(pace)
        func distance(_ pace: BeatGrid.Pace) -> Double { abs(log2(heard.beatsPerMinute * times(pace) / wanted)) }
        return [BeatGrid.Pace.heard, .half, .double].min { distance($0) < distance($1) }!
    }

    public mutating func set(_ bpm: Double) {
        beatsPerMinute = BeatChoice.limit(bpm)
        pace = .heard
    }

    /// Counts at half or double the tempo of now.
    public mutating func change(_ change: BeatGrid.Pace) {
        guard change != .heard else { return }
        if let beatsPerMinute { set(beatsPerMinute * (change == .half ? 0.5 : 2)); return }
        switch (pace, change) {
        case (.heard, _): pace = change
        case (.half, .double), (.double, .half): pace = .heard
        default: break
        }
    }

    /// Takes the tempo of taps. With the place in the take where the last tap fell, the beats move under the taps too.
    public mutating func tapped(_ bpm: Double, at time: Double?) {
        set(bpm)
        guard let time, let beatsPerMinute else { return }
        let beat = 60 / beatsPerMinute
        downbeat = time - ((time - downbeat) / beat).rounded() * beat
    }
}

/// Finds a tempo from taps on the screen.
public struct TapTempo: Equatable, Sendable {
    private var taps: [Double] = []
    public init() {}

    /// Returns the tempo after two or more taps. A pause of two seconds starts again.
    public mutating func tap(at time: Double) -> Double? {
        if let last = taps.last, time - last > 2 { taps = [] }
        taps.append(time)
        taps = taps.suffix(8)
        guard taps.count > 1, let first = taps.first, time > first else { return nil }
        return 60 * Double(taps.count - 1) / (time - first)
    }
}
