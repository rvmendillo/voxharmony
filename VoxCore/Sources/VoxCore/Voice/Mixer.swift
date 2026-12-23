import Foundation

/// Level, place and switches of one voice, as the singer sets them.
public struct Strip: Codable, Hashable, Sendable {
    /// Linear gain. 1 leaves the sound as it is.
    public var level: Double
    /// -1 is left, 1 is right.
    public var pan: Double
    public var isMuted: Bool
    public var isSoloed: Bool

    public static let loudest = 1.5

    public init(level: Double, pan: Double = 0, isMuted: Bool = false, isSoloed: Bool = false) {
        self.level = level; self.pan = pan; self.isMuted = isMuted; self.isSoloed = isSoloed
    }

    /// The lead before anything is changed, as in 0.3.0.
    public static let lead = Strip(level: 0.88)

    /// Gains for left and right. Equally loud in every place, and untouched in the middle.
    var gains: (left: Double, right: Double) {
        let place = min(1, max(-1, pan)), angle = (place + 1) * Double.pi / 4
        let gain = min(Strip.loudest, max(0, level)) * 2.0.squareRoot()
        return (gain * cos(angle), gain * sin(angle))
    }
}

/// Everything the screen can change while music plays. Only numbers, so the audio thread can copy it without waiting (AD-6).
public struct MixControls: Equatable, Sendable {
    public static let channels = 16
    var left = SIMD16<Float>(repeating: 0)
    var right = SIMD16<Float>(repeating: 0)
    /// The effect of each group: its place among the presets from 1 on, how much of it, and how large its room is.
    var effect = SIMD16<Int32>(repeating: 0)
    var amount = SIMD16<Float>(repeating: 0)
    var size = SIMD16<Float>(repeating: 0)
    /// Seconds that ring on after the end.
    private(set) var tail = 0.0

    /// The first strip belongs to the lead, the others to the voices in their order. The first effect belongs to the lead,
    /// the second to all harmony voices together.
    public init(_ strips: [Strip], effects: [EffectChoice?] = []) {
        let isAnySoloed = strips.contains { $0.isSoloed }
        for (i, strip) in strips.prefix(MixControls.channels).enumerated() where !strip.isMuted && (strip.isSoloed || !isAnySoloed) {
            let gains = strip.gains
            left[i] = Float(gains.left)
            right[i] = Float(gains.right)
        }
        for (i, choice) in effects.prefix(2).enumerated() {
            // Nobody sings into the effect: it must not hiss or ring on alone.
            guard i == 0 ? isAudible(0) : (1..<MixControls.channels).contains(where: isAudible) else { continue }
            guard let choice, let at = EffectPreset.all.firstIndex(where: { $0.id == choice.id }), choice.amount > 0 else { continue }
            effect[i] = Int32(at + 1)
            amount[i] = Float(min(1, choice.amount))
            size[i] = Float(min(1, max(0, choice.size)))
            tail = max(tail, EffectPreset.all[at].chain.tail(size: choice.size))
        }
    }

    /// False for a channel that is muted, turned down, or silenced by the solo of another.
    public func isAudible(_ channel: Int) -> Bool { left[channel] > 0 || right[channel] > 0 }
}

/// Mixes the lead with its voices. The preview pulls blocks from it while it plays, and the export pulls the same blocks
/// from its own copy (INV-5, AD-6).
///
/// Only one thread at a time may call `render`. `copy` and `stem` read what never changes and are safe anywhere.
public final class Mixer: PlayableSound, @unchecked Sendable {
    public let sampleRate: Double
    public let frameCount: Int
    private let leadLeft: [Float], leadRight: [Float]
    private let voices: [[Float]]

    // Used by whoever pulls the sound. Nothing here is allocated after `init`.
    private static let block = 64
    private let limiter: Limiter
    private let blockLeft: UnsafeMutablePointer<Float>, blockRight: UnsafeMutablePointer<Float>
    private let groupLeft: UnsafeMutablePointer<Float>, groupRight: UnsafeMutablePointer<Float>
    /// One effect for the lead and one for the harmonies.
    private let leadUnit: EffectUnit, voiceUnit: EffectUnit
    private var gainLeft = SIMD16<Float>(repeating: 0), gainRight = SIMD16<Float>(repeating: 0)
    /// The frame that a caller gets next when it goes on without a jump.
    private var expected = -1

