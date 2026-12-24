import Foundation

/// A beat made with the mouth, for a cappella (E05-REQ-15). It follows the beats of the singer, who breathes, and not a machine.
public struct Beatbox: Equatable, Sendable {
    public struct Pattern: Identifiable, Hashable, Sendable {
        public let id: String
        public let name: String
        public let hint: String
        /// Places in a bar of four, in beats, with a level. For other bars see `hits`.
        let kick: [Hit], snare: [Hit], hat: [Hit], snap: [Hit]
        /// Where the second half of a beat falls. Two thirds is a swing.
        let half: Double
    }

    struct Hit: Hashable { var beat: Double, level: Double; init(_ beat: Double, _ level: Double) { self.beat = beat; self.level = level } }
    enum Sound: Int { case kick, snare, hat, snap }

    public static let all: [Pattern] = [
        Pattern(id: "easy-pop", name: "Easy Pop", hint: "Boots and cats, straight on",
                kick: [Hit(0, 1), Hit(2, 0.9), Hit(2.5, 0.6)], snare: [Hit(1, 0.9), Hit(3, 0.95)], hat: (0..<8).map { Hit(Double($0) / 2, $0 % 2 == 0 ? 0.6 : 0.4) }, snap: [], half: 0.5),
        Pattern(id: "slow-ballad", name: "Slow Ballad", hint: "Half as busy, with room to breathe",
                kick: [Hit(0, 1), Hit(1.5, 0.5)], snare: [Hit(2, 0.8)], hat: (0..<4).map { Hit(Double($0), 0.4) }, snap: [], half: 0.5),
        Pattern(id: "doo-wop", name: "Doo-Wop Swing", hint: "Swinging, with snaps on two and four",
                kick: [Hit(0, 0.9), Hit(2, 0.8), Hit(3.5, 0.4)], snare: [], hat: [Hit(0, 0.45), Hit(1, 0.5), Hit(1.5, 0.4), Hit(2, 0.45), Hit(3, 0.5), Hit(3.5, 0.4)], snap: [Hit(1, 1), Hit(3, 1)], half: 2.0 / 3),
        Pattern(id: "finger-snaps", name: "Finger Snaps", hint: "Only snaps, like a group on a street corner",
                kick: [], snare: [], hat: [], snap: [Hit(1, 1), Hit(3, 1)], half: 0.5),
    ]

    public let pattern: Pattern
    let beats: BeatGrid

    public init?(id: String, beats: BeatGrid) {
        guard let pattern = Beatbox.all.first(where: { $0.id == id }) else { return nil }
        self.pattern = pattern; self.beats = beats
    }

    /// The hits of one bar. Bars that are not of four beats have a kick on the first beat and the pattern's light sounds on
    /// the others.
    func hits(inBarsOf count: Int) -> [(sound: Sound, hit: Hit)] {
        func all(_ sound: Sound, _ hits: [Hit]) -> [(sound: Sound, hit: Hit)] { hits.map { (sound, $0) } }
        if count == 4 { return all(.kick, pattern.kick) + all(.snare, pattern.snare) + all(.hat, pattern.hat) + all(.snap, pattern.snap) }
        if count == 2 { return hits(inBarsOf: 4).filter { $0.hit.beat < 2 } }
        let others = (1..<max(2, count)).map { Double($0) }
        var out: [(sound: Sound, hit: Hit)] = pattern.kick.isEmpty ? [] : [(.kick, Hit(0, 1))]
        if !pattern.hat.isEmpty { out += others.map { (.hat, Hit($0, 0.5)) } }
        if !pattern.snare.isEmpty { out.append((.snare, Hit(others.last!, 0.6))) }
        if !pattern.snap.isEmpty { out += others.map { (.snap, Hit($0, 0.8)) } }
        return out
    }

