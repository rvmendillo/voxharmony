import Foundation

/// Limits for how long work may take. The machines of the pipeline are many times slower than a phone, and not equally so
/// every day. So each limit is a multiple of a fixed piece of arithmetic, timed on the same machine at the same moment.
enum Machine {
    /// Seconds that the piece takes now. About 0.2 s on the computer where the limits were chosen.
    static func pace() -> Double {
        let began = Date()
        var sum = 0.0
        for i in 0..<12_000_000 { sum += sin(Double(i) * 0.001) }
        precondition(sum.isFinite)
        return Date().timeIntervalSince(began)
    }

    /// Runs the work and returns its time in paces, measured before and after it.
    @MainActor
    static func paces(_ name: String, _ work: () async throws -> Void) async rethrows -> Double {
        let before = pace(), began = Date()
        try await work()
        let seconds = Date().timeIntervalSince(began), pace = (before + pace()) / 2
        print(String(format: "TIMING %@ took %.2f s, %.1f paces of %.2f s", name, seconds, seconds / pace, pace))
        return seconds / pace
    }
}
