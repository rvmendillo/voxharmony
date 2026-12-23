import Foundation

/// An improvised voice: under every long note it runs through the chord and the scale, and it is silent in between
/// (E05-REQ-09 to 11). The same seed always gives the same line (AD-8).
enum AdLib {
    /// `beat` is the length of a beat in seconds.
    static func line(_ notes: [SungNote], key: Key, chords: [Chord], beat: Double, seed: UInt64) -> [PlannedNote] {
        var random = SeededRandom(seed: seed), out: [PlannedNote] = [], last: Int?
        for (i, note) in notes.enumerated() where note.duration >= 0.95 * beat {
            var unit: Double, count: Int
            if note.duration < 1.5 * beat {
                // A single beat gets a small turn. More would be restless.
                count = random.chance(0.6) ? 2 : 3
                unit = note.duration / Double(count)
            } else {
                // Eighths, triplets or sixteenths, but never faster than a voice can sing.
                let units = [beat / 2, beat / 3, beat / 4].filter { $0 >= 0.11 && note.duration / $0 >= 3 }
                unit = units.isEmpty ? note.duration / 3 : units[random.int(0...(units.count - 1))]
                count = min(9, max(3, Int(note.duration / unit)) - (note.duration / unit >= 5 ? random.int(0...1) : 0))
            }
            let run = run(count, over: note.midi, chords[i], key, from: last, &random)
            for (k, midi) in run.enumerated() {
                // The last note rests until the singer ends.
                let start = note.start + Double(k) * unit, end = k + 1 == run.count ? note.end : start + unit
                out.append(PlannedNote(start: start, end: end, lead: note.midi, target: midi))
            }
            last = run.last
        }
        return out
    }

    /// Notes that begin and end on the chord. In between they go by step, and now and then they leap within the chord.
    private static func run(_ count: Int, over lead: Int, _ chord: Chord, _ key: Key, from last: Int?, _ random: inout SeededRandom) -> [Int] {
        let register = (lead + 3)...(lead + 16)
        // The notes of the scale that suit the chord. A chord from outside the key brings its own.
        let isInKey = chord.classes.allSatisfy(key.contains)
        let ladder = register.filter { midi in
            if chord.contains(midi) { return true }
            return key.contains(midi) && (isInKey || (!chord.contains(midi - 1) && !chord.contains(midi + 1)))
        }
        let homes = ladder.indices.filter { chord.contains(ladder[$0]) }
        guard ladder.count > 2, homes.count > 1 else { return [Int](repeating: lead + 4, count: count) }
        let middle = last ?? lead + 8
        let near = homes.sorted { abs(ladder[$0] - middle) < abs(ladder[$1] - middle) }
        let start = near[random.int(0...min(1, near.count - 1))]
        // An end that can be reached by step, and another one than the start where that is possible.
        let others = homes.filter { $0 != start }, reach = others.filter { abs($0 - start) < count }
        let end = reach.isEmpty ? others.min { abs($0 - start) < abs($1 - start) }! : reach[random.int(0...(reach.count - 1))]
        var at = start, out = [ladder[start]]
        for k in 1..<count {
            let left = count - 1 - k
            // Places from which the end is still in reach, without being there too early.
            var next: [Int] = []
            for step in [-2, -1, 1, 2] {
                let place = at + step, isEarly = left == 1 && place == end
                if ladder.indices.contains(place), abs(place - end) <= left * 2, !isEarly { next.append(place) }
            }
            if left == 0 { next = [end] }
            if next.isEmpty { next = [min(ladder.count - 1, max(0, at + (end > at ? 1 : -1)))] }
            // Steps are likelier than leaps, and the way to the end likelier than away from it.
            let weights = next.map { place -> Double in
                let size = abs(place - at) == 1 ? 3.0 : 1.0, isTowards = abs(place - end) < abs(at - end)
                return size * (isTowards ? 1.6 : 1)
            }
            var pick = random.unit() * weights.reduce(0, +), chosen = next[next.count - 1]
            for (place, weight) in zip(next, weights) {
                pick -= weight
                if pick <= 0 { chosen = place; break }
            }
            at = chosen
            out.append(ladder[at])
        }
        // Sometimes the last note is reached from a semitone below, the one note that may lie outside the key.
        if count > 3, random.chance(0.35), out[count - 3] != out[count - 1] - 1 { out[count - 2] = out[count - 1] - 1 }
        return out
    }
}
