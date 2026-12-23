import XCTest
@testable import VoxCore
import VoxDemo

final class EffectTests: XCTestCase {
    private let rate = 44_100.0, plain = [Strip.lead, Strip(level: 0.5, pan: 0.4), Strip(level: 0.5, pan: -0.4)]
    /// Two notes with a pause, long enough for every effect to settle.
    private static let voice = SyntheticVoice().sing([.init(midi: 60, start: 0.1, duration: 0.8, vowel: .a), .init(midi: 64, start: 1, duration: 0.8, vowel: .e)]).audio
    private var voice: [Float] { EffectTests.voice.channels[0] }

    private func mixer(_ scale: Float = 1) -> Mixer {
        let x = voice.map { $0 * scale }
        return Mixer(lead: AudioSamples(sampleRate: rate, channels: [x]), voices: [x, x])
    }

    private func pull(_ mixer: Mixer, _ controls: MixControls, from: Int = 0, _ count: Int, block: Int = 512) -> [[Float]] {
        var l = [Float](repeating: 0, count: count), r = l, at = 0
        while at < count {
            let n = min(block, count - at)
            l.withUnsafeMutableBufferPointer { l in
                r.withUnsafeMutableBufferPointer { r in
                    mixer.render(from: from + at, count: n, controls: controls, left: l.baseAddress! + at, right: r.baseAddress! + at)
                }
            }
            at += n
        }
        return [l, r]
    }

    private func decibels(_ x: [Float]) -> Double { 20 * log10(Loudness.of(x, sampleRate: rate)) }

    /// E07-REQ-07, INV-8.
    func testEveryPresetChangesTheVoiceAndKeepsItsLevel() {
        XCTAssertGreaterThanOrEqual(EffectPreset.all.count, 10)
        XCTAssertEqual(Set(EffectPreset.all.map(\.id)).count, EffectPreset.all.count)
        let mixer = mixer(), n = voice.count, before = pull(mixer, MixControls(plain), n)
        for preset in EffectPreset.all {
            for amount in [preset.usual, 1] {
                let choice = EffectChoice(id: preset.id, amount: amount, size: amount == 1 ? 1 : 0.5)
                for effects in [[choice, nil], [nil, choice], [choice, choice]] {
                    let after = pull(mixer, MixControls(plain, effects: effects), n)
                    XCTAssertGreaterThan(largestGap(before[0], after[0]), 0.01, preset.id)
                    XCTAssertLessThan(abs(decibels(after[0]) - decibels(before[0])), 6, preset.id)
                    XCTAssertTrue(after.joined().allSatisfy(\.isFinite), preset.id)
                }
            }
            let loud = [Strip](repeating: Strip(level: Strip.loudest), count: 3), all = EffectChoice(id: preset.id, amount: 1, size: 1)
            let peak = pull(mixer, MixControls(loud, effects: [all, all]), n).joined().map(abs).max()!
            XCTAssertLessThanOrEqual(peak, Float(pow(10, -1.0 / 20)) + 1e-6, preset.id)
        }
    }

    /// E07-REQ-10.
    func testOffLeavesTheVoicesAlone() {
        let mixer = mixer(), n = 40_000, before = pull(mixer, MixControls(plain), n)
        for effects in [[nil, nil], [EffectChoice(id: "great-hall", amount: 0), nil], [EffectChoice(id: "no such effect"), EffectChoice(id: "")]] {
            XCTAssertEqual(pull(mixer, MixControls(plain, effects: effects), n), before)
        }
        // On for a while, then off: 50 ms later nothing of it is left. Quiet enough for the limiter to stay out of it.
        let quiet = self.mixer(0.2), choice = EffectChoice(id: "dream"), never = pull(quiet, MixControls(plain), n)
        let on = pull(quiet, MixControls(plain, effects: [choice, choice]), 10_000)
        let off = pull(quiet, MixControls(plain), from: 10_000, 30_000), late = Int(0.05 * rate)
        XCTAssertGreaterThan(largestGap(on[0], never[0]), 0.01)
        XCTAssertEqual([Float](off[0][late...]), [Float](never[0][(10_000 + late)...]))
    }

