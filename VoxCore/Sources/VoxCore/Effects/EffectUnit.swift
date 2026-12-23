import Foundation

/// Runs one effect on one group of voices (AD-12). All memory is taken in `init`, and `run` never waits.
final class EffectUnit {
    /// Seconds in which an effect fades in or out.
    static let crossover = 0.02
    /// Peaks of a singing voice are about this many times its loudness.
    static let peak = 2.5

    private let rate: Double
    private let presets: UnsafeMutablePointer<ChainSettings>
    private let presetCount: Int
    private var chain: EffectChain

    /// 0 is no effect, 1 the first preset.
    private var now = 0
    /// How far the effect has faded in, and its amount on the way to the one that is asked for.
    private var presence: Float = 0, amount: Float = 0

    /// `loudness` is the one of the take, as in `Loudness.of`.
    init(sampleRate: Double, loudness: Double) {
        rate = sampleRate
        let all = EffectPreset.all.map(\.chain)
        presetCount = all.count
        presets = .allocate(capacity: all.count)
        presets.initialize(from: all, count: all.count)
        chain = EffectChain(rate: sampleRate, loudness: loudness)
    }

    deinit { presets.deallocate(); chain.free() }

    /// Starts clean with this effect fully there, as after a jump.
    func reset(_ effect: Int, _ amount: Float, _ size: Float) {
        load(effect, size)
        presence = now == 0 ? 0 : 1
        self.amount = amount
    }

    /// True when `run` would leave the sound as it is (E07-REQ-10).
    func isIdle(_ effect: Int) -> Bool { effect == 0 && now == 0 }

    func run(_ l: UnsafeMutablePointer<Float>, _ r: UnsafeMutablePointer<Float>, count: Int, effect: Int, amount wanted: Float, size: Float) {
        // The old effect leaves first, then the new one comes.
        if effect != now, presence <= 0 { load(effect, size); amount = wanted }
        guard now != 0, count > 0 else { return }
        chain.turn(size: size)
        let isWanted = effect == now, step = Float(count) / Float(EffectUnit.crossover * rate)
        let presenceNext = isWanted ? min(1, presence + step) : max(0, presence - step)
        var amountNext = isWanted ? amount + (wanted - amount) * 0.2 : amount
        if abs(wanted - amountNext) < 1e-4 { amountNext = wanted }
        chain.run(l, r, count, presence: (presence, presenceNext), amount: (amount, amountNext))
        presence = presenceNext
        amount = amountNext
    }

    private func load(_ effect: Int, _ size: Float) {
        now = effect > 0 && effect <= presetCount ? effect : 0
        presence = 0
        if now != 0 { chain.load(presets[now - 1], size) }
    }
}

/// The parts of an effect at work. Every part goes sample by sample, so blocks of any size give the same sound.
private struct EffectChain {
    private let rate: Double, loudness: Double
    private var c = ChainSettings()
    private var clock = 0
    /// What is kept for later fades in from silence. Otherwise an effect that starts in the middle of a note would send that
    /// hard edge back as a click with every echo.
    private let onsetTime: Int

    // The numbers of the parts, ready for the loop.
    private var highPass = Biquad(), lowPass = Biquad(), bell = Biquad(), shelf = Biquad()
    private var attack: Float = 0, release: Float = 0, envelope: Float = 0, squeeze: Float = 1, squeezeStep: Float = 0, lift = 0.0
    private var driveIn: Float = 1, driveOut: Float = 1
    private var held: (Float, Float) = (0, 0), tick = 1.0
    private var slow = Wheel(), quick = Wheel()
    private var pipeTime = 0, echoTime = 0, beforeTime = 0, echoTone: (Float, Float) = (0, 0)
    private var times = SIMD8<Int32>.zero, tones = SIMD8<Float>.zero, decays = SIMD8<Float>.zero, softness: Float = 0, echoSoftness: Float = 0
    private var size: Float = 0, noise: UInt64 = 1, hiss: Float = 0