    /// Of the lead. The effects measure their levels from it.
    private let loudness: Double

    /// Stems have the sample rate and the length of the lead.
    public convenience init(lead: AudioSamples, voices: [[Float]] = []) {
        self.init(lead, voices, loudness: Loudness.of(lead.voice(), sampleRate: lead.sampleRate))
    }

    private init(_ lead: AudioSamples, _ voices: [[Float]], loudness: Double) {
        let stereo = lead.stereo()
        self.loudness = loudness
        sampleRate = lead.sampleRate
        frameCount = lead.frameCount
        leadLeft = stereo.channels[0]
        leadRight = stereo.channels[1]
        self.voices = Array(voices.prefix(MixControls.channels - 1))
        limiter = Limiter(sampleRate: lead.sampleRate)
        blockLeft = .allocate(capacity: Mixer.block)
        blockRight = .allocate(capacity: Mixer.block)
        groupLeft = .allocate(capacity: Mixer.block)
        groupRight = .allocate(capacity: Mixer.block)
        leadUnit = EffectUnit(sampleRate: lead.sampleRate, loudness: loudness)
        voiceUnit = EffectUnit(sampleRate: lead.sampleRate, loudness: loudness)
    }

    deinit { blockLeft.deallocate(); blockRight.deallocate(); groupLeft.deallocate(); groupRight.deallocate() }

    /// The lead and its voices.
    public var channelCount: Int { voices.count + 1 }

    public func end(_ controls: MixControls) -> Int { frameCount + Int(controls.tail * sampleRate) }

    /// A second mixer of the same sound, so that an export does not disturb the preview.
    public func copy() -> Mixer { Mixer(AudioSamples(sampleRate: sampleRate, channels: [leadLeft, leadRight]), voices, loudness: loudness) }

    public func render(from frame: Int, count: Int, controls: MixControls, left: UnsafeMutablePointer<Float>, right: UnsafeMutablePointer<Float>) {
        let ahead = limiter.reach - 1
        if frame != expected {
            limiter.reset()
            gainLeft = controls.left
            gainRight = controls.right
            leadUnit.reset(Int(controls.effect[0]), controls.amount[0], controls.size[0])
            voiceUnit.reset(Int(controls.effect[1]), controls.amount[1], controls.size[1])
            var fed = 0
            while fed < ahead {
                let n = min(Mixer.block, ahead - fed)
                mix(from: frame + fed, count: n, controls, blockLeft, blockRight)
                limiter.run(blockLeft, blockRight, count: n)
                fed += n
            }
        }
        var done = 0
        while done < count {
            let n = min(Mixer.block, count - done)
            mix(from: frame + done + ahead, count: n, controls, blockLeft, blockRight)
            limiter.run(blockLeft, blockRight, count: n)
            (left + done).update(from: blockLeft, count: n)
            (right + done).update(from: blockRight, count: n)
            done += n
        }
        expected = frame + count
    }