    /// E07-REQ-08: a tenth of a second after a change, the sound is as if it had always been so.
    func testAmountAndSizeActAtOnce() {
        func controls(_ id: String, _ amount: Double, _ size: Double = 0.5) -> MixControls { MixControls(plain, effects: [EffectChoice(id: id, amount: amount, size: size), nil]) }
        let from = 20_000, wait = Int(0.1 * rate)
        for id in ["studio-room", "old-radio", "double-take"] {
            let mixer = mixer(), always = pull(mixer, controls(id, 0.9), 40_000)[0]
            let first = pull(mixer, controls(id, 0.2), from)[0], then = pull(mixer, controls(id, 0.9), from: from, 40_000 - from)[0]
            XCTAssertGreaterThan(largestGap(first, always), 0.01, id)
            XCTAssertLessThan(largestGap([Float](then[wait...]), [Float](always[(from + wait)...])), 1e-3, id)
        }
        // The room has its new size when the voice ends, and rings that long.
        func fall(_ from: Double, _ to: Double) -> Double {
            let mixer = mixer(), end = voice.count, before = end - wait
            _ = pull(mixer, controls("great-hall", 1, from), before)
            let rest = pull(mixer, controls("great-hall", 1, to), from: before, end - before + 40_000)[0]
            return decay([Float](rest[(end - before + 4_000)...]))
        }
        XCTAssertEqual(fall(0, 0.6), fall(0.6, 0.6), accuracy: 0.15 * fall(0.6, 0.6))
        XCTAssertGreaterThan(fall(0, 0.6), 2 * fall(0, 0))
    }

    /// Seconds in which a sound that fades evenly loses 60 dB.
    private func decay(_ x: [Float]) -> Double {
        // Energy that is still to come, after Schroeder.
        var left = [Double](repeating: 0, count: x.count + 1)
        for i in x.indices.reversed() { left[i] = left[i + 1] + Double(x[i] * x[i]) }
        func time(_ db: Double) -> Double { Double(left.firstIndex { $0 < left[0] * pow(10, db / 10) } ?? x.count) / rate }
        return (time(-20) - time(-3)) * 60 / 17
    }

    /// E07-REQ-11: from any effect to any other, and after a jump, there is no click. Echoes bring one back much later, so
    /// this listens for half a second.
    func testEffectsCrossOverWithoutAClick() {
        let tone = sine(220, level: 0.3, count: 90_000), at = 30_011, over = Int(0.5 * rate)
        func controls(_ id: String?) -> MixControls { MixControls([.init(level: 1)], effects: [id.map { EffectChoice(id: $0, amount: 1) }]) }
        let ids = EffectPreset.all.map { Optional($0.id) } + [nil]
        for (i, from) in ids.enumerated() {
            for to in [ids[(i + 1) % ids.count], nil] where from != to {
                let mixer = Mixer(lead: AudioSamples(sampleRate: rate, channels: [tone]))
                let before = pull(mixer, controls(from), at)[0], after = pull(mixer, controls(to), from: at, 90_000 - at)[0]
                let steady = max(sharpestCorner(before[10_000...]), sharpestCorner(after[over...]))
                let change = before.suffix(3) + after.prefix(over)
                XCTAssertLessThan(sharpestCorner(change), 1.25 * steady + 0.002, "\(from ?? "off") to \(to ?? "off")")
            }
            // A jump starts the effect in the middle of the tone. The first 5 ms are faded in by the player.
            let mixer = Mixer(lead: AudioSamples(sampleRate: rate, channels: [tone])), jumped = pull(mixer, controls(from), from: at, 90_000 - at)[0]
            XCTAssertLessThan(sharpestCorner(jumped[221..<over]), 1.25 * sharpestCorner(jumped[over...]) + 0.002, "a jump with \(from ?? "off")")
        }
    }

