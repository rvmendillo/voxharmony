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
    /// `crowd` is how many notes a beat usually has, as a power of two.
    static func pulse(_ starts: [Double], _ weights: [Double], crowd usual: Double = 0.2) -> (Double, Double) {
        let stretch = 10.0, end = starts.last!
        // The notes of each stretch, which is the same for every tempo.
        var stretches: [Range<Int>] = [], from = starts[0]
        repeat {
            let a = starts.firstIndex { $0 >= from } ?? starts.count, b = starts.firstIndex { $0 >= from + stretch } ?? starts.count
            stretches.append(a..<max(a, b))
            from += stretch / 2
        } while from + stretch / 2 < end
        func strength(_ f: Double) -> Double {
            let turn = 2 * Double.pi * f
            let across = zip(starts, weights).map { $1 * cos(turn * $0) }, up = zip(starts, weights).map { $1 * sin(turn * $0) }
            var sum = 0.0, total = 0.0
            for stretch in stretches {
                var x = 0.0, y = 0.0
                for i in stretch { x += across[i]; y += up[i]; total += weights[i] }
                sum += (x * x + y * y).squareRoot()
            }
            return total > 0 ? sum / total : 0
        }
        let notesPerSecond = Double(starts.count - 1) / max(1, end - starts[0])
        var best = (score: -1.0, bpm: 100.0, steadiness: 0.0)
        for bpm in stride(from: slowest, through: fastest, by: 0.25) {
            let f = bpm / 60
            // Notes on the beat, notes on half beats, and a liking for walking pace. Songs also have about one note to a
            // beat; without that, a slow tune is taken for one of double the tempo. Chosen on 844 songs, where the tempo
            // is now right for 88 % and was for 67 %.
            let distance = log2(bpm / 104) / 0.6, crowd = (log2(notesPerSecond / f) - usual) / 0.8
            let one = strength(f), two = strength(2 * f)
            let score = (one + two) * exp(-0.5 * (distance * distance + crowd * crowd))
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

    /// Three or four beats to a bar, and which beat comes first.
    ///
    /// Long notes like the first beat, short ones the last, and songs seldom begin just anywhere. The table counts what
    /// happens on each beat of a bar in 4,307 songs from the WuYun song set (CC BY 4.0, see THIRD_PARTY_NOTICES). On 1,121
    /// songs that were left out of the count, with perfect beats, the metre is right for 98 % and the first beat for 77 %.
    static func bars(_ notes: [SungNote], _ beats: [Double]) -> (Int, Int) {
        let grid = BeatGrid(beats: beats, beatsPerBar: 1, firstBar: 0, confidence: 1), happenings = happenings(notes, grid)
        let first = Int(grid.beat(at: notes[0].start).rounded()), last = Int(grid.beat(at: notes[notes.count - 1].start).rounded())
        // Beats that follow each other say much the same, so many of them do not count as much as their number.
        let trust = 0.7 / pow(max(1, Double(happenings.count) / 16), 0.6)
        var best = (score: -Double.infinity, perBar: 4, first: 0)
        for (bar, liking) in [(four, 0.0), (three, -1.2)] {
            let perBar = bar.beats.count
            for place in 0..<perBar { // of the first beat of the grid within its bar
                var score = 0.0
                for (k, happening) in happenings { score += bar.beats[PitchClass.wrap(k + place, perBar)][happening] }
                score = trust * score + bar.first[PitchClass.wrap(first + place, perBar)] + bar.last[PitchClass.wrap(last + place, perBar)] + liking
                if score > best.score { best = (score, perBar, PitchClass.wrap(-place, perBar)) }
            }
        }
        return (best.perBar, best.first)
    }

    /// What happens on each beat from the first note on, as a column of the tables: a rest, a held note, or a new note by
    /// its length in beats (up to 0.8, 1.4, 2.4 and more), and whether another note begins half way to the next beat.
    private static func happenings(_ notes: [SungNote], _ grid: BeatGrid) -> [(beat: Int, column: Int)] {
        let from = max(0, Int(grid.beat(at: notes[0].start).rounded(.down))), to = Int(grid.beat(at: notes[notes.count - 1].end).rounded(.up))
        guard to > from else { return [] }
        var kinds = [Int](repeating: 0, count: to - from), halves = [Bool](repeating: false, count: to - from)
        for note in notes {
            let start = grid.beat(at: note.start) - Double(from), end = grid.beat(at: note.end) - Double(from), length = end - start
            let near = Int(start.rounded()), below = Int(start.rounded(.down))
            if kinds.indices.contains(near), abs(start - Double(near)) < 0.2 { kinds[near] = max(kinds[near], length < 0.8 ? 2 : length < 1.4 ? 3 : length < 2.4 ? 4 : 5) }
            if halves.indices.contains(below), abs(start - Double(below) - 0.5) < 0.2 { halves[below] = true }
            for k in max(0, Int((start + 0.2).rounded(.up)))..<max(0, Int((start + 0.2).rounded(.up)), min(kinds.count, Int((end - 0.2).rounded(.up)))) { kinds[k] = max(kinds[k], 1) }
        }
        return kinds.indices.map { (from + $0, 2 * kinds[$0] + (halves[$0] ? 1 : 0)) }
    }

    /// What is usual on each beat of a bar, and on which beat songs begin and end.
    private struct Bar {
        let beats: [[Double]], first: [Double], last: [Double]
        init(beats: String, first: String, last: String) {
            let table = Chances.table(beats)
            // Only the place counts, not that waltzes have more quarter notes: how much more usual something is on this beat
            // than on the others.
            let usual = table[0].indices.map { column in log(table.reduce(0) { $0 + exp($1[column]) } / Double(table.count)) }
            self.beats = table.map { row in zip(row, usual).map { $0 - $1 } }
            self.first = Chances.row(first); self.last = Chances.row(last)
        }
    }

    //  rest      held      up to 0.8 up to 1.4 up to 2.4 longer; the second number of each pair is with a note half way
    private static let four = Bar(beats: """
         73  34 141  27  39 171 244   1 130   1 139   1
         55  15 353  86  37 192 194   1  38   1  30   1
         66  21 313  49  36 148 239   1 102   1  26   1
         75  27 300  84  36 184 273   1  12   1   9   1
        """, first: "639 123 105 134", last: "511 78 246 165")
    private static let three = Bar(beats: """
         19   5 115  13  18  84 324   1 242   1 180   1
         31   6 452  70   8  53 246   1 106   1  28   1
         29  11 305  71  18 140 407   1  13   1   6   1
        """, first: "642 67 292", last: "539 309 153")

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
