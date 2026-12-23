import Foundation

/// The loudness outline of a recording, for drawing. One value per `step` seconds.
public struct Waveform: Codable, Equatable, Sendable {
    public let step: Double
    /// Largest absolute sample in each step, 0 to 1.
    public let levels: [Float]

    /// The largest of all levels.
    public let loudest: Float

    public init(step: Double, levels: [Float]) {
        self.step = step
        self.levels = levels
        loudest = levels.max() ?? 0
    }

    public init(_ samples: [Float], sampleRate: Double, step: Double = 0.01) {
        let width = max(1, sampleRate * step)
        let count = Int((Double(samples.count) / width).rounded(.up))
        self.init(step: step, levels: samples.withUnsafeBufferPointer { x in
            (0..<count).map { i in
                let from = Int(Double(i) * width), to = min(x.count, Int(Double(i + 1) * width))
                var top: Float = 0
                for k in from..<max(from, to) { top = max(top, abs(x[k])) }
                return min(1, top)
            }
        })
    }

    public var duration: Double { Double(levels.count) * step }

    /// Largest level between two times.
    public func level(from: Double, to: Double) -> Float {
        let a = max(0, Int(from / step)), b = min(levels.count, max(a + 1, Int((to / step).rounded(.up))))
        guard a < b else { return 0 }
        return levels[a..<b].max() ?? 0
    }
}
