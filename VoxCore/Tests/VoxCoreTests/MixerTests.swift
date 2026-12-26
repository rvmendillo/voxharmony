import XCTest
@testable import VoxCore

final class MixerTests: XCTestCase {
    private func tone(_ hz: Double, _ level: Float, frames: Int = 20_000) -> [Float] { sine(hz, level: Double(level), count: frames) }

    private func mixer(_ lead: Float = 0.3, _ voices: [Float] = [0.3, 0.3], frames: Int = 20_000) -> Mixer {
        Mixer(lead: AudioSamples(sampleRate: 44_100, channels: [tone(220, lead, frames: frames)]),
              voices: voices.enumerated().map { tone(330 * Double($0.offset + 1), $0.element, frames: frames) })
    }

    private func pull(_ mixer: Mixer, _ controls: MixControls, from: Int = 0, _ count: Int, blocks: [Int] = [512]) -> [[Float]] {
        var left = [Float](repeating: 0, count: count), right = left, at = 0, k = 0
        while at < count {
            let n = min(blocks[k % blocks.count], count - at); k += 1
            left.withUnsafeMutableBufferPointer { l in right.withUnsafeMutableBufferPointer { r in
                mixer.render(from: from + at, count: n, controls: controls, left: l.baseAddress! + at, right: r.baseAddress! + at)
            } }
            at += n
        }
        return [left, right]
    }

    /// The preview plays in blocks of any size, the export in its own (E03-REQ-14, INV-5).
    func testTheExportIsWhatThePreviewPlays() {
        let controls = MixControls([.lead, Strip(level: 0.9, pan: -0.5), Strip(level: 1.4, pan: 0.7)])
        let preview = pull(mixer(0.8, [0.7, 0.6]), controls, 20_000, blocks: [512, 1, 480, 33, 1_024, 64])
        var left: [Float] = [], right: [Float] = []
        mixer(0.8, [0.7, 0.6]).copy().render(controls, blockSize: 4_096) { left += $0.channels[0]; right += $0.channels[1] }
        XCTAssertEqual(left, preview[0]); XCTAssertEqual(right, preview[1])
    }

    func testAQuietMixIsTheExactSum() {
        let strips = [Strip(level: 1), Strip(level: 0.5, pan: -1), Strip(level: 0.5, pan: 1, isMuted: true)]
        let out = pull(mixer(0.3, [0.3, 0.3]), MixControls(strips), 5_000)
        let lead = tone(220, 0.3), voice = tone(330, 0.3)
        let gain = Float(0.5 * 2.0.squareRoot())
        XCTAssertLessThan((0..<5_000).map { abs(out[0][$0] - lead[$0] - voice[$0] * gain) }.max()!, 1e-6, "no delay, no change")
        XCTAssertLessThan((0..<5_000).map { abs(out[1][$0] - lead[$0]) }.max()!, 1e-6)
    }

    /// E03-REQ-17, INV-8.
    func testNoSampleEverPassesTheCeiling() {
        var random = SeededRandom(seed: 4)
        let hits = (0..<20_000).map { _ in random.chance(0.002) ? Float(random.double(-3...3)) : Float(random.double(-0.2...0.2)) }
        let loud = Mixer(lead: AudioSamples(sampleRate: 44_100, channels: [hits]), voices: [tone(110, 0.9), tone(165, 0.9), tone(220, 0.9), tone(275, 0.9)])
        let out = pull(loud, MixControls([Strip](repeating: Strip(level: 1.5), count: 5)), 20_000)
        XCTAssertLessThanOrEqual(out.joined().map(abs).max()!, 0.891_251)
        XCTAssertGreaterThan(out.joined().map(abs).max()!, 0.8, "it is not simply quiet")
        XCTAssertEqual(20 * log10(Double(Limiter.ceiling)), -1, accuracy: 1e-5)
    }

    /// E09-REQ-01 and 10, INV-5 and 8: eight loud stereo tracks with effects sound the same in the preview and in the export, no
    /// sample is too loud, and an effect stays on its own track.
    func testEightTracksWithEffectsAreExportedAsHeard() {
        let effects = ["great-hall", nil, "robot", "dream", nil, "old-radio", "double-take", "studio-room"]
        let tracks = (0..<8).map { Track(name: "\($0)", strip: Strip(level: 1.2, pan: Double($0) / 4 - 1), effect: effects[$0].map { EffectChoice(id: $0) }) }
        let sounds = (0..<8).map { TrackSound(first: 1_000 * $0, left: tone(150 + 60 * Double($0), 0.6), right: tone(170 + 60 * Double($0), 0.5)) }
        let lead = AudioSamples(sampleRate: 44_100, channels: [tone(220, 0.6)]), whole = Mixer(lead: lead, voices: [tone(330, 0.5)], tracks: sounds)
        let controls = MixControls([.lead, .lead], effects: [EffectChoice(id: "studio-room"), nil], tracks: tracks)
        var left: [Float] = [], right: [Float] = []
        whole.copy().render(controls, blockSize: 32_768) { left += $0.channels[0]; right += $0.channels[1] }
        let preview = pull(whole, controls, left.count, blocks: [512, 1, 480, 33, 1_024, 64])
        XCTAssertGreaterThan(left.count, 27_000, "the last track and the rooms are in it")
        XCTAssertEqual(preview[0], left); XCTAssertEqual(preview[1], right)
        XCTAssertLessThanOrEqual((left + right).map(abs).max()!, 0.891_251)
        // One effect more changes the mix only while its own track sounds.
        func quiet(_ effect: EffectChoice?) -> [Float] {
            let two = [Track(name: "a", strip: Strip(level: 0.3)), Track(name: "b", strip: Strip(level: 0.3), effect: effect)]
            return pull(Mixer(lead: AudioSamples(sampleRate: 44_100, channels: [tone(220, 0.1)]), tracks: [TrackSound(first: 0, left: tone(300, 0.3)), TrackSound(first: 12_000, left: tone(400, 0.3, frames: 8_000))]), MixControls([Strip(level: 1)], tracks: two), 20_000)[0]
        }
        let plain = quiet(nil), changed = quiet(EffectChoice(id: "robot"))
        XCTAssertLessThan(zip(plain, changed).prefix(11_900).map { abs($0 - $1) }.max()!, 1e-6)
        XCTAssertGreaterThan(zip(plain, changed).dropFirst(13_000).map { abs($0 - $1) }.max()!, 0.02)
    }