    private let wowLeft, wowRight, pipeLeft, pipeRight, late, echoLeft, echoRight, before: Ring
    private let spreadA, spreadB, spreadC, spreadD: Ring
    private let walls: UnsafeMutablePointer<Ring>

    /// Seconds from wall to wall. No two share a divisor, so their echoes never pile up.
    private static let wallTimes: [Double] = [0.0297, 0.0371, 0.0411, 0.0437, 0.0533, 0.0601, 0.0677, 0.0743]
    /// Far too quiet to hear. It keeps a fading room away from numbers so small that some processors take long for them.
    private static let floor: Float = 1e-18

    init(rate: Double, loudness: Double) {
        self.rate = rate
        self.loudness = loudness
        onsetTime = max(1, Int(0.015 * rate))
        func ring(_ seconds: Double) -> Ring { Ring(Int(seconds * rate) + 8) }
        wowLeft = ring(0.004); wowRight = ring(0.004); pipeLeft = ring(0.02); pipeRight = ring(0.02); late = ring(0.045)
        echoLeft = ring(0.5); echoRight = ring(0.5); before = ring(0.05)
        spreadA = ring(0.005); spreadB = ring(0.004); spreadC = ring(0.013); spreadD = ring(0.01)
        walls = .allocate(capacity: 8)
        for i in 0..<8 { (walls + i).initialize(to: ring(EffectChain.wallTimes[i] * 1.6)) }
    }

    private var rings: [Ring] { [wowLeft, wowRight, pipeLeft, pipeRight, late, echoLeft, echoRight, before, spreadA, spreadB, spreadC, spreadD] }

    func free() {
        for ring in rings { ring.free() }
        for i in 0..<8 { walls[i].free() }
        walls.deallocate()
    }

    // MARK: Settings

    mutating func load(_ settings: ChainSettings, _ size: Float) {
        c = settings
        clock = 0
        highPass = c.highPass > 0 ? .highPass(c.highPass, rate) : Biquad()
        lowPass = c.lowPass > 0 ? .lowPass(c.lowPass, rate) : Biquad()
        bell = c.bell > 0 ? .bell(c.bell, c.bellGain, rate) : Biquad()
        shelf = c.shelf > 0 ? .shelf(c.shelf, c.shelfGain, rate) : Biquad()
        attack = Float(1 - exp(-1 / (0.004 * rate)))
        release = Float(1 - exp(-1 / (0.12 * rate)))
        let peak = EffectUnit.peak * loudness
        lift = taken(20 * log10(EffectUnit.peak))
        envelope = Float(peak); squeeze = 1; squeezeStep = 0
        if c.drive > 0 {
            driveIn = Float(c.drive / peak)
            driveOut = Float(peak) / EffectChain.bend(Float(c.drive))
        }
        held = (0, 0); tick = 1
        slow = Wheel(0.63, rate); quick = Wheel(5.7, rate)
        pipeTime = Int(c.pipe * rate); echoTime = Int(c.echo * rate); beforeTime = Int(c.before * rate)
        echoTone = (0, 0); tones = .zero
        softness = Float(1 - exp(-2 * .pi * c.damping / rate))
        echoSoftness = Float(1 - exp(-2 * .pi * 4_196 / rate))
        noise = 0x9E37_79B9_7F4A_7C15; hiss = Float(c.hiss * loudness)
        wowLeft.clear(); wowRight.clear(); pipeLeft.clear(); pipeRight.clear(); late.clear(); echoLeft.clear(); echoRight.clear(); before.clear()
        spreadA.clear(); spreadB.clear(); spreadC.clear(); spreadD.clear()
        for i in 0..<8 {
            walls[i].clear()
            times[i] = Int32(max(8, (EffectChain.wallTimes[i] * c.walls * rate).rounded()))
        }
        self.size = size
        decays = decays(size)
    }

