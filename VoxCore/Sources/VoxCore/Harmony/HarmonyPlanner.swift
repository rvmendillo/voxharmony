import Foundation

/// One note of a harmony voice, planned for one sung note (AD-4).
public struct PlannedNote: Codable, Equatable, Sendable {
    public var start: Double
    public var end: Double
    /// The sung note as a MIDI number.
    public var lead: Int
    /// The harmony note as a MIDI number.
    public var target: Int

    public init(start: Double, end: Double, lead: Int, target: Int) {
        self.start = start; self.end = end; self.lead = lead; self.target = target
    }

    public var interval: Int { target - lead }
    public var asSung: SungNote { SungNote(start: start, end: end, midi: target) }
}

/// Chooses every harmony note once per sung note (INV-4).
public enum HarmonyPlanner {
    /// C2 to C6: where a voice still sounds like a voice.
    public static let range = 36...84

    /// One line of notes for each voice of the style.
    public static func plan(_ notes: [SungNote], style: Style, key: Key) -> [[PlannedNote]] {
        style.voices.map { voice in
            let targets = notes.indices.map { target(notes, $0, voice.rule, key) }
            let line = zip(notes, targets).map { PlannedNote(start: $0.start, end: $0.end, lead: $0.midi, target: $1) }
            return withinRange(line)
        }
    }

    private static func target(_ notes: [SungNote], _ i: Int, _ rule: VoiceRule, _ key: Key) -> Int {
        let midi = notes[i].midi
        switch rule {
        case .octaves(let n): return midi + 12 * n
        case .pentatonic(let n): return pentatonic(midi, n, key)
        case .scale(let n):
            if let note = key.note(n, stepsFrom: midi) { return note }
            // A note outside the scale leans on a neighbour. It moves in parallel with it, which keeps the colour of the interval.
            let neighbours = [i + 1, i - 1].filter { notes.indices.contains($0) && abs(notes[$0].midi - midi) <= 2 }
            for j in neighbours { if let note = key.note(n, stepsFrom: notes[j].midi) { return midi + note - notes[j].midi } }
            return consonance(from: midi, near: 12.0 / 7 * Double(n)) { key.contains($0) }
        }
    }

    /// The nearest clean interval that ends on a welcome note.
    private static func consonance(from midi: Int, near usual: Double, _ isWelcome: (Int) -> Bool) -> Int {
        let up = usual < 0 ? -1 : 1
        let distances = (3...max(12, Int(2 * abs(usual)))).filter { [0, 3, 4, 5, 7, 8, 9].contains($0 % 12) }
        func cost(_ d: Int) -> Double { abs(Double(d) - abs(usual)) + (isWelcome(midi + up * d) ? 0 : 6) }
        return midi + up * distances.min { cost($0) < cost($1) }!
    }

    /// Notes of the pentatonic scale move by its steps. Fa and ti are not in it. They take the notes of the chords they
    /// usually belong to: fa, la, do and sol, ti, re.
    private static func pentatonic(_ midi: Int, _ n: Int, _ key: Key) -> Int {
        let scale = Key(tonic: key.doClass, mode: .major)
        if let note = scale.note(n, stepsFrom: midi, of: Key.Mode.major.pentatonicSteps) { return note }
        let step = PitchClass.of(midi - scale.tonic)
        let friends = step == 5 ? [9, 0] : step == 11 ? [7, 2] : Key.Mode.major.pentatonicSteps
        return consonance(from: midi, near: 12.0 / 5 * Double(n)) { friends.contains(PitchClass.of($0 - scale.tonic)) }
    }

    /// A phrase that leaves the range moves by an octave as a whole. Single notes move only when that does not help.
    private static func withinRange(_ line: [PlannedNote]) -> [PlannedNote] {
        var out = line, from = 0
        func move(_ notes: Range<Int>) {
            let low = notes.map { out[$0].target }.min()!, high = notes.map { out[$0].target }.max()!
            let shift = low < range.lowerBound ? 12 : high > range.upperBound ? -12 : 0
            guard shift != 0 else { return }
            if low + shift >= range.lowerBound, high + shift <= range.upperBound {
                for i in notes { out[i].target += shift }
            } else {
                for i in notes {
                    while out[i].target < range.lowerBound { out[i].target += 12 }
                    while out[i].target > range.upperBound { out[i].target -= 12 }
                }
            }
        }
        for i in line.indices where i + 1 == line.count || line[i + 1].start - line[i].end > 0.35 {
            move(from..<(i + 1))
            from = i + 1
        }
        return out
    }
}

extension Key {
    /// The note `n` scale steps above or below a note of the scale. Nil when the note is not in it.
    public func note(_ n: Int, stepsFrom midi: Int, of steps: [Int]? = nil) -> Int? {
        let steps = steps ?? mode.steps, place = PitchClass.of(midi - tonic)
        guard let i = steps.firstIndex(of: place) else { return nil }
        let j = PitchClass.wrap(i + n, steps.count), octaves = (i + n - j) / steps.count
        return midi - place + steps[j] + 12 * octaves
    }
}
