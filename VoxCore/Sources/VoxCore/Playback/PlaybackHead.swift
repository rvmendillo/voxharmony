import Foundation

/// Sound that can be pulled in blocks. `render` runs on the audio thread: no allocation and no waiting (AD-6).
public protocol PlayableSound: AnyObject {
    var sampleRate: Double { get }
    var frameCount: Int { get }
    /// Where the sound really ends: a room can ring on after the last frame.
    func end(_ controls: MixControls) -> Int
    /// Writes `count` frames of stereo sound. The caller keeps `frame + count` within
    /// `end`, but for a fade of a few milliseconds when the end has just moved to an earlier place.
    func render(from frame: Int, count: Int, controls: MixControls, left: UnsafeMutablePointer<Float>, right: UnsafeMutablePointer<Float>)
}

extension PlayableSound {
    public func end(_ controls: MixControls) -> Int { frameCount }
}

/// What the screen wants to hear. Every change raises `revision`.
public struct PlaybackWish {
    public var sound: (any PlayableSound)?
    public var controls = MixControls([.init(level: 1)])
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
    /// Belongs to `sound`. A new sound brings its own, which must not touch the old one while it fades.
    private var controls = MixControls([])
    private var jumpDone = 0
    private var fade: Float = 0

    public init() {}

    /// True while the sound plays without a fade.
    public var isSteady: Bool { fade >= 1 }

    /// The sound that `render` holds on to.
    public var soundInUse: (any PlayableSound)? { sound }

    /// Goes to the wish at once, without a sound. Only while nothing calls `render`.
    public mutating func settle(_ wish: PlaybackWish) {
        fade = 0
        if wish.sound !== sound || wish.jump != jumpDone { take(wish) }
        controls = wish.controls
    }

    private mutating func take(_ wish: PlaybackWish) {
        sound = wish.sound
        controls = wish.controls
        if wish.jump != jumpDone {
            frame = max(0, wish.jumpFrame)
            jumpDone = wish.jump
        }
        frame = min(frame, sound?.end(controls) ?? 0)
        reachedEnd = false
    }

    public mutating func render(_ wish: PlaybackWish, count: Int, left: UnsafeMutablePointer<Float>, right: UnsafeMutablePointer<Float>) {
        var i = 0
        if wish.sound === sound { controls = wish.controls }
        while i < count {
            let mustSwitch = wish.sound !== sound || wish.jump != jumpDone
            var target: Float = wish.isPlaying && !mustSwitch ? 1 : 0
            if fade <= 0, mustSwitch {
                take(wish)
                continue
            }
            // A loop ends the sound at its end, unless the playhead is behind it already.
            let loop = controls.loop, isLooping = !loop.isEmpty && frame < loop.upperBound
            let end = isLooping ? loop.upperBound : sound?.end(controls) ?? 0
            // An effect that goes while its room rings on takes the end away from under the playhead. That needs a fade too.
            let isLate = frame > end && fade > 0
            if isLate { target = 0 }
            guard let sound, frame < end || isLate, fade > 0 || target > 0 else {
                if frame >= end, end > 0 { reachedEnd = true }
                fade = 0
                for k in i..<count { left[k] = 0; right[k] = 0 }
                return
            }
            let step = Float(1 / (PlaybackHead.fadeTime * sound.sampleRate))
            var n = isLate ? count - i : min(count - i, end - frame)
            if fade != target { n = min(n, max(1, Int((abs(target - fade) / step).rounded(.up)))) }
            sound.render(from: frame, count: n, controls: controls, left: left + i, right: right + i)
            if fade != target {
                for k in i..<(i + n) {
                    fade = target > fade ? min(target, fade + step) : max(target, fade - step)
                    left[k] *= fade
                    right[k] *= fade
                }
            }
            frame += n
            i += n
            if isLooping, frame == loop.upperBound, sound.end(controls) > loop.lowerBound { frame = loop.lowerBound }
        }
    }
}
