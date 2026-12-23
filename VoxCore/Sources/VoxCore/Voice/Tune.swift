import Foundation

/// How strongly and how fast the lead is moved to the key.
public struct Tune: Codable, Hashable, Sendable {
    /// Share of the distance that is corrected, 0 to 1.
    public var strength: Double
    /// Seconds in which a note gets most of the way to its target. 0 is the hard-tuned sound.
    public var speed: Double

    public static let speeds = 0.0...0.2

    public init(strength: Double, speed: Double) {
        self.strength = min(1, max(0, strength)); self.speed = min(Tune.speeds.upperBound, max(0, speed))
    }

    public static let off = Tune(strength: 0, speed: 0.12)
    public static let gentle = Tune(strength: 0.6, speed: 0.12)
    public static let pop = Tune(strength: 0.9, speed: 0.04)
    public static let hard = Tune(strength: 1, speed: 0)

    public var isOff: Bool { strength <= 0 }

    /// The stronger and the faster of both.
    func joined(with other: Tune) -> Tune {
        if other.isOff { return self }
        return isOff ? other : Tune(strength: max(strength, other.strength), speed: min(speed, other.speed))
    }
}

/// Works out by how much the lead has to move at every moment (AD-13).
public enum Tuner {
    /// The sung notes on the notes of the key. A note that the singer placed between two of them goes to the nearer one.
    public static func corrected(_ notes: [SungNote], key: Key) -> [SungNote] {
        notes.map { note in
            guard !isWelcome(note.midi, in: key) else { return note }
            let place = Double(note.midi) + note.cents / 100
            let nearest = (note.midi - 2...note.midi + 2).filter { isWelcome($0, in: key) }.min { abs(Double($0) - place) < abs(Double($1) - place) }
            var out = note
            out.midi = nearest ?? note.midi
            return out
        }
    }

    /// The raised seventh belongs to a minor key as well: it leads to the tonic.
    private static func isWelcome(_ midi: Int, in key: Key) -> Bool {
        key.contains(midi) || (key.mode == .minor && PitchClass.of(midi - key.tonic) == 11)
    }

    /// The correction over time. Like a hand on the pitch: it pulls towards the target, and the slower it is, the more of
    /// the vibrato and the slides of the singer gets through.
    public static func line(_ trace: PitchTrace, notes: [SungNote], tune: Tune) -> TuneLine {
        var moves = [Float](repeating: 0, count: trace.count)
        guard !tune.isOff, !notes.isEmpty else { return TuneLine(step: trace.step, moves: []) }
        let pull = tune.speed > 0 ? 1 - exp(-trace.step / tune.speed) : 1
        var at = 0, now = 0.0, rest = Int.max
        for i in 0..<trace.count {
            let time = Double(i) * trace.step
            guard trace.isVoiced(i) else { rest = rest == .max ? .max : rest + 1; continue }
            // Slides belong to the note they lead to, and a moment between two notes to the nearer one.
            while at + 1 < notes.count, time >= notes[at + 1].start || time - notes[at].end > notes[at + 1].start - time { at += 1 }
            // After a rest every note starts where the singer put it.
            if Double(rest) * trace.step > 0.05 { now = 0 }
            rest = 0
            let wanted = Double(notes[at].midi) - Double(trace.midi[i])
            // Further away than a third is an ornament or a wrong reading. Leave it alone.
            now += ((abs(wanted) < 3.5 ? wanted : 0) - now) * pull
            moves[i] = Float(now * tune.strength)
        }
        return TuneLine(step: trace.step, moves: moves)
    }
}

/// Semitones by which the lead moves, over time.
public struct TuneLine: Equatable, Sendable {
    public let step: Double
    public let moves: [Float]

    public static let still = TuneLine(step: 1, moves: [])
    public var isStill: Bool { moves.isEmpty }

    public func value(at time: Double) -> Double {
        guard !moves.isEmpty else { return 0 }
        let place = min(Double(moves.count - 1), max(0, time / step)), i = Int(place), n = min(moves.count - 1, i + 1)
        return Double(moves[i]) + (Double(moves[n]) - Double(moves[i])) * (place - Double(i))
    }
}