    /// Every hit between the start and the end of a take, in seconds.
    func times(until end: Double) -> [(sound: Sound, time: Double, level: Double)] {
        let bar = max(1, beats.beatsPerBar), before = beats.beat(at: 0) - Double(beats.firstBar), first = Int(before / Double(bar)) - 1
        let last = Int(beats.beat(at: end)) / bar + 1, one = hits(inBarsOf: bar)
        guard first <= last else { return [] }
        var out: [(sound: Sound, time: Double, level: Double)] = []
        for k in first...last {
            for (sound, hit) in one {
                let whole = hit.beat.rounded(.down), rest = hit.beat - whole
                let place = Double(beats.firstBar + k * bar) + whole + (rest == 0.5 ? pattern.half : rest), time = beats.time(ofBeat: place)
                if time >= 0, time < end { out.append((sound, time, hit.level)) }
            }
        }
        return out.sorted { $0.time < $1.time }
    }

    /// As loud as `loudness`, which is that of the singer.
    func sound(count: Int, sampleRate: Double, loudness: Double, seed: UInt64) -> [Float] {
        var out = [Float](repeating: 0, count: count), random = SeededRandom(seed: seed ^ 0xBEA7)
        // Three takes of each sound, so that no two hits in a row are the same.
        let sounds = [Sound.kick, .snare, .hat, .snap].map { sound in (0..<3).map { _ in Beatbox.make(sound, sampleRate, &random) } }
        for (sound, time, level) in times(until: Double(count) / sampleRate) {
            let hit = sounds[sound.rawValue][random.int(0...2)], from = Int(time * sampleRate) + random.int(0...Int(0.004 * sampleRate))
            let gain = Float(level * random.double(0.88...1) * 4 * loudness)
            for i in 0..<max(0, min(hit.count, count - from)) { out[from + i] += hit[i] * gain }
        }
        return out
    }

    /// One sound of the mouth, with a peak of 1: a soft "b", a "pf", a "ts" and a snap of the fingers.
    static func make(_ sound: Sound, _ rate: Double, _ random: inout SeededRandom) -> [Float] {
        let length = [0.22, 0.16, 0.06, 0.07][sound.rawValue], count = Int(length * rate), change = random.double(0.95...1.05)
        var out = [Float](repeating: 0, count: count), turn = 0.0
        var low = Biquad.lowPass([700, 6_500, 13_000, 4_200][sound.rawValue] * change, rate), high = Biquad.highPass([40, 900, 6_000, 1_300][sound.rawValue] * change, rate)
        for i in 0..<count {
            let t = Double(i) / rate, noise = random.double(-1...1), rise = min(1, t / 0.0015)
            var l: Float, r: Float = 0
            switch sound {
            case .kick:
                // The lips open with a puff, and the chest rings after it.
                turn += 2 * .pi * change * (52 + 120 * exp(-t / 0.022)) / rate
                l = Float(rise * noise * exp(-t / 0.009) * 0.9)
                low.run(&l, &r)
                l += Float(rise * sin(turn) * exp(-t / 0.075))
            case .snare:
                l = Float(rise * noise * exp(-t / 0.045))
                low.run(&l, &r); high.run(&l, &r)
                turn += 2 * .pi * change * (170 + 60 * exp(-t / 0.02)) / rate
                l += Float(rise * sin(turn) * exp(-t / 0.03) * 0.35)
            case .hat:
                l = Float(rise * noise * exp(-t / 0.016))
                low.run(&l, &r); high.run(&l, &r)
            case .snap:
                l = Float(rise * noise * (exp(-t / 0.006) + 0.5 * exp(-abs(t - 0.011) / 0.004)))
                low.run(&l, &r); high.run(&l, &r)
            }
            out[i] = l
        }
        let peak = max(1e-6, out.map(abs).max() ?? 1), fade = Int(0.008 * rate)
        for i in out.indices { out[i] *= min(1, Float(count - i) / Float(fade)) / peak }
        return out
    }
}
