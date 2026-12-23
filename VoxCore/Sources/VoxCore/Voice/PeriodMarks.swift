import Foundation

/// Where each pitch period of a recording lies, in samples with fractions. Between sung sounds the marks are evenly spaced.
public struct PeriodMarks: Sendable {
    public private(set) var places: [Double] = []
    public private(set) var isVoiced: [Bool] = []
    /// Seconds between marks where nothing is sung.
    static let restSpacing = 0.005

    /// `x` is the recording at its own `sampleRate`; `trace` is its pitch.
    public static func find(_ x: [Float], sampleRate: Double, trace: PitchTrace, stop: StopSign? = nil) -> PeriodMarks {
        var out = PeriodMarks()
        guard x.count > 1 else { return out }
        // Without the vowel, the pulse of the vocal folds stands out in every period.
        let pulses = excitation(DSP.resample(x, from: sampleRate, to: PitchTracker.analysisRate))
        var i = 0
        while i < trace.count {
            if stop?.isUp == true { return PeriodMarks() }
            guard trace.isVoiced(i) else { i += 1; continue }
            var j = i
            while j < trace.count, trace.isVoiced(j) { j += 1 }
            var run = centred(marks(x, sampleRate, trace, i, j), on: pulses, scale: PitchTracker.analysisRate / sampleRate)
            // Two stretches with hardly a gap between them can overlap by a mark.
            if let last = out.places.last { run = Array(run.drop { $0 <= last + 1 }) }
            if run.count >= 3 {
                out.fill(to: run[0], sampleRate)
                out.places += run
                out.isVoiced += [Bool](repeating: true, count: run.count)
            }
            i = j
        }
        out.fill(to: Double(x.count - 1), sampleRate)
        return out
    }

    /// The sound of the voice without the vowel: linear prediction finds the resonances of the mouth and takes them out.
    /// What is left is close to the pulses of the vocal folds. `x` is sound at `PitchTracker.analysisRate`.
    private static func excitation(_ x: [Float]) -> [Float] {
        let order = 18, size = 660, half = size / 2 // 30 ms
        let window = DSP.hann(size, offset: 0.5)
        var out = [Float](repeating: 0, count: x.count)
        var frame = [Float](repeating: 0, count: size), r = [Double](repeating: 0, count: order + 1), a = r, b = r
        x.withUnsafeBufferPointer { xp in
            var start = -half
            while start < xp.count {
                for i in 0..<size { let k = start + i; frame[i] = k >= 0 && k < xp.count ? xp[k] * window[i] : 0 }
                for lag in 0...order {
                    var sum: Float = 0
                    for i in lag..<size { sum += frame[i] * frame[i - lag] }
                    r[lag] = Double(sum)
                }
                if r[0] > 1e-7 {
                    r[0] *= 1.0001
                    // Levinson and Durbin's recursion for the prediction filter.
                    var error = r[0]
                    for i in 0...order { a[i] = i == 0 ? 1 : 0 }
                    for i in 1...order {
                        var k = -r[i]
                        for j in 1..<i { k -= a[j] * r[i - j] }
                        k /= error
                        b = a
                        for j in 1..<i { a[j] = b[j] + k * b[i - j] }
                        a[i] = k
                        error *= 1 - k * k
                    }
                    let scale = Float(1 / (error / r[0]).squareRoot())
                    for i in 0..<size {
                        let k = start + i
                        guard k >= order, k < xp.count else { continue }
                        var v: Float = 0
                        for j in 0...order { v += Float(a[j]) * xp[k - j] }
                        out[k] += v * window[i] * scale
                    }
                }
                start += half
            }
        }
        return out
    }

    private mutating func fill(to stop: Double, _ sampleRate: Double) {
        let spacing = PeriodMarks.restSpacing * sampleRate, from = places.last ?? -spacing
        let count = Int(((stop - from) / spacing).rounded())
        guard count > 1 else { return }
        for k in 1..<count {
            places.append(from + (stop - from) * Double(k) / Double(count))
            isVoiced.append(false)
        }
    }

