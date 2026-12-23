import Foundation

/// Finds the beat of a tune from where its notes start.
public enum BeatFinder {
    static let slowest = 50.0, fastest = 190.0

    public static func grid(_ notes: [SungNote], duration: Double) -> BeatGrid? {
        guard notes.count >= 6 else { return nil }
        let starts = notes.map(\.start)
        // Long notes tend to start on strong beats.
        let weights = notes.map { 0.5 + min($0.duration, 1.2) }
        let (tempo, steadiness) = pulse(starts, weights)
        let beats = follow(starts, weights, period: 60 / tempo, duration: duration)
        guard beats.count >= 4 else { return nil }
        let (perBar, first) = bars(notes, beats)
        return BeatGrid(beats: beats, beatsPerBar: perBar, firstBar: first, confidence: agreement(starts, weights, beats) * min(1, max(0, (steadiness - 0.55) / 0.3)))
    }

    /// The tempo at which note starts line up best, judged in overlapping stretches so that slow drift does no harm.
    static func pulse(_ starts: [Double], _ weights: [Double]) -> (Double, Double) {
        let stretch = 10.0, end = starts.last!
        func strength(_ f: Double) -> Double {
            var sum = 0.0, total = 0.0, from = starts[0]
            repeat {
                var x = 0.0, y = 0.0, w = 0.0
                for (t, v) in zip(starts, weights) where t >= from && t < from + stretch {
                    x += v * cos(2 * .pi * f * t); y += v * sin(2 * .pi * f * t); w += v
                }
                sum += (x * x + y * y).squareRoot(); total += w
                from += stretch / 2
            } while from + stretch / 2 < end
            return total > 0 ? sum / total : 0
        }
        var best = (score: -1.0, bpm: 100.0, steadiness: 0.0)
        for bpm in stride(from: slowest, through: fastest, by: 0.25) {
            let f = bpm / 60
            // Notes on the beat, notes on half beats, and a liking for walking pace.
            let distance = log2(bpm / 104) / 0.75
            let one = strength(f), two = strength(2 * f)
            let score = (one + 0.6 * two) * exp(-0.5 * distance * distance)
            if score > best.score { best = (score, bpm, max(one, two)) }
        }
        return (best.bpm, best.steadiness)
    }

    /// Beats that stay near the period and fall on note starts (dynamic programming after Ellis 2007).
    static func follow(_ starts: [Double], _ weights: [Double], period: Double, duration: Double) -> [Double] {
        let step = 0.01, count = Int(duration / step) + 1, spread = 0.03
        var pull = [Double](repeating: 0, count: count)
        let mean = weights.reduce(0, +) / Double(weights.count)
        for (t, w) in zip(starts, weights) {
            for k in max(0, Int((t - 0.09) / step))...min(count - 1, Int((t + 0.09) / step)) where k < count {
                let d = (Double(k) * step - t) / spread
                pull[k] += w / mean * exp(-0.5 * d * d)
            }
        }
        let gap = period / step, near = Int(gap * 0.6), far = Int(gap * 1.6), stiffness = 60.0
        var score = pull, from = [Int](repeating: -1, count: count)
        for t in 0..<count {
            var best = 0.0
            for g in near...far where t - g >= 0 {
                let bend = log(Double(g) / gap)
                let s = score[t - g] - stiffness * bend * bend
                if s > best { best = s; from[t] = t - g }
            }
            score[t] += best
        }
        let tail = max(0, count - Int(gap * 1.2))
        var t = (tail..<count).max { score[$0] < score[$1] }!
        var beats: [Double] = []
        while t >= 0 { beats.append(Double(t) * step); t = from[t] }
        return beats.reversed()
    }

    /// Three or four beats to a bar, and which beat comes first: the one where long notes and new pitches gather.
    static func bars(_ notes: [SungNote], _ beats: [Double]) -> (Int, Int) {
        var accent = [Double](repeating: 0, count: beats.count)
        func nearest(_ t: Double) -> Int { beats.indices.min { abs(beats[$0] - t) < abs(beats[$1] - t) }! }
        let opening = nearest(notes[0].start)
        for note in notes {
            let k = nearest(note.start)
            let gap = k + 1 < beats.count ? beats[k + 1] - beats[k] : beats[k] - beats[k - 1]
            if abs(beats[k] - note.start) < 0.25 * gap { accent[k] += min(4, note.duration / gap) }
        }
        var best = (score: -Double.infinity, perBar: 4, first: 0)
        for perBar in [4, 3] {
            for first in 0..<perBar {
                let on = stride(from: first, to: beats.count, by: perBar).map { accent[$0] }
                let all = accent.reduce(0, +) / Double(accent.count)
                let score = on.reduce(0, +) / Double(max(1, on.count)) - all + (perBar == 4 ? 0.3 : 0)
                    // Tunes like to begin on the first beat of a bar.
                    + (opening % perBar == first ? 0.6 : 0)
                if score > best.score { best = (score, perBar, first) }
            }
        }
        return (best.perBar, best.first)
    }

    /// Share of note weight near beats and half beats, with chance taken out.
    static func agreement(_ starts: [Double], _ weights: [Double], _ beats: [Double]) -> Double {
        var near = 0.0, total = 0.0
        for (t, w) in zip(starts, weights) {
            guard let k = beats.lastIndex(where: { $0 <= t + 1e-9 }), k + 1 < beats.count else { continue }
            let place = (t - beats[k]) / (beats[k + 1] - beats[k])
            total += w
            if min(place, abs(place - 0.5), 1 - place) < 0.1 { near += w }
        }
        return total > 0 ? max(0, (near / total - 0.4) / 0.6) : 0
    }
}