    /// The sum of all channels with their effects, before the limiter. Past the end only the effects ring on.
    ///
    /// The lead goes through its effect first and then through its strip, so that its level never changes how the effect
    /// works. The harmonies share one effect, so each goes through its strip first (AD-12).
    private func mix(from frame: Int, count: Int, _ controls: MixControls, _ l: UnsafeMutablePointer<Float>, _ r: UnsafeMutablePointer<Float>) {
        for k in 0..<count { l[k] = 0; r[k] = 0 }
        let n = max(0, min(count, frameCount - frame))
        // Gains move a part of the way in each block, and in a straight line within it. That is quick and does not click.
        let toLeft = Mixer.step(gainLeft, controls.left), toRight = Mixer.step(gainRight, controls.right)
        let effect = Int(controls.effect[0])
        if leadUnit.isIdle(effect) {
            Mixer.add(leadLeft, frame, n, gainLeft[0], toLeft[0], count, l)
            Mixer.add(leadRight, frame, n, gainRight[0], toRight[0], count, r)
        } else {
            Mixer.add(leadLeft, frame, n, 1, 1, count, l)
            Mixer.add(leadRight, frame, n, 1, 1, count, r)
            leadUnit.run(l, r, count: count, effect: effect, amount: controls.amount[0], size: controls.size[0])
            Mixer.scale(l, gainLeft[0], toLeft[0], count)
            Mixer.scale(r, gainRight[0], toRight[0], count)
        }
        let shared = Int(controls.effect[1])
        // Without an effect the voices go straight into the sum.
        let isPlain = voiceUnit.isIdle(shared), vl = isPlain ? l : groupLeft, vr = isPlain ? r : groupRight
        if !isPlain { for k in 0..<count { vl[k] = 0; vr[k] = 0 } }
        for (i, voice) in voices.enumerated() {
            Mixer.add(voice, frame, n, gainLeft[i + 1], toLeft[i + 1], count, vl)
            Mixer.add(voice, frame, n, gainRight[i + 1], toRight[i + 1], count, vr)
        }
        if !isPlain {
            voiceUnit.run(vl, vr, count: count, effect: shared, amount: controls.amount[1], size: controls.size[1])
            for k in 0..<count { l[k] += vl[k]; r[k] += vr[k] }
        }
        gainLeft = toLeft
        gainRight = toRight
    }

    private static func step(_ now: SIMD16<Float>, _ goal: SIMD16<Float>) -> SIMD16<Float> {
        let way: SIMD16<Float> = goal - now, next: SIMD16<Float> = now + way * 0.15
        let squares: SIMD16<Float> = way * way, near = SIMD16<Float>(repeating: 1e-10)
        // Close enough: arrive, so that a steady mix is exactly the same in blocks of any size.
        return next.replacing(with: goal, where: squares .< near)
    }

    @inline(__always)
    private static func add(_ x: [Float], _ frame: Int, _ n: Int, _ from: Float, _ to: Float, _ count: Int, _ out: UnsafeMutablePointer<Float>) {
        guard n > 0, from != 0 || to != 0 else { return }
        x.withUnsafeBufferPointer { p in
            let p = p.baseAddress! + frame
            if from == to {
                for k in 0..<n { out[k] += p[k] * from }
            } else {
                let slope = (to - from) / Float(count)
                for k in 0..<n { out[k] += p[k] * (from + slope * Float(k + 1)) }
            }
        }
    }
}

extension Mixer {
    @inline(__always)
    private static func scale(_ x: UnsafeMutablePointer<Float>, _ from: Float, _ to: Float, _ count: Int) {
        let slope = (to - from) / Float(count)
        for k in 0..<count { x[k] *= from == to ? to : from + slope * Float(k + 1) }
    }

    /// The whole mix, for an export. Calls `write` with one block after the other.
    public func render(_ controls: MixControls, blockSize: Int = 4_096, write: (AudioSamples) throws -> Void) rethrows {
        var from = 0
        let end = end(controls)
        while from < end {
            let n = min(blockSize, end - from)
            var block = AudioSamples(sampleRate: sampleRate, channelCount: 2, frames: n)
            var left = block.channels[0], right = block.channels[1]
            left.withUnsafeMutableBufferPointer { l in
                right.withUnsafeMutableBufferPointer { r in render(from: from, count: n, controls: controls, left: l.baseAddress!, right: r.baseAddress!) }
            }
            block.channels = [left, right]
            try write(block)
            from += n
        }
    }

    /// One channel with its level and place, but without its effect, so that another program can add its own. 0 is the lead.
    /// When no effect is on, all stems together are the mix before the limiter.
    /// A channel that the mixer does not have is silent.
    public func stem(_ channel: Int, _ controls: MixControls) -> AudioSamples {
        guard (0..<channelCount).contains(channel) else { return AudioSamples(sampleRate: sampleRate, channelCount: 2, frames: frameCount) }
        let gainLeft = controls.left[channel], gainRight = controls.right[channel]
        let left = channel == 0 ? leadLeft : voices[channel - 1], right = channel == 0 ? leadRight : voices[channel - 1]
        return AudioSamples(sampleRate: sampleRate, channels: [left.map { $0 * gainLeft }, right.map { $0 * gainRight }])
    }
}