    /// Moves towards another size of the room, a part of the way in each block.
    mutating func turn(size wanted: Float) {
        guard c.room > 0, wanted != size else { return }
        size += (wanted - size) * 0.2
        if abs(wanted - size) < 1e-3 { size = wanted }
        decays = decays(size)
    }

    private func decays(_ size: Float) -> SIMD8<Float> {
        let time = c.decay(size: Double(size)) * rate
        var out = SIMD8<Float>.zero
        for i in 0..<8 { out[i] = Float(pow(10, -3 * Double(times[i]) / time)) }
        return out
    }

    /// How many dB the compressor takes from a level that lies this many dB above the loudness of the take.
    private func taken(_ level: Double) -> Double {
        guard c.ratio > 0 else { return 0 }
        // Six dB wide around the threshold, so that nobody hears where it begins.
        let over = level - c.threshold, knee = over > 3 ? over : over > -3 ? (over + 3) * (over + 3) / 12 : 0
        return knee * (1 - 1 / c.ratio)
    }

    // MARK: Sound

    mutating func run(_ l: UnsafeMutablePointer<Float>, _ r: UnsafeMutablePointer<Float>, _ count: Int,
                      presence: (from: Float, to: Float), amount: (from: Float, to: Float)) {
        let presenceStep = (presence.to - presence.from) / Float(count), amountStep = (amount.to - amount.from) / Float(count)
        for i in 0..<count {
            let isLast = i == count - 1
            let share = isLast ? amount.to : amount.from + amountStep * Float(i + 1)
            let there = isLast ? presence.to : presence.from + presenceStep * Float(i + 1)
            let plain = (l[i], r[i]), dry = c.wow > 0 ? waver(plain.0, plain.1, share) : plain, wet = next(dry.0, dry.1)
            let left = dry.0 + (wet.0 - dry.0) * share, right = dry.1 + (wet.1 - dry.1) * share
            l[i] = plain.0 + (left - plain.0) * there
            r[i] = plain.1 + (right - plain.1) * there
            clock += 1
        }
    }

    /// The tape that runs a little too fast and too slow. All of the voice goes over it: half of it would sound hollow.
    @inline(__always)
    private mutating func waver(_ l: Float, _ r: Float, _ share: Float) -> (Float, Float) {
        slow.turn(); quick.turn()
        wowLeft.write(l * onset, clock); wowRight.write(r * onset, clock)
        let time = Float(c.wow * (1.06 + slow.sine + 0.05 * quick.sine) * rate) * share
        return (wowLeft.read(time, clock), wowRight.read(time, clock))
    }

    @inline(__always)
    private var onset: Float { clock < onsetTime ? Float(clock) / Float(onsetTime) : 1 }