    func testTheLimiterTurnsDownSmoothlyAndComesBack() {
        var x = tone(200, 0.5, frames: 44_100)
        for i in 10_000..<14_000 { x[i] *= 1 + 3 * Float(pow(sin(.pi * Double(i - 10_000) / 4_000), 2)) }
        let limited = pull(Mixer(lead: AudioSamples(sampleRate: 44_100, channels: [x])), MixControls([Strip(level: 1)]), 44_100)[0]
        XCTAssertLessThan((0..<9_700).map { abs(limited[$0] - x[$0]) }.max()!, 1e-6, "nothing changes before the peak")
        XCTAssertLessThan((40_000..<44_100).map { abs(limited[$0] - x[$0]) }.max()!, 1e-3, "nor long after it")
        let largest = zip(limited, limited.dropFirst()).map { abs($0 - $1) }.max()!
        XCTAssertLessThan(largest, 0.04, "no step larger than a loud tone of this pitch makes")
    }

    /// E03-REQ-13: quick, and without a click.
    func testAFaderMovesQuicklyWithoutAClick() {
        // Quiet enough for the limiter to stay out of it.
        let mixer = mixer(0.3, [0.3]), before = MixControls([.init(level: 1), .init(level: 1)]), after = MixControls([.init(level: 1), .init(level: 0)])
        let a = pull(mixer, before, 4_410)[0], b = pull(mixer, after, from: 4_410, 8_820)[0], all = a + b
        XCTAssertLessThan(largestStep(all), largestStep(a) * 1.05)
        let lead = tone(220, 0.3)
        XCTAssertLessThan(largestGap([Float](b[4_410...]), [Float](lead[8_820...])), 1e-4, "gone after 100 ms")
    }

    func testMuteSoloAndPlace() {
        func controls(_ strips: Strip...) -> MixControls { MixControls(strips) }
        XCTAssertEqual(controls(.init(level: 1)).left[0], 1, accuracy: 1e-6)
        XCTAssertEqual(controls(.init(level: 1, isMuted: true)).left[0], 0)
        let solo = controls(.init(level: 1), .init(level: 1, isSoloed: true), .init(level: 1, isMuted: true, isSoloed: true))
        XCTAssertEqual([solo.left[0], solo.left[1], solo.left[2]].map { $0 > 0 }, [false, true, false])
        for pan in [-1, -0.3, 0, 0.8, 1] {
            let g = Strip(level: 0.7, pan: pan).gains
            XCTAssertEqual(g.left * g.left + g.right * g.right, 2 * 0.49, accuracy: 1e-9, "equally loud everywhere")
        }
        XCTAssertEqual(Strip(level: 1, pan: -1).gains.right, 0, accuracy: 1e-9)
        XCTAssertEqual(MixControls([Strip](repeating: .lead, count: 40)).left[15], 0.88, accuracy: 1e-6, "more strips than channels do no harm")
    }

    /// E03-REQ-16: the stems add up to the mix before the limiter.
    func testStemsAddUpToTheMix() {
        let controls = MixControls([.lead, Strip(level: 0.4, pan: 0.4), Strip(level: 0.4, pan: -0.4)]), mixer = mixer(0.3, [0.3, 0.3])
        let mix = pull(mixer, controls, 20_000), stems = (0..<3).map { mixer.stem($0, controls) }
        for side in 0...1 {
            var sum = [Float](repeating: 0, count: 20_000)
            for stem in stems { for i in sum.indices { sum[i] += stem.channels[side][i] } }
            XCTAssertLessThan(largestGap(sum, mix[side]), 1e-5)
        }
        XCTAssertTrue(stems.allSatisfy { $0.frameCount == 20_000 && $0.channelCount == 2 })
    }

    func testAJumpStartsClean() {
        let controls = MixControls([.lead, .init(level: 1)]), one = mixer(0.8, [0.8]), other = mixer(0.8, [0.8])
        _ = pull(one, controls, 9_000)
        XCTAssertEqual(pull(one, controls, from: 3_000, 2_000), pull(other, controls, from: 3_000, 2_000))
        XCTAssertEqual(pull(one, controls, from: 19_990, 10)[0].count, 10, "the end is silence, not a crash")
    }
}
