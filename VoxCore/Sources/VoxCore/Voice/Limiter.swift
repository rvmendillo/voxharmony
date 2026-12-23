import Foundation

/// Keeps every sample at or below -1 dBFS (INV-8). It looks 5 ms ahead and turns down before a peak instead of cutting it.
///
/// Gain needed by each sample; the smallest one within reach; a slow way back up; an average over the same reach. Each step
/// can only make the gain smaller where a peak sits, so the ceiling holds exactly.
final class Limiter {
    static let ceiling: Float = 0.891_250_9

    /// Frames of sound that have to be fed in before the first one comes out.
    let reach: Int
    private let back: Float
    private let left, right, gains, waiting: UnsafeMutablePointer<Float>
    private let times: UnsafeMutablePointer<Int>
    private var time = 0, front = 0, queued = 0
    private var held: Float = 1
    private var sum: Double

    init(sampleRate: Double) {
        reach = max(1, Int(0.005 * sampleRate))
        back = Float(1 - exp(-1 / (0.08 * sampleRate)))
        left = .allocate(capacity: reach); right = .allocate(capacity: reach); gains = .allocate(capacity: reach)
        waiting = .allocate(capacity: reach); times = .allocate(capacity: reach)
        sum = Double(reach)
        reset()
    }

    deinit { left.deallocate(); right.deallocate(); gains.deallocate(); waiting.deallocate(); times.deallocate() }

    func reset() {
        for k in 0..<reach { left[k] = 0; right[k] = 0; gains[k] = 1; waiting[k] = 1; times[k] = 0 }
        time = 0; front = 0; queued = 0; held = 1; sum = Double(reach)
    }

    /// Replaces the sound with the limited sound from `reach - 1` frames earlier.
    func run(_ l: UnsafeMutablePointer<Float>, _ r: UnsafeMutablePointer<Float>, count: Int) {
        for i in 0..<count {
            let peak = max(abs(l[i]), abs(r[i]))
            let need = peak > Limiter.ceiling ? Limiter.ceiling / peak : 1
            // The smallest gain within reach, from a queue that only holds candidates.
            if queued > 0, times[front] <= time - reach { front = front + 1 == reach ? 0 : front + 1; queued -= 1 }
            while queued > 0 {
                let last = (front + queued - 1) % reach
                guard waiting[last] >= need else { break }
                queued -= 1
            }
            let end = (front + queued) % reach
            waiting[end] = need; times[end] = time; queued += 1
            held = min(waiting[front], held + (1 - held) * back)

            let slot = time % reach
            sum += Double(held) - Double(gains[slot])
            gains[slot] = held
            let gain = Float(sum / Double(reach))
            // The oldest frame leaves, the new one takes its place.
            let next = slot + 1 == reach ? 0 : slot + 1
            left[slot] = l[i]; right[slot] = r[i]
            l[i] = min(Limiter.ceiling, max(-Limiter.ceiling, left[next] * gain))
            r[i] = min(Limiter.ceiling, max(-Limiter.ceiling, right[next] * gain))
            time += 1
        }
    }
}
