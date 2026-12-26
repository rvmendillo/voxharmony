import Foundation

/// Voices that stand in a chord around the lead, as in an arrangement for a choir.
///
/// Which note of the chord a voice takes depends on what the lead sings: its root, its third or its fifth. Under quick notes
/// that only pass, the voices wait. Under longer ones the whole chord moves along in scale steps.
///
/// A chord with a seventh has four notes. When a bass sings the root, the other voices leave it out and share the third, the
/// fifth and the seventh, as arrangers do. Without a bass the voices stay with the plain chord.
enum ChordVoicing {
    /// Seconds up to which a passing note leaves the voices where they are.
    static let quick = 0.6

    /// `steps` count the notes of the chord from the lead: -1 is the next one below, 2 the second above.
    static func targets(_ notes: [SungNote], _ steps: (root: Int, third: Int, fifth: Int), key: Key, chords: [Chord], isSignature: [Bool], hasBass: Bool = false) -> [Int] {
        var out = [Int?](repeating: nil, count: notes.count)
        for (i, note) in notes.enumerated() {
            let chord = isSignature[i] ? home(key) : chords[i]
            out[i] = (hasBass ? withSeventh(note.midi, chord, steps) : nil) ?? voiced(note.midi, chord.triad, steps)
        }
        let anchors = out
        for i in notes.indices where anchors[i] == nil {
            let lead = notes[i].midi
            // The nearest note of a chord in the same phrase, first the one that comes.
            let near = [i + 1, i - 1, i + 2, i - 2].first { j in
                notes.indices.contains(j) && anchors[j] != nil && abs(notes[j].midi - lead) <= 5 && abs(notes[j].start - notes[i].start) < 2
            }
            guard let near, let target = anchors[near] else {
                out[i] = voiced(lead, usual(for: lead, key), steps) ?? lead - 5
                continue
            }
            let isBelow = target < notes[near].midi, clashes = abs(target - lead) < 2 || (target < lead) != isBelow
            if notes[i].duration <= quick, !isSignature[i], !clashes {
                out[i] = target
            } else {
                out[i] = moved(target, from: notes[near].midi, to: lead, key)
            }
        }
        return out.map { $0! }
    }

    /// The root of the chord, at least a sixth below the lead. It moves to the nearest place where the next root is.
    static func bass(_ notes: [SungNote], key: Key, chords: [Chord], isSignature: [Bool]) -> [Int] {
        var last: Int?
        return notes.indices.map { i in
            let lead = notes[i].midi, root = (isSignature[i] ? home(key) : chords[i]).root
            let lowest = max(HarmonyPlanner.range.lowerBound, lead - 24)
            let places = (lowest...max(lowest, lead - 8)).filter { PitchClass.of($0 - root) == 0 }
            // A low lead leaves little room below. Then the bass sings as deep as it can.
            guard !places.isEmpty else { return (lowest..<(lowest + 12)).first { PitchClass.of($0 - root) == 0 }! }
            let near = last ?? lead - 16
            let place = places.min { abs($0 - near) < abs($1 - near) }!
            last = place
            return place
        }
    }

    /// The same with the seventh, for a group whose bass has the root. Nil when the chord has none, when the lead sings no note
    /// of it, and when a voice would come to stand a semitone beside the lead.
    private static func withSeventh(_ lead: Int, _ chord: Chord, _ steps: (root: Int, third: Int, fifth: Int)) -> Int? {
        let above = chord.kind.steps, place = PitchClass.of(lead - chord.root)
        guard above.count == 4, let role = above.firstIndex(of: place) else { return nil }
        if role == 0, above[3] == 11 { return nil }
        let notes = role == 0 ? above : Array(above.dropFirst())
        var left = [steps.root, steps.third, steps.fifth][min(role, 2)], at = lead
        let way = left > 0 ? 1 : -1
        while left != 0 {
            at += way
            if notes.contains(PitchClass.of(at - chord.root)) { left -= way }
        }
        return at
    }

    /// The chord note that this voice takes, or nil when the lead does not sing one.
    private static func voiced(_ lead: Int, _ chord: Chord, _ steps: (root: Int, third: Int, fifth: Int)) -> Int? {
        guard let role = chord.classes.firstIndex(of: PitchClass.of(lead)) else { return nil }
        var left = [steps.root, steps.third, steps.fifth][min(role, 2)], at = lead
        let way = left > 0 ? 1 : -1
        while left != 0 {
            at += way
            if chord.contains(at) { left -= way }
        }
        return at
    }

    /// Moves by as many scale steps as the lead does.
    private static func moved(_ target: Int, from: Int, to: Int, _ key: Key) -> Int {
        guard let a = key.degree(of: from), let b = key.degree(of: to), let note = key.note(b - a, stepsFrom: target) else { return target + to - from }
        return note
    }

    static func home(_ key: Key) -> Chord { Chord(key.doClass, .major) }

    /// The chord that a note of the scale usually belongs to, when nobody says which one it is.
    static func usual(for midi: Int, _ key: Key) -> Chord {
        let family = Chord.family(of: key), order = key.mode == .major ? [0, 4, 3, 5, 1, 2, 6] : [0, 7, 3, 5, 2, 6, 4, 1]
        return order.map { family[$0] }.first { $0.contains(midi) } ?? Chord(midi, key.contains(midi + 4) ? .major : .minor)
    }
}

extension Key {
    /// Place in the scale, counted on over the octaves. Nil for a note outside it.
    func degree(of midi: Int) -> Int? {
        let place = PitchClass.of(midi - tonic)
        return mode.steps.firstIndex(of: place).map { $0 + mode.steps.count * ((midi - tonic - place) / 12) }
    }
}
