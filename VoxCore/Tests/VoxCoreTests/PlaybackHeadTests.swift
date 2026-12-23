import XCTest
@testable import VoxCore

final class PlaybackHeadTests: XCTestCase {
    /// Rises by one per frame, so a sample tells which frame it came from.
    private final class Ruler: PlayableSound {
        let sampleRate = 1_000.0, frameCount: Int
        let offset: Float
        init(_ frames: Int, offset: Float = 0) { frameCount = frames; self.offset = offset }
        func render(from frame: Int, count: Int, controls: MixControls, left: UnsafeMutablePointer<Float>, right: UnsafeMutablePointer<Float>) {
            for k in 0..<count { left[k] = offset + Float(frame + k); right[k] = -left[k] }
        }
    }

    private func pull(_ head: inout PlaybackHead, _ wish: PlaybackWish, _ count: Int) -> [Float] {
        var l = [Float](repeating: .nan, count: count), r = l
        l.withUnsafeMutableBufferPointer { lp in r.withUnsafeMutableBufferPointer { rp in
            head.render(wish, count: count, left: lp.baseAddress!, right: rp.baseAddress!)
        } }
        XCTAssertEqual(r, l.map { -$0 })
        return l
    }

    func testItPlaysFromThePlayheadToTheEnd() {
        var head = PlaybackHead(), wish = PlaybackWish()
        wish.sound = Ruler(100); wish.jump = 1; wish.jumpFrame = 40; wish.isPlaying = true
        let x = pull(&head, wish, 64)
        XCTAssertEqual(Array(x[5..<60]), (45..<100).map(Float.init), "after a 5 ms fade the sound is untouched")
        XCTAssertEqual(Array(x[60...]), [0, 0, 0, 0])
        XCTAssertTrue(head.reachedEnd)
        XCTAssertEqual(head.frame, 100)
        XCTAssertEqual(pull(&head, wish, 8), [Float](repeating: 0, count: 8))
        wish.jump = 2; wish.jumpFrame = 0
        XCTAssertGreaterThan(pull(&head, wish, 16)[10], 9)
        XCTAssertFalse(head.reachedEnd)
    }

    func testItIsSilentUntilPlayAndAfterPause() {
        var head = PlaybackHead(), wish = PlaybackWish()
        XCTAssertEqual(pull(&head, wish, 4), [0, 0, 0, 0])
        wish.sound = Ruler(1_000)
        XCTAssertEqual(pull(&head, wish, 4), [0, 0, 0, 0])
        wish.isPlaying = true
        _ = pull(&head, wish, 100)
        wish.isPlaying = false
        let x = pull(&head, wish, 20)
        XCTAssertGreaterThan(x[0], 0, "it fades instead of cutting")
        XCTAssertEqual(Array(x[5...]), [Float](repeating: 0, count: 15))
        let stopped = head.frame
        _ = pull(&head, wish, 50)
        XCTAssertEqual(head.frame, stopped)
    }

    func testAChangeOfSoundOrPlaceNeverClicks() {
        // Two loud constant sounds: any step in the output larger than the fade allows would be a click.
        final class Constant: PlayableSound {
            let sampleRate = 48_000.0, frameCount = 48_000
            func render(from: Int, count: Int, controls: MixControls, left: UnsafeMutablePointer<Float>, right: UnsafeMutablePointer<Float>) {
                for k in 0..<count { left[k] = 1; right[k] = -1 }
            }
        }
        var head = PlaybackHead(), wish = PlaybackWish(), all: [Float] = []
        wish.sound = Constant(); wish.isPlaying = true
        all += pull(&head, wish, 1_000)
        wish.sound = Constant()
        all += pull(&head, wish, 1_000)
        wish.jump = 1; wish.jumpFrame = 20_000
        all += pull(&head, wish, 1_000)
        wish.isPlaying = false
        all += pull(&head, wish, 1_000)
        let largest = zip(all, all.dropFirst()).map { abs($0 - $1) }.max()!
        XCTAssertLessThan(largest, 1 / Float(48_000 * PlaybackHead.fadeTime) * 1.01)
        XCTAssertGreaterThan(head.frame, 20_000)
    }

    func testAChangeOfSoundKeepsThePlace() {
        var head = PlaybackHead(), wish = PlaybackWish()
        wish.sound = Ruler(1_000); wish.isPlaying = true
        _ = pull(&head, wish, 200)
        wish.sound = Ruler(1_000, offset: 5_000)
        XCTAssertEqual(pull(&head, wish, 100)[50], 5_250)
        wish.sound = Ruler(10)
        _ = pull(&head, wish, 20)
        XCTAssertEqual(head.frame, 10, "a shorter sound ends at its own end")
    }

    /// A new style has other channels. Its balance must not be heard on the old sound while that fades.
    func testABalanceStaysWithItsSound() {
        final class Meter: PlayableSound {
            let sampleRate = 1_000.0, frameCount = 10_000
            var heard: [MixControls] = []
            func render(from: Int, count: Int, controls: MixControls, left: UnsafeMutablePointer<Float>, right: UnsafeMutablePointer<Float>) {
                heard.append(controls)
                for k in 0..<count { left[k] = 0; right[k] = 0 }
            }
        }
        let old = Meter(), new = Meter(), one = MixControls([.init(level: 0.1)]), two = MixControls([.init(level: 0.2)]), three = MixControls([.init(level: 0.3)])
        var head = PlaybackHead(), wish = PlaybackWish()
        wish.sound = old; wish.controls = one; wish.isPlaying = true
        _ = pull(&head, wish, 50)
        wish.sound = new; wish.controls = two
        _ = pull(&head, wish, 50)
        XCTAssertTrue(old.heard.allSatisfy { $0 == one })
        XCTAssertTrue(new.heard.allSatisfy { $0 == two })
        wish.controls = three
        _ = pull(&head, wish, 50)
        XCTAssertEqual(new.heard.last, three)
    }
}
