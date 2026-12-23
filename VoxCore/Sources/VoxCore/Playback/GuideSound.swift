import Foundation

/// A song that plays along with the mix, so that the singer hears whether the two fit (E04-REQ-09).
///
/// Only the preview uses it. An export pulls the mix itself, so the song can never get into a file (E04-REQ-11).
public final class GuideSound: PlayableSound, @unchecked Sendable {
    /// The song at half the usual quality and in whole numbers: ten minutes take 26 MB.
    public struct Song: Sendable {
        let samples: [Int16]
        let rate: Double
        /// `x` is what `Listener.analysisSound` returns.
        public init(_ x: [Float]) {
            samples = x.map { Int16(max(-32_767, min(32_767, $0 * 32_767))) }
            rate = PitchTracker.analysisRate
        }
    }

    private let mix: Mixer
    private let song: Song
    private let offset: Double

    /// `offset` is the time in the song at which the take begins.
    public init(_ mix: Mixer, song: Song, offset: Double) { self.mix = mix; self.song = song; self.offset = offset }

    public var sampleRate: Double { mix.sampleRate }
    public var frameCount: Int { mix.frameCount }
    public func end(_ controls: MixControls) -> Int { mix.end(controls) }

    public func render(from frame: Int, count: Int, controls: MixControls, left: UnsafeMutablePointer<Float>, right: UnsafeMutablePointer<Float>) {
        mix.render(from: frame, count: count, controls: controls, left: left, right: right)
        let step = song.rate / mix.sampleRate, start = Double(frame) * step + offset * song.rate
        song.samples.withUnsafeBufferPointer { p in
            for k in 0..<count {
                let place = start + Double(k) * step, i = Int(place.rounded(.down))
                var v: Float = 0
                if i >= 0, i + 1 < p.count {
                    let part = Float(place - Double(i)), a = Float(p[i]), b = Float(p[i + 1])
                    v = (a + (b - a) * part) / 32_767
                }
                // Both a little softer, so that they fit together without a limiter.
                left[k] = max(-1, min(1, 0.55 * left[k] + 0.45 * v))
                right[k] = max(-1, min(1, 0.55 * right[k] + 0.45 * v))
            }
        }
    }
}