    /// A recording that is 20 dB quieter gets the same sound, 20 dB quieter.
    func testQuietTakesSoundTheSame() {
        let loud = mixer(0.5), quiet = mixer(0.05), n = voice.count
        for preset in EffectPreset.all {
            let controls = MixControls(plain, effects: [EffectChoice(id: preset.id), EffectChoice(id: preset.id)])
            let a = pull(loud, controls, n)[0], b = pull(quiet, controls, n)[0].map { $0 * 10 }
            XCTAssertLessThan(largestGap(a, b), 2e-3, preset.id)
        }
    }

    /// The fader of the lead makes it softer, whatever its effect does.
    func testTheLeadFaderStaysAFader() {
        for id in ["even-level", "old-radio", "great-hall"] {
            let mixer = mixer(0.4), effects: [EffectChoice?] = [EffectChoice(id: id, amount: 1)]
            let full = pull(mixer, MixControls([.init(level: 1)], effects: effects), 60_000)[0]
            let half = pull(mixer, MixControls([.init(level: 0.5)], effects: effects), 60_000)[0].map { $0 * 2 }
            XCTAssertLessThan(largestGap(full, half), 1e-5, id)
            let muted = pull(mixer, MixControls([Strip(level: 1, isMuted: true)], effects: effects), 60_000)[0]
            XCTAssertEqual(muted.map(abs).max()!, 0, id)
        }
    }

    func testRoomsRingAsLongAsTheirSizeSays() {
        // A short burst of noise in the middle of the voice's range.
        var random = SeededRandom(seed: 5), burst = [Float](repeating: 0, count: Int(6 * rate)), low: Float = 0
        for i in 100..<2_000 { low += (Float.random(in: -1...1, using: &random) - low) * 0.12; burst[i] = low }
        for preset in EffectPreset.all where preset.hasSize && preset.chain.echoLevel == 0 {
            for size in [0.0, 0.5, 1] {
                let mixer = Mixer(lead: AudioSamples(sampleRate: rate, channels: [burst]))
                let x = pull(mixer, MixControls([.init(level: 0.3)], effects: [EffectChoice(id: preset.id, amount: 1, size: size)]), burst.count)[0]
                let wanted = preset.chain.decay(size: size)
                // Hiss never fades, so tapes are measured by ear.
                guard preset.chain.hiss == 0 else { continue }
                XCTAssertEqual(decay([Float](x[8_000...])), wanted, accuracy: 0.35 * wanted, "\(preset.id) \(size)")
            }
        }
    }

    /// The room is still heard when the singing is over, in the preview and in the export.
    func testTheMixRingsOnAfterTheEnd() {
        let mixer = mixer(), hall = MixControls(plain, effects: [nil, EffectChoice(id: "great-hall")]), n = voice.count
        XCTAssertEqual(mixer.end(MixControls(plain)), n)
        XCTAssertEqual(mixer.end(hall), n + Int(2.4 * rate))
        var out: [Float] = []
        mixer.render(hall) { out += $0.channels[0] }
        XCTAssertEqual(out.count, mixer.end(hall))
        func level(_ from: Int) -> Float { out[from..<(from + 4_410)].map(abs).max()! }
        XCTAssertGreaterThan(level(n + 2_000), 0.003)
        XCTAssertLessThan(level(out.count - 4_410), 0.002, "it has faded before it is cut")
        // The preview gives the same samples, in the block sizes of a phone, and then stops.
        var wish = PlaybackWish(), head = PlaybackHead(), heard: [Float] = []
        wish.sound = mixer.copy(); wish.controls = hall; wish.isPlaying = true
        var l = [Float](repeating: 0, count: 470), r = l
        while !head.reachedEnd, heard.count < 2 * out.count {
            l.withUnsafeMutableBufferPointer { l in r.withUnsafeMutableBufferPointer { r in head.render(wish, count: 470, left: l.baseAddress!, right: r.baseAddress!) } }
            heard += l
        }
        let faded = Int(PlaybackHead.fadeTime * rate) + 2
        XCTAssertEqual([Float](heard[faded..<out.count]), [Float](out[faded...]))
        XCTAssertLessThan(heard.count, out.count + 1_000)
    }

