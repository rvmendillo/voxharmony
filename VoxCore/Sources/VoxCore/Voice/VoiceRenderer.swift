import Foundation

/// Turns planned notes into sound: one stem for each voice, as long as the take (AD-2, AD-4).
public enum VoiceRenderer {
    /// Time in which a voice moves from one interval to the next.
    public static let glide = 0.05

    public static func stem(_ notes: [PlannedNote], with shifter: VoiceShifter, human: Humanizer, restLevel: Float, stop: StopSign? = nil) -> [Float] {
        var line = IntervalLine(notes)
        guard !notes.isEmpty else { return [Float](repeating: 0, count: shifter.frameCount) }
        var out = shifter.sing(restLevel: restLevel, stop: stop) { time in
            let delay = human.delay(at: time)
            return .init(interval: line.value(at: time - delay) + human.cents(at: time) / 100, delay: delay, formant: human.formant)
        }
        // A higher or lower voice has other overtones, and with them another strength. Bring it to that of the singer.
        let own = power(out), singer = power(shifter.x)
        guard own > 0, singer > 0 else { return out }
        let gain = Float(min(2, max(0.5, (singer / own).squareRoot())))
        for i in out.indices { out[i] *= gain }
        return out
    }

    private static func power(_ x: [Float]) -> Double { x.reduce(0) { $0 + Double($1) * Double($1) } }

    /// Every voice of an arrangement. Several voices with full consonants would hiss, so those get softer with their number.
    /// Returns nil when it is told to stop.
    public static func stems(_ voices: [[PlannedNote]], with shifter: VoiceShifter, seed: UInt64, looseness: Double, stop: StopSign? = nil) -> [[Float]]? {
        let rest = Float(voices.count > 2 ? 0.32 : 0.45)
        var out = [[Float]](repeating: [], count: voices.count)
        out.withUnsafeMutableBufferPointer { slots in
            nonisolated(unsafe) let slots = slots
            DispatchQueue.concurrentPerform(iterations: voices.count) { i in
                slots[i] = stem(voices[i], with: shifter, human: Humanizer(seed: seed, voice: i, looseness: looseness), restLevel: rest, stop: stop)
            }
        }
        return stop?.isUp == true ? nil : out
    }
}

/// The interval of a voice over time, with a short glide wherever it changes.
struct IntervalLine {
    private var changes: [(time: Double, to: Double)] = []
    private var first = 0.0
    private var at = 0

    init(_ notes: [PlannedNote]) {
        first = Double(notes.first?.interval ?? 0)
        for (a, b) in zip(notes, notes.dropFirst()) where a.interval != b.interval {
            // In a rest the change is out of hearing. Between joined notes it goes along with the singer's own slide.
            let isRest = b.start - a.end > 0.06
            changes.append((isRest ? (a.end + b.start) / 2 : b.start, Double(b.interval)))
        }
    }

    /// Times must not go back by more than a glide.
    mutating func value(at time: Double) -> Double {
        let half = VoiceRenderer.glide / 2
        while at < changes.count, time >= changes[at].time + half { at += 1 }
        while at > 0, time < changes[at - 1].time + half { at -= 1 }
        let now = at == 0 ? first : changes[at - 1].to
        guard at < changes.count, time > changes[at].time - half else { return now }
        let share = (time - changes[at].time + half) / VoiceRenderer.glide
        return now + (changes[at].to - now) * (0.5 - 0.5 * cos(.pi * share))
    }
}