    @inline(__always)
    private mutating func next(_ left: Float, _ right: Float) -> (Float, Float) {
        var l = left, r = right
        let t = clock
        if c.highPass > 0 { highPass.run(&l, &r) }
        if c.lowPass > 0 { lowPass.run(&l, &r) }
        if c.bell > 0 { bell.run(&l, &r) }
        if c.shelf > 0 { shelf.run(&l, &r) }
        if c.ratio > 0 {
            let peak = max(abs(l), abs(r))
            envelope += (peak - envelope) * (peak > envelope ? attack : release)
            if t % 16 == 0 {
                let level = 20 * log10(max(Double(envelope), 1e-6) / loudness)
                squeezeStep = (Float(pow(10, (lift - taken(level)) / 20)) - squeeze) / 16
            }
            squeeze += squeezeStep
            l *= squeeze; r *= squeeze
        }
        if c.drive > 0 {
            l = EffectChain.bend(l * driveIn) * driveOut
            r = EffectChain.bend(r * driveIn) * driveOut
        }
        if c.holdRate > 0 {
            tick += c.holdRate / rate
            if tick >= 1 { tick -= 1; held = (l, r) }
            l = held.0; r = held.1
        }
        if c.pipe > 0 {
            let back = Float(c.pipeFeedback), mix = Float(c.pipeMix)
            let a = l + back * pipeLeft.read(t - pipeTime) + EffectChain.floor, b = r + back * pipeRight.read(t - pipeTime) + EffectChain.floor
            pipeLeft.write(a * onset, t); pipeRight.write(b * onset, t)
            l += mix * (a - l); r += mix * (b - r)
        }
        // What comes from here on is added to the voice and does not replace it.
        let voice = (l + r) * 0.5 * onset + EffectChain.floor
        var addLeft: Float = 0, addRight: Float = 0
        if c.double > 0 {
            slow.turn()
            late.write(voice, t)
            let first = Float((0.017 + 0.0021 * slow.sine) * rate), second = Float((0.026 + 0.0024 * slow.cosine) * rate)
            l += Float(c.double) * late.read(first, t)
            r += Float(c.double) * late.read(second, t)
        }
        if c.echoLevel > 0 {
            // Each repeat changes the side and loses some brightness.
            let back = Float(c.echoFeedback), level = Float(c.echoLevel), a = echoLeft.read(t - echoTime), b = echoRight.read(t - echoTime)
            echoTone.0 += (a - echoTone.0) * echoSoftness
            echoTone.1 += (b - echoTone.1) * echoSoftness
            echoLeft.write(voice + back * echoTone.1, t)
            echoRight.write(back * echoTone.0, t)
            addLeft += level * a
            addRight += level * b
        }
        if c.room > 0 {
            before.write(voice + 0.5 * (addLeft + addRight), t)
            var x = before.read(t - beforeTime)
            x = spreadA.smear(x, t, Int(0.0047 * rate), 0.72)
            x = spreadB.smear(x, t, Int(0.0036 * rate), 0.72)
            x = spreadC.smear(x, t, Int(0.0127 * rate), 0.6)
            x = spreadD.smear(x, t, Int(0.0093 * rate), 0.6)
            var out = SIMD8<Float>.zero
            for i in 0..<8 { out[i] = walls[i].read(t - Int(times[i])) }
            tones += (out - tones) * softness
            // Every wall answers to all others, and only the decay takes energy away.
            let kept = tones * decays, mirror = kept.sum() * 0.25
            for i in 0..<8 { walls[i].write(kept[i] - mirror + (i % 2 == 0 ? x : -x), t) }
            addLeft += Float(c.room) * (out[0] - out[2] + out[4] - out[6])
            addRight += Float(c.room) * (out[1] - out[3] + out[5] - out[7])
        }
        if c.hiss > 0 {
            noise ^= noise << 13; noise ^= noise >> 7; noise ^= noise << 17
            let v = Float(Int32(truncatingIfNeeded: noise)) / 2_147_483_648 * hiss
            addLeft += v; addRight -= v
        }
        let gain = Float(c.gain)
        return ((l + addLeft) * gain, (r + addRight) * gain)
    }

    /// Straight at first, then a ceiling at 1, like tape and tubes.
    @inline(__always)
    private static func bend(_ x: Float) -> Float {
        let v = min(3, max(-3, x)), s = v * v
        return v * (27 + s) / (27 + 9 * s)
    }
}

/// The last moments of a sound.
private struct Ring {
    private let memory: UnsafeMutablePointer<Float>
    private let mask: Int

    init(_ frames: Int) {
        var size = 8
        while size < frames { size *= 2 }
        memory = .allocate(capacity: size)
        memory.initialize(repeating: 0, count: size)
        mask = size - 1
    }

    func free() { memory.deallocate() }
    func clear() { memory.update(repeating: 0, count: mask + 1) }

    @inline(__always) func write(_ v: Float, _ t: Int) { memory[t & mask] = v }
    /// Times before the start fall on places that `clear` has emptied.
    @inline(__always) func read(_ t: Int) -> Float { memory[t & mask] }

