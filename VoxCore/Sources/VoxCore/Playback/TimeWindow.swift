import Foundation

/// The stretch of a take that a time view shows. The note view, the chord lane and the timeline share one, so they stay
/// in line with each other.
public struct TimeWindow: Equatable, Sendable {
    /// Seconds at the left edge.
    public var start = 0.0
    /// Points for one second.
    public var scale = 0.0
    /// Width of the view in points.
    public private(set) var width = 0.0
    /// Length of the take in seconds.
    public private(set) var duration = 0.0

    /// Points for one second when a take is opened. A syllable of half a second is wide enough for its name.
    static let usualScale = 56.0
    static let closest = 600.0
    /// Where the playhead stays while the view follows it, as a share of the width.
    static let playheadPlace = 0.33

    public init() {}

    public var span: Double { scale > 0 ? width / scale : 0 }
    public var end: Double { start + span }
    public func x(_ time: Double) -> Double { (time - start) * scale }
    public func time(_ x: Double) -> Double { scale > 0 ? start + x / scale : 0 }

    /// Tells the window how wide the view is and how long the take.
    public mutating func fit(width: Double, duration: Double) {
        guard width > 0, duration > 0 else { return }
        // A song that grows by an edit keeps the zoom that the singer chose.
        let isUntouched = scale == 0 || scale == TimeWindow.automatic(self.width, self.duration)
        self.width = width
        self.duration = duration
        if isUntouched { scale = TimeWindow.automatic(width, duration) }
        settle()
    }

    public mutating func scroll(byPoints points: Double) {
        guard scale > 0 else { return }
        start += points / scale
        settle()
    }

    /// The moment under `x` stays where it is.
    public mutating func zoom(by factor: Double, around x: Double) {
        guard scale > 0, factor > 0 else { return }
        let kept = time(x)
        scale *= factor
        settle()
        start = kept - x / scale
        settle()
    }

    /// Keeps the playhead in view. `byPage` jumps when the playhead reaches the edge, for people who prefer less motion.
    public mutating func follow(_ time: Double, byPage: Bool = false) {
        guard scale > 0 else { return }
        if byPage {
            if time < start || time > end { start = time - 0.05 * span }
        } else {
            start = time - TimeWindow.playheadPlace * span
        }
        settle()
    }

    /// Shows the moment without moving when it is in view already.
    public mutating func show(_ time: Double) {
        if time < start || time > end { follow(time) }
    }

    private static func automatic(_ width: Double, _ duration: Double) -> Double { min(closest, max(usualScale, width / max(1e-9, duration))) }

    private mutating func settle() {
        // The whole take always fits when zoomed out.
        scale = min(TimeWindow.closest, max(scale, width / duration))
        start = min(max(0, duration - span), max(0, start))
    }
}
