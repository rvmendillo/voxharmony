import Foundation

/// Turns planned notes into sound: one stem for each voice, as long as the take (AD-2, AD-4).
public enum VoiceRenderer {
    /// Time in which a voice moves from one interval to the next.
    public static let glide = 0.05

    /// `tune` is the correction of the lead, which its voices follow. `formant` is above 1 for a brighter voice.
    public static func stem(_ notes: [PlannedNote], with shifter: VoiceShifter, human: Humanizer, restLevel: Float, tune: TuneLine = .still, formant: Double = 1,
                            stop: StopSign? = nil) -> [Float] {
        var line = IntervalLine(notes)
        guard !notes.isEmpty else { return [Float](repeating: 0, count: shifter.frameCount) }
        var out = shifter.sing(restLevel: restLevel, stop: stop) { time in
            let delay = human.delay(at: time)
            let interval = line.value(at: time - delay) + tune.value(at: time - delay) + human.cents(at: time) / 100
            return .init(interval: interval, delay: delay, formant: human.formant * formant)
        }
        match(&out, to: shifter)
        return out
    }

    /// Closed lips let only the low part of a voice through. It comes out as loud as it went in.
    static func hum(_ x: inout [Float], sampleRate: Double) {
        func power(_ x: [Float]) -> Double { x.reduce(0) { $0 + Double($1) * Double($1) } }
        let before = power(x)
        var first = Biquad.lowPass(620, sampleRate), second = Biquad.lowPass(1_100, sampleRate)
        for i in x.indices { var l = x[i], r = l; first.run(&l, &r); second.run(&l, &r); x[i] = l }
        let after = power(x)
        guard after > 0 else { return }
        let gain = Float(min(4, (before / after).squareRoot()))
        for i in x.indices { x[i] *= gain }
    }

    /// Lets a voice be heard only during its own notes, with a soft edge where there is nothing before or after.
    static func gate(_ x: inout [Float], to notes: [PlannedNote], sampleRate: Double, delay: Double) {
        var edge = [(on: Double, off: Double)]()
        for note in notes {
            if let last = edge.last, note.start - last.off < 0.02 { edge[edge.count - 1].off = note.end } else { edge.append((note.start, note.end)) }
        }
        var at = 0
        for i in x.indices {
            let time = Double(i) / sampleRate - delay
            while at < edge.count, time > edge[at].off + 0.09 { at += 1 }
            guard at < edge.count, time > edge[at].on - 0.03 else { x[i] = 0; continue }
            let rise = min(1, (time - edge[at].on + 0.03) / 0.06), fall = min(1, (edge[at].off + 0.09 - time) / 0.12)
            x[i] *= Float(DSP.arch(1 - rise) * DSP.arch(1 - fall))
        }
    }

    /// The lead itself, moved to the key and with another voice type. Consonants and breath stay as loud as they were.
    public static func lead(with shifter: VoiceShifter, tune: TuneLine, formant: Double, stop: StopSign? = nil) -> [Float]? {
        var out = shifter.sing(restLevel: 1, stop: stop) { .init(interval: tune.value(at: $0), formant: formant) }
        if stop?.isUp == true { return nil }
        if formant != 1 { match(&out, to: shifter) }
        return out
    }

    /// Another pitch or another head has other overtones, and with them another strength. Brings it to that of the singer.
    /// Only sung sounds count and change: an s or a breath keeps the level it was given.
    private static func match(_ x: inout [Float], to shifter: VoiceShifter) {
        guard x.count == shifter.x.count else { return }
        let marks = shifter.marks, count = x.count
        var own = 0.0, wanted = 0.0
        /// Calls `body` with each sample and how much of it is sung, from 0 to 1.
        func walk(_ body: (Int, Float) -> Void) {
            for i in 1..<max(1, marks.places.count) where marks.isVoiced[i - 1] || marks.isVoiced[i] {
                let from = marks.places[i - 1], to = marks.places[i], a: Float = marks.isVoiced[i - 1] ? 1 : 0, b: Float = marks.isVoiced[i] ? 1 : 0
                let slope = (b - a) / Float(max(1, to - from))
                for k in max(0, Int(from.rounded(.up)))..<max(max(0, Int(from.rounded(.up))), min(count, Int(to.rounded(.up)))) {
                    body(k, a + slope * Float(Double(k) - from))
                }
            }
        }
        walk { k, share in
            guard share >= 1 else { return }
            own += Double(x[k]) * Double(x[k]); wanted += Double(shifter.x[k]) * Double(shifter.x[k])
        }
        guard own > 0, wanted > 0 else { return }
        let gain = Float(min(2, max(0.5, (wanted / own).squareRoot())))
        x.withUnsafeMutableBufferPointer { x in walk { k, share in x[k] *= 1 + (gain - 1) * share } }
    }

    /// Every voice of an arrangement. Several voices with full consonants would hiss, so those get softer with their number.
    /// `parts` are the voices of the style that these notes belong to. Returns nil when it is told to stop.
    public static func stems(_ voices: [[PlannedNote]], parts: [Voice] = [], with shifter: VoiceShifter, seed: UInt64, looseness: Double, tune: TuneLine = .still, formant: Double = 1,
                             stop: StopSign? = nil) -> [[Float]]? {
        let singing = voices.indices.filter { !voices[$0].isEmpty && !($0 < parts.count && parts[$0].rule == .improvised) }.count
        let rest: Float = singing > 3 ? 0.24 : singing > 2 ? 0.32 : 0.45
        var out = [[Float]](repeating: [], count: voices.count)
        out.withUnsafeMutableBufferPointer { slots in
            nonisolated(unsafe) let slots = slots
            DispatchQueue.concurrentPerform(iterations: voices.count) { i in
                let part = i < parts.count ? parts[i] : nil, isSolo = part?.rule == .improvised, human = Humanizer(seed: seed, voice: i, looseness: looseness)
                slots[i] = stem(voices[i], with: shifter, human: human, restLevel: part?.isHummed == true ? 0 : isSolo ? 0.2 : rest, tune: tune, formant: formant * (part?.formant ?? 1), stop: stop)
                if part?.isHummed == true { hum(&slots[i], sampleRate: shifter.sampleRate) }
                if isSolo { gate(&slots[i], to: voices[i], sampleRate: shifter.sampleRate, delay: 0) }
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
