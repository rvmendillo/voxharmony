import Foundation

/// Sound that can be pulled in blocks. `render` runs on the audio thread: no allocation and no waiting (AD-6).
public protocol PlayableSound: AnyObject {
    var sampleRate: Double { get }
    var frameCount: Int { get }
    /// Writes `count` frames of stereo sound. The caller keeps `frame + count` within `frameCount`.
    func render(from frame: Int, count: Int, left: UnsafeMutablePointer<Float>, right: UnsafeMutablePointer<Float>)
}

/// What the screen wants to hear. Every change raises `revision`.
public struct PlaybackWish {
    public var sound: (any PlayableSound)?
    public var isPlaying = false
    /// Raised by one for each jump, so a jump to the same place counts too.
    public var jump = 0
    public var jumpFrame = 0
    public var revision = 0
    public init() {}
}

/// Follows a wish without clicks: it fades out before it stops, jumps or changes the sound, and fades in after.
/// Lives on the audio thread.
public struct PlaybackHead {
    public static let fadeTime = 0.005

    public private(set) var frame = 0
    /// True once the sound has run out, until the next jump.
    public private(set) var reachedEnd = false
    private var sound: (any PlayableSound)?
    private var jumpDone = 0
    private var fade: Float = 0

    public init() {}

    public mutating func render(_ wish: PlaybackWish, count: Int, left: UnsafeMutablePointer<Float>, right: UnsafeMutablePointer<Float>) {
        var i = 0
        while i < count {
            let mustSwitch = wish.sound !== sound || wish.jump != jumpDone
            let target: Float = wish.isPlaying && !mustSwitch ? 1 : 0
            if fade <= 0, mustSwitch {
                sound = wish.sound
                if wish.jump != jumpDone {
                    frame = max(0, wish.jumpFrame)
                    jumpDone = wish.jump
                }
                frame = min(frame, sound?.frameCount ?? 0)
                reachedEnd = false
                continue
            }
            guard let sound, frame < sound.frameCount, fade > 0 || target > 0 else {
                if let sound, frame >= sound.frameCount, sound.frameCount > 0 { reachedEnd = true }
                fade = 0
                for k in i..<count { left[k] = 0; right[k] = 0 }
                return
            }
            let step = Float(1 / (PlaybackHead.fadeTime * sound.sampleRate))
            var n = min(count - i, sound.frameCount - frame)
            if fade != target { n = min(n, max(1, Int((abs(target - fade) / step).rounded(.up)))) }
            sound.render(from: frame, count: n, left: left + i, right: right + i)
            if fade != target {
                for k in i..<(i + n) {
                    fade = target > fade ? min(target, fade + step) : max(target, fade - step)
                    left[k] *= fade
                    right[k] *= fade
                }
            }
            frame += n
            i += n
        }
    }
}

/// A recording as it is.
public final class RecordedSound: PlayableSound {
    public let sampleRate: Double
    public let frameCount: Int
    private let left: [Float], right: [Float]

    public init(_ audio: AudioSamples) {
        let stereo = audio.stereo()
        sampleRate = audio.sampleRate
        frameCount = audio.frameCount
        left = stereo.channels[0]
        right = stereo.channels[1]
    }

    public func render(from frame: Int, count: Int, left l: UnsafeMutablePointer<Float>, right r: UnsafeMutablePointer<Float>) {
        left.withUnsafeBufferPointer { l.update(from: $0.baseAddress! + frame, count: count) }
        right.withUnsafeBufferPointer { r.update(from: $0.baseAddress! + frame, count: count) }
    }
}