    /// One mark per period from the clearest moment of a sung stretch outwards. Each period is matched with the last one.
    private static func marks(_ x: [Float], _ rate: Double, _ trace: PitchTrace, _ a: Int, _ b: Int) -> [Double] {
        func period(at sample: Double) -> Double {
            let place = sample / rate / trace.step
            let k = min(b - 1, max(a, Int(place))), n = min(b - 1, k + 1)
            let part = min(1, max(0, place - Double(k)))
            let midi = Double(trace.midi[k]) * (1 - part) + Double(trace.midi[n]) * part
            return rate / (440 * pow(2, (midi - 69) / 12))
        }
        let from = max(0, (Double(a) - 0.5) * trace.step * rate), to = min(Double(x.count - 1), (Double(b) - 0.5) * trace.step * rate)
        guard to - from > 2 else { return [] }
        func worth(_ i: Int) -> Float { trace.level[i] + 10 * trace.clarity[i] }
        let best = (a..<b).max { worth($0) < worth($1) }!
        let start = min(to, max(from, Double(best) * trace.step * rate))
        var right = [start], left: [Double] = []
        while let next = neighbour(x, right.last!, period(at: right.last!), +1), next <= to { right.append(next) }
        while let next = neighbour(x, left.last ?? start, period(at: left.last ?? start), -1), next >= from { left.append(next) }
        return left.reversed() + right
    }

    /// The place one period away where the sound looks most like it does here.
    private static func neighbour(_ x: [Float], _ here: Double, _ period: Double, _ direction: Double) -> Double? {
        let centre = Int(here.rounded()), half = Int(period * 0.6) + 1
        let low = Int((period * 0.85).rounded(.down)), high = Int((period * 1.15).rounded(.up))
        let far = direction > 0 ? centre + high + half + 1 : centre - high - half - 1
        guard centre - half >= 0, centre + half < x.count, far >= 0, far < x.count else { return nil }
        var scores = [Double](repeating: -1, count: high - low + 3)
        return x.withUnsafeBufferPointer { p in
            var here2 = 0.0
            for n in -half...half { here2 += Double(p[centre + n]) * Double(p[centre + n]) }
            guard here2 > 0 else { return here + direction * period }
            for lag in (low - 1)...(high + 1) {
                let there = centre + Int(direction) * lag
                var dot = 0.0, there2 = 0.0
                for n in -half...half { let u = Double(p[centre + n]), v = Double(p[there + n]); dot += u * v; there2 += v * v }
                scores[lag - low + 1] = there2 > 0 ? dot / (here2 * there2).squareRoot() : -1
            }
            var best = 1
            for k in 1..<(scores.count - 1) where scores[k] > scores[best] { best = k }
            guard scores[best] > 0.2 else { return here + direction * period }
            let exact = Double(best) + DSP.parabolicOffset(scores[best - 1], scores[best], scores[best + 1])
            // `here` lies between samples, and so does its neighbour.
            return Double(centre) + direction * (Double(low - 1) + exact) + (here - Double(centre))
        }
    }

    /// Moves the marks of a sung stretch onto the pulses. The marks are one period apart already, so all of them are off by
    /// nearly the same share of a period. That share is followed slowly, or its noise would be heard as a rough voice.
    private static func centred(_ marks: [Double], on pulses: [Float], scale: Double) -> [Double] {
        guard marks.count >= 3 else { return marks }
        let bins = 48, reach = 6
        func period(_ i: Int) -> Double { i + 1 < marks.count ? marks[i + 1] - marks[i] : marks[i] - marks[i - 1] }
        // How the energy of the pulses is spread over each period.
        let spread = marks.indices.map { i -> [Float] in
            let start = marks[i] * scale, step = period(i) * scale / Double(bins)
            return (0..<bins).map { b -> Float in
                let k = Int((start + Double(b) * step).rounded())
                guard k > 0, k + 1 < pulses.count else { return 0 }
                let before = pulses[k - 1], here = pulses[k], after = pulses[k + 1]
                return before * before + 2 * here * here + after * after
            }
        }
        var shares: [Double] = []
        for i in marks.indices {
            var sum = [Float](repeating: 0, count: bins)
            for j in max(0, i - reach)...min(marks.count - 1, i + reach) { for b in 0..<bins { sum[b] += spread[j][b] } }
            let smooth = (0..<bins).map { b in (-2...2).reduce(Float(0)) { $0 + sum[PitchClass.wrap(b + $1, bins)] } }
            var share = Double(smooth.indices.max { smooth[$0] < smooth[$1] }!) / Double(bins)
            // The end of one period is the start of the next: stay close to the mark before.
            let last = shares.last ?? (share > 0.5 ? 1 : 0)
            share += (last - share).rounded()
            shares.append(share)
        }
        var out: [Double] = []
        for i in marks.indices {
            let near = max(0, i - reach)...min(marks.count - 1, i + reach)
            let place = marks[i] + near.reduce(0) { $0 + shares[$1] } / Double(near.count) * period(i)
            // With a second voice in the take the shares can run away. Time never goes back.
            if let last = out.last, place < last + 0.25 * period(i) { continue }
            out.append(place)
        }
        return out
    }
}
