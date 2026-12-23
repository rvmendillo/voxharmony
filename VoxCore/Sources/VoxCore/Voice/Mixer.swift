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
    /// The added tracks, each with an effect of its own.
    var trackLeft = SIMD16<Float>(repeating: 0)
    var trackRight = SIMD16<Float>(repeating: 0)
    var trackEffect = SIMD16<Int32>(repeating: 0)
    var trackAmount = SIMD16<Float>(repeating: 0)
    var trackSize = SIMD16<Float>(repeating: 0)
    /// Frames that play again and again. Empty for none.
    public private(set) var loop: Range<Int> = 0..<0

    /// The first strip belongs to the lead, the others to the voices in their order. The first effect belongs to the lead,
    /// the second to all harmony voices together.
    public init(_ strips: [Strip], effects: [EffectChoice?] = [], tracks: [Track] = []) {
        let isAnySoloed = strips.contains { $0.isSoloed } || tracks.contains { $0.strip.isSoloed }
        for (i, track) in tracks.prefix(MixControls.channels).enumerated() where !track.strip.isMuted && (track.strip.isSoloed || !isAnySoloed) {
            let gains = track.strip.gains
            trackLeft[i] = Float(gains.left)
            trackRight[i] = Float(gains.right)
            guard gains.left + gains.right > 0, let choice = track.effect, let at = EffectPreset.all.firstIndex(where: { $0.id == choice.id }), choice.amount > 0 else { continue }
            trackEffect[i] = Int32(at + 1)
            trackAmount[i] = Float(min(1, choice.amount))
            trackSize[i] = Float(min(1, max(0, choice.size)))
            tail = max(tail, EffectPreset.all[at].chain.tail(size: choice.size))
        }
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

    /// The same with a part that repeats. A part of less than a tenth of a second would only buzz.
    public func looping(_ range: LoopRange?, sampleRate: Double) -> MixControls {
        var out = self
        guard let range, range.isOn, range.end - range.start > 0.1 else { out.loop = 0..<0; return out }
        out.loop = Int((range.start * sampleRate).rounded())..<Int((range.end * sampleRate).rounded())
        return out
    }

    public func isTrackAudible(_ track: Int) -> Bool { trackLeft[track] > 0 || trackRight[track] > 0 }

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
    private let tracks: [TrackSound]
    private let trackUnits: [EffectUnit]
    private var trackGainLeft = SIMD16<Float>(repeating: 0), trackGainRight = SIMD16<Float>(repeating: 0)
    /// Frames of the lead and its voices. The song can be longer.
    private let leadCount: Int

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
    public convenience init(lead: AudioSamples, voices: [[Float]] = [], tracks: [TrackSound] = []) {
        self.init(lead, voices, tracks, loudness: Loudness.of(lead.voice(), sampleRate: lead.sampleRate))
    }

    private init(_ lead: AudioSamples, _ voices: [[Float]], _ tracks: [TrackSound], loudness: Double) {
        let stereo = lead.stereo()
        self.loudness = loudness
        sampleRate = lead.sampleRate
        leadCount = lead.frameCount
        self.tracks = Array(tracks.prefix(Track.most))
        frameCount = max(lead.frameCount, self.tracks.map(\.end).max() ?? 0)
        trackUnits = self.tracks.map { _ in EffectUnit(sampleRate: lead.sampleRate, loudness: loudness) }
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
    public func copy() -> Mixer { Mixer(AudioSamples(sampleRate: sampleRate, channels: [leadLeft, leadRight]), voices, tracks, loudness: loudness) }

    /// The same lead and voices with other tracks. Nothing is copied.
    public func with(_ tracks: [TrackSound]) -> Mixer {
        Mixer(AudioSamples(sampleRate: sampleRate, channels: [leadLeft, leadRight]), voices, tracks, loudness: loudness)
    }

    public func render(from frame: Int, count: Int, controls: MixControls, left: UnsafeMutablePointer<Float>, right: UnsafeMutablePointer<Float>) {
        let ahead = limiter.reach - 1, loop = controls.loop
        // At the end of a loop the sound goes on without a new start, so that rooms ring over the seam.
        let isSeam = !loop.isEmpty && frame == loop.lowerBound && expected == loop.upperBound
        if frame != expected, !isSeam {
            limiter.reset()
            gainLeft = controls.left
            gainRight = controls.right
            leadUnit.reset(Int(controls.effect[0]), controls.amount[0], controls.size[0])
            voiceUnit.reset(Int(controls.effect[1]), controls.amount[1], controls.size[1])
            trackGainLeft = controls.trackLeft
            trackGainRight = controls.trackRight
            for (i, unit) in trackUnits.enumerated() { unit.reset(Int(controls.trackEffect[i]), controls.trackAmount[i], controls.trackSize[i]) }
            var fed = 0
            while fed < ahead {
                let n = min(Mixer.block, ahead - fed)
                feed(frame, fed, n, controls)
                limiter.run(blockLeft, blockRight, count: n)
                fed += n
            }
        }
        var done = 0
        while done < count {
            let n = min(Mixer.block, count - done)
            feed(frame, done + ahead, n, controls)
            limiter.run(blockLeft, blockRight, count: n)
            (left + done).update(from: blockLeft, count: n)
            (right + done).update(from: blockRight, count: n)
            done += n
        }
        expected = frame + count
    }

    /// Mixes the frames that lie `ahead` of `frame`. Inside a loop, the ones after its end are those of its start.
    private func feed(_ frame: Int, _ ahead: Int, _ count: Int, _ controls: MixControls) {
        let loop = controls.loop
        var done = 0
        while done < count {
            var at = frame + ahead + done, n = count - done
            if !loop.isEmpty, frame < loop.upperBound {
                if at >= loop.upperBound { at = loop.lowerBound + (at - loop.upperBound) % loop.count }
                n = min(n, loop.upperBound - at)
            }
            mix(from: at, count: n, controls, blockLeft + done, blockRight + done)
            done += n
        }
    }

    /// The sum of all channels with their effects, before the limiter. Past the end only the effects ring on.
    ///
    /// The lead goes through its effect first and then through its strip, so that its level never changes how the effect
    /// works. The harmonies share one effect, so each goes through its strip first (AD-12).
    private func mix(from frame: Int, count: Int, _ controls: MixControls, _ l: UnsafeMutablePointer<Float>, _ r: UnsafeMutablePointer<Float>) {
        for k in 0..<count { l[k] = 0; r[k] = 0 }
        let n = max(0, min(count, leadCount - frame))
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
        guard !tracks.isEmpty else { return }
        let trackToLeft = Mixer.step(trackGainLeft, controls.trackLeft), trackToRight = Mixer.step(trackGainRight, controls.trackRight)
        for (i, track) in tracks.enumerated() {
            let wanted = Int(controls.trackEffect[i]), unit = trackUnits[i]
            if unit.isIdle(wanted) {
                Mixer.add(track.left, track, frame, trackGainLeft[i], trackToLeft[i], count, l)
                Mixer.add(track.right ?? track.left, track, frame, trackGainRight[i], trackToRight[i], count, r)
            } else {
                for k in 0..<count { groupLeft[k] = 0; groupRight[k] = 0 }
                Mixer.add(track.left, track, frame, 1, 1, count, groupLeft)
                Mixer.add(track.right ?? track.left, track, frame, 1, 1, count, groupRight)
                unit.run(groupLeft, groupRight, count: count, effect: wanted, amount: controls.trackAmount[i], size: controls.trackSize[i])
                Mixer.scale(groupLeft, trackGainLeft[i], trackToLeft[i], count)
                Mixer.scale(groupRight, trackGainRight[i], trackToRight[i], count)
                for k in 0..<count { l[k] += groupLeft[k]; r[k] += groupRight[k] }
            }
        }
        trackGainLeft = trackToLeft
        trackGainRight = trackToRight
    }

    @inline(__always)
    private static func add(_ x: [Int16], _ track: TrackSound, _ frame: Int, _ from: Float, _ to: Float, _ count: Int, _ out: UnsafeMutablePointer<Float>) {
        guard from != 0 || to != 0 else { return }
        let a = max(0, track.first - frame), b = min(count, track.end - frame)
        guard a < b else { return }
        let slope = (to - from) / Float(count)
        x.withUnsafeBufferPointer { p in
            let p = p.baseAddress! + (frame - track.first)
            if from == to {
                let gain = from * track.scale
                for k in a..<b { out[k] += Float(p[k]) * gain }
            } else {
                for k in a..<b { out[k] += Float(p[k]) * track.scale * (from + slope * Float(k + 1)) }
            }
        }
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
        // A loop is for listening. An export goes from start to end.
        let controls = controls.looping(nil, sampleRate: sampleRate)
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
        let silence = [Float](repeating: 0, count: frameCount - leadCount)
        let gainLeft = controls.left[channel], gainRight = controls.right[channel]
        let left = channel == 0 ? leadLeft : voices[channel - 1], right = channel == 0 ? leadRight : voices[channel - 1]
        return AudioSamples(sampleRate: sampleRate, channels: [left.map { $0 * gainLeft } + silence, right.map { $0 * gainRight } + silence])
    }

    public var trackCount: Int { tracks.count }

    /// An added track with its level and place, but without its effect.
    public func trackStem(_ i: Int, _ controls: MixControls) -> AudioSamples {
        guard tracks.indices.contains(i) else { return AudioSamples(sampleRate: sampleRate, channelCount: 2, frames: frameCount) }
        let track = tracks[i], gainLeft = controls.trackLeft[i], gainRight = controls.trackRight[i]
        return AudioSamples(sampleRate: sampleRate, channels: [track.floats(track.left, frames: frameCount).map { $0 * gainLeft },
                                                                track.floats(track.right ?? track.left, frames: frameCount).map { $0 * gainRight }])
    }

    /// One harmony voice as it was made, without level and place.
    public func voice(_ i: Int) -> [Float] { voices.indices.contains(i) ? voices[i] : [] }
}