    /// `delay` frames ago, also between two frames.
    @inline(__always) func read(_ delay: Float, _ t: Int) -> Float {
        let whole = Int(delay), part = delay - Float(whole), a = memory[(t - whole) & mask], b = memory[(t - whole - 1) & mask]
        return a + (b - a) * part
    }

    /// Spreads a click over time without changing the colour.
    @inline(__always) func smear(_ x: Float, _ t: Int, _ time: Int, _ g: Float) -> Float {
        let old = memory[(t - time) & mask], v = x + g * old
        memory[t & mask] = v
        return old - g * v
    }
}

/// A slow, even turning, for sounds that waver.
private struct Wheel {
    private(set) var sine = 0.0, cosine = 1.0
    private var a = 1.0, b = 0.0

    init() {}
    init(_ turnsPerSecond: Double, _ rate: Double) {
        let step = 2 * Double.pi * turnsPerSecond / rate
        a = cos(step); b = sin(step)
    }

    @inline(__always) mutating func turn() { (sine, cosine) = (sine * a + cosine * b, cosine * a - sine * b) }
}

/// A filter of second order for two channels, after Robert Bristow-Johnson's cookbook.
struct Biquad {
    private var b0 = 1.0, b1 = 0.0, b2 = 0.0, a1 = 0.0, a2 = 0.0
    private var l1 = 0.0, l2 = 0.0, r1 = 0.0, r2 = 0.0

    init() {}
    private init(_ b0: Double, _ b1: Double, _ b2: Double, _ a0: Double, _ a1: Double, _ a2: Double) {
        self.b0 = b0 / a0; self.b1 = b1 / a0; self.b2 = b2 / a0; self.a1 = a1 / a0; self.a2 = a2 / a0
    }

    private static func turn(_ hz: Double, _ rate: Double, q: Double) -> (c: Double, a: Double) {
        let w = 2 * Double.pi * min(hz, 0.45 * rate) / rate
        return (cos(w), sin(w) / (2 * q))
    }

    static func highPass(_ hz: Double, _ rate: Double) -> Biquad {
        let (c, a) = turn(hz, rate, q: 0.7071), b = (1 + c) / 2
        return Biquad(b, -2 * b, b, 1 + a, -2 * c, 1 - a)
    }

    static func lowPass(_ hz: Double, _ rate: Double) -> Biquad {
        let (c, a) = turn(hz, rate, q: 0.7071), b = (1 - c) / 2
        return Biquad(b, 2 * b, b, 1 + a, -2 * c, 1 - a)
    }

    static func bell(_ hz: Double, _ gain: Double, _ rate: Double) -> Biquad {
        let (c, a) = turn(hz, rate, q: 0.9), g = pow(10, gain / 40)
        return Biquad(1 + a * g, -2 * c, 1 - a * g, 1 + a / g, -2 * c, 1 - a / g)
    }

    /// Lifts or lowers everything above `hz`.
    static func shelf(_ hz: Double, _ gain: Double, _ rate: Double) -> Biquad {
        let (c, a) = turn(hz, rate, q: 0.7071), g = pow(10, gain / 40), s = 2 * g.squareRoot() * a, up = g + 1, down = g - 1
        let b0 = g * (up + down * c + s), b1 = -2 * g * (down + up * c), b2 = g * (up + down * c - s)
        return Biquad(b0, b1, b2, up - down * c + s, 2 * (down - up * c), up - down * c - s)
    }

    @inline(__always) mutating func run(_ l: inout Float, _ r: inout Float) {
        let x = Double(l), y = Double(r), u = b0 * x + l1, v = b0 * y + r1
        l1 = b1 * x - a1 * u + l2; l2 = b2 * x - a2 * u
        r1 = b1 * y - a1 * v + r2; r2 = b2 * y - a2 * v
        l = Float(u); r = Float(v)
    }
}