    func testBlocksOfAnySizeGiveTheSameSound() {
        let mixer = mixer()
        for preset in EffectPreset.all {
            let controls = MixControls(plain, effects: [EffectChoice(id: preset.id), EffectChoice(id: preset.id)])
            XCTAssertEqual(pull(mixer, controls, 20_000, block: 512), pull(mixer, controls, 20_000, block: 333), preset.id)
        }
    }

    /// E07-REQ-12.
    func testATakeKeepsItsSound() throws {
        var take = Take(name: "a", createdAt: Date(timeIntervalSince1970: 0), origin: .recorded, audioPath: "a.wav")
        let old = try JSONEncoder().encode(take)
        XCTAssertFalse(String(decoding: old, as: UTF8.self).contains("Effect"), "a take without effects looks as it did before")
        XCTAssertTrue(take.tuneInUse.isOff)
        take.setLeadEffect(EffectChoice(id: "tuned-pop", amount: 0.4))
        XCTAssertEqual(take.tuneInUse, .pop, "the effect brings its Tune")
        take.tune = .gentle
        take.setLeadEffect(EffectChoice(id: "tuned-pop", amount: 0.6))
        XCTAssertEqual(take.tuneInUse, .gentle, "and the singer has the last word")
        take.harmonyEffect = EffectChoice(id: "great-hall", amount: 0.3, size: 0.9)
        let back = try JSONDecoder().decode(Take.self, from: JSONEncoder().encode(take))
        XCTAssertEqual(back, take)
        XCTAssertEqual(back.controls, take.controls)
        take.setLeadEffect(EffectChoice(id: "hard-tune"))
        XCTAssertEqual(take.tuneInUse, .hard)
        take.setLeadEffect(nil)
        XCTAssertTrue(take.tuneInUse.isOff)
    }

    func testOnlyWhatChangesTheVoiceIsSungAgain() throws {
        let audio = SyntheticVoice().sing(Song.mary.sung()).audio, heard = Listener.listen(to: audio)
        var take = Take(name: "a", createdAt: Date(), origin: .recorded, audioPath: "a.wav")
        let first = try XCTUnwrap(Arrangement(take, heard))
        XCTAssertFalse(first.changesLead)
        take.setLeadEffect(EffectChoice(id: "great-hall"))
        take.harmonyEffect = EffectChoice(id: "old-radio")
        XCTAssertEqual(Arrangement(take, heard), first, "the mixer does this alone")
        take.harmonyEffect = EffectChoice(id: "robot")
        XCTAssertEqual(Arrangement(take, heard)?.harmonyTune, .hard, "robots do not waver")
        XCTAssertEqual(Arrangement(take, heard)?.tune, .off)
        take.styleID = Style.solo.id
        take.harmonyEffect = nil
        XCTAssertNil(Arrangement(take, heard), "nothing to sing")
        take.setLeadEffect(EffectChoice(id: "deep-voice", amount: 1))
        let deep = try XCTUnwrap(Arrangement(take, heard))
        XCTAssertEqual(deep.leadFormant, 0.8, accuracy: 1e-9)
        let voices = try XCTUnwrap(deep.sing(heard, with: VoiceShifter(audio.mono(), sampleRate: rate, trace: heard.trace)))
        XCTAssertEqual(voices.lead?.count, audio.frameCount)
        XCTAssertEqual(voices.stems.count, 0)
        XCTAssertEqual(Loudness.of(voices.lead!, sampleRate: rate) / Loudness.of(audio.mono(), sampleRate: rate), 1, accuracy: 0.1)
    }
}
