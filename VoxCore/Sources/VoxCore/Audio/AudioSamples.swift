import Foundation

/// De-interleaved floating point audio, used throughout the core.
public struct AudioSamples: Equatable, Sendable {
    public var sampleRate: Double
    /// One array per channel, all with identical length.
    public var channels: [[Float]]

    public init(sampleRate: Double, channels: [[Float]]) {
        self.sampleRate = sampleRate
        self.channels = channels
    }

    public init(sampleRate: Double, channelCount: Int, frames: Int) {
        self.sampleRate = sampleRate
        self.channels = Array(repeating: [Float](repeating: 0, count: frames), count: channelCount)
    }

    public var channelCount: Int { channels.count }
    public var frameCount: Int { channels.first?.count ?? 0 }
    public var duration: Double { sampleRate > 0 ? Double(frameCount) / sampleRate : 0 }

    /// Average of all channels.
    public func mono() -> [Float] {
        guard let first = channels.first else { return [] }
        if channels.count == 1 { return first }
        var out = [Float](repeating: 0, count: first.count)
        let scale = 1 / Float(channels.count)
        for ch in channels {
            ch.withUnsafeBufferPointer { src in
                out.withUnsafeMutableBufferPointer { dst in
                    for i in 0..<dst.count { dst[i] += src[i] * scale }
                }
            }
        }
        return out
    }

    /// The singer in one channel. Usually the average of all channels. When one of them is nearly silent, or when they cancel
    /// each other out, the loudest one alone.
    public func voice() -> [Float] {
        guard channels.count > 1 else { return channels.first ?? [] }
        func power(_ x: [Float]) -> Double { x.reduce(0) { $0 + Double($1) * Double($1) } }
        let each = channels.map(power), loudest = each.indices.max { each[$0] < each[$1] }!, average = mono()
        let isOneSided = each.indices.allSatisfy { $0 == loudest || each[$0] < 0.01 * each[loudest] }
        return isOneSided || power(average) < 0.01 * each[loudest] ? channels[loudest] : average
    }

    /// Broken files can hold samples that are no numbers. One of them would stay in every filter for good.
    public mutating func removeBrokenSamples() {
        for c in channels.indices {
            channels[c].withUnsafeMutableBufferPointer { p in for i in p.indices where !p[i].isFinite { p[i] = 0 } }
        }
    }

    public var peak: Float {
        var p: Float = 0
        for ch in channels { for v in ch { let a = abs(v); if a > p { p = a } } }
        return p
    }

    public var rms: Float {
        var s: Double = 0
        var n = 0
        for ch in channels { for v in ch { s += Double(v) * Double(v) }; n += ch.count }
        return n > 0 ? Float((s / Double(n)).squareRoot()) : 0
    }

    public mutating func applyGain(_ g: Float) {
        for c in 0..<channelCount {
            channels[c].withUnsafeMutableBufferPointer { p in
                for i in 0..<p.count { p[i] *= g }
            }
        }
    }

    public func slice(from start: Int, count: Int) -> AudioSamples {
        let s = max(0, min(start, frameCount))
        let e = max(s, min(frameCount, s + count))
        return AudioSamples(sampleRate: sampleRate, channels: channels.map { Array($0[s..<e]) })
    }

    /// Converts to stereo (duplicating mono or downmixing >2 channels).
    public func stereo() -> AudioSamples {
        if channelCount == 2 { return self }
        if channelCount == 1 { return AudioSamples(sampleRate: sampleRate, channels: [channels[0], channels[0]]) }
        let m = mono()
        return AudioSamples(sampleRate: sampleRate, channels: [m, m])
    }
}
