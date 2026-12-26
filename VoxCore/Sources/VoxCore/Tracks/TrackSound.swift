import Foundation

/// The sound of one added track, ready for the mixer (AD-16). It holds only the part from the first clip to the last, in
/// whole numbers, so that many tracks fit in memory.
public struct TrackSound: Sendable {
    let first: Int
    let left: [Int16]
    /// Nil when both sides are the same.
    let right: [Int16]?
    /// What a sample has to be multiplied with.
    let scale: Float

    public var end: Int { first + left.count }

    /// `left` starts at frame `first` of the song.
    public init(first: Int, left: [Float], right: [Float]? = nil) {
        let top = max(1e-6, left.reduce(Float(0)) { max($0, abs($1)) }, (right ?? []).reduce(Float(0)) { max($0, abs($1)) }), up = 32_767 / top
        self.first = first
        self.left = left.map { Int16(($0 * up).rounded()) }
        self.right = right.map { $0.map { Int16(($0 * up).rounded()) } }
        scale = top / 32_767
    }

    /// `recordings` are the sounds that the clips use, at the sample rate of the song.
    public static func make(_ track: Track, recordings: [String: AudioSamples], sampleRate: Double) -> TrackSound {
        let clips = track.clips.filter { recordings[$0.file] != nil }
        let first = Int(((clips.map(\.start).min() ?? 0) * sampleRate).rounded()), end = Int(((clips.map(\.end).max() ?? 0) * sampleRate).rounded(.up))
        let count = max(0, end - first), isStereo = clips.contains { recordings[$0.file]!.channelCount > 1 }
        func side(_ channel: Int) -> [Float] {
            var out = [Float](repeating: 0, count: count)
            for clip in clips {
                let sound = recordings[clip.file]!, x = sound.channels[min(channel, sound.channelCount - 1)]
                let begin = Int((clip.start * sampleRate).rounded()), shift = Int(((clip.from - clip.start) * sampleRate).rounded())
                let quiet = Int((max(clip.fadeIn, clip.fadeOut, clip.whole == nil ? 0 : clip.length) * sampleRate).rounded(.up)) + 1, last = Int((clip.end * sampleRate).rounded(.up))
                for frame in begin..<max(begin, last) {
                    let k = frame + shift
                    guard k >= 0, k < x.count, frame - first < count else { continue }
                    let isEdge = frame - begin < quiet || last - frame < quiet
                    out[frame - first] += x[k] * (isEdge ? Float(clip.gain(at: Double(frame) / sampleRate)) : 1)
                }
            }
            return out
        }
        return TrackSound(first: first, left: side(0), right: isStereo ? side(1) : nil)
    }

    /// The whole track in one channel, from the start of the song: what the app listens to when this track leads.
    public func lead() -> [Float] {
        let a = floats(left, frames: end)
        guard let right else { return a }
        let b = floats(right, frames: end)
        return zip(a, b).map { ($0 + $1) / 2 }
    }

    /// The same sound as numbers with a point, for an export.
    func floats(_ x: [Int16], frames: Int) -> [Float] {
        var out = [Float](repeating: 0, count: frames)
        for i in x.indices where first + i < frames && first + i >= 0 { out[first + i] = Float(x[i]) * scale }
        return out
    }
}
