import Foundation

/// A voice of thirds, sevenths and ninths (E05-REQ-07). These notes give a chord its colour. Among all lines of such notes it
/// takes the smoothest one, as jazz arrangers write it: by step where it can, without sitting on one note.
enum JazzVoice {
    /// `side` is 1 above the lead and -1 below it. `other` is a voice that sings already, whose notes this one avoids.
    static func targets(_ notes: [SungNote], side: Int, key: Key, chords: [Chord], other: [Int]? = nil) -> [Int] {
        guard !notes.isEmpty else { return [] }
        let options = notes.indices.map { i -> [(midi: Int, cost: Double)] in
            let note = notes[i], colour = colours(of: chords[i], in: key), isHeld = note.duration >= HarmonyPlanner.held
            var out: [(midi: Int, cost: Double)] = []
            for distance in 3...11 {
                let midi = note.midi + side * distance, pc = PitchClass.of(midi)
                var cost = 0.25 * abs(Double(distance) - 5)
                if !colour.contains(pc) {
                    // Quick notes may pass through the rest of the chord and the scale.
                    guard !isHeld, chords[i].contains(midi) || key.contains(midi) else { continue }
                    cost += chords[i].contains(midi) ? 1.5 : 3
                }
                if let other, PitchClass.of(other[i]) == pc { cost += 4 }
                out.append((midi, cost))
            }
            return out
        }
        var scores = options[0].map(\.cost), back: [[Int]] = []
        for i in notes.indices.dropFirst() {
            let isNewPhrase = notes[i].start - notes[i - 1].end > 0.6
            var next: [Double] = [], from: [Int] = []
            for option in options[i] {
                let ways = options[i - 1].indices.map { k -> Double in
                    scores[k] + (isNewPhrase ? 0.2 : 1) * move(abs(option.midi - options[i - 1][k].midi), repeats: notes[i].midi == notes[i - 1].midi)
                }
                let best = ways.indices.min { ways[$0] < ways[$1] }!
                next.append(ways[best] + option.cost)
                from.append(best)
            }
            scores = next
            back.append(from)
        }
        var at = scores.indices.min { scores[$0] < scores[$1] }!, path = [at]
        for from in back.reversed() { at = from[at]; path.append(at) }
        return zip(options, path.reversed()).map { $0[$1].midi }
    }

    /// What it costs to go on by so many semitones. When the lead repeats its note, the voice may do so too.
    private static func move(_ semitones: Int, repeats: Bool) -> Double {
        switch semitones {
        case 0: repeats ? 0 : 2.2
        case 1, 2: 0.5
        default: 0.8 * Double(semitones) - 1
        }
    }

    /// Third, seventh and ninth of a chord. When it is a plain triad, the key says which seventh and ninth belong to it.
    static func colours(of chord: Chord, in key: Key) -> Set<Int> {
        let steps = chord.kind.steps, third = steps[1]
        let seventh: Int
        if steps.count > 3 {
            seventh = steps[3]
        } else if third == 4, key.contains(chord.root + 11), key.contains(chord.root + 4) {
            seventh = 11
        } else {
            seventh = 10
        }
        let ninth = key.contains(chord.root + 2) || !key.contains(chord.root + 1) ? 2 : 1
        return Set([third, seventh, ninth].map { PitchClass.of(chord.root + $0) })
    }
}
