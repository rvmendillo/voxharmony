import Foundation

/// Finds the sung pitch with autocorrelation and a best path through its candidates (Boersma 1993).
///
/// It listens twice. The first pass finds the singer's range. The second uses a window that fits that range, which
/// follows fast notes better and leaves little room for octave errors.
public enum PitchTracker {
    /// Sample rate of the sound it listens to.
    public static let analysisRate = 22_050.0
    static let hop = 128
    /// Range of sung pitch in Hz.
    static let lowest = 60.0, highest = 1_150.0
    static let candidates = 6

    /// `x` is mono sound at `analysisRate`.
    public static func trace(_ x: [Float]) -> PitchTrace {
        let sound = removeRumble(x)
        let first = pass(sound, floor: lowest, ceiling: highest)
        let sung = first.f0.filter { $0 > 0 }.sorted()
        guard sung.count > 20 else {
            var trace = first.trace
            trace.level = levels(sound, trace.count)
            return trace
        }
        let low = Double(sung[sung.count / 20]), high = Double(sung[sung.count * 19 / 20])
        let floor = max(lowest, low * 0.7), ceiling = min(highest, high * 1.6)
        var trace = sharpen(pass(sound, floor: floor, ceiling: ceiling), whiten(sound))
        trace.level = levels(sound, trace.count)
        return trace
    }

    /// The sound of the voice without the vowel: linear prediction finds the resonances of the mouth and takes them out.
    /// While a vowel changes, its resonances pull at the period of the raw sound. What is left here keeps the period of
    /// the vocal folds.
    static func whiten(_ x: [Float]) -> [Float] {
        let order = 18, size = 660, half = size / 2 // 30 ms
        let window = (0..<size).map { Float(0.5 - 0.5 * cos(2 * .pi * (Double($0) + 0.5) / Double(size))) }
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

    /// Loudness over 20 ms, short enough to show a new attack.
    static func levels(_ x: [Float], _ frames: Int) -> [Float] {
        let half = 220
        let window = (0...(2 * half)).map { Float(0.5 + 0.5 * cos(.pi * Double($0 - half) / Double(half + 1))) }
        return (0..<frames).map { t in
            var energy: Float = 0
            for k in max(0, half - t * hop)..<max(max(0, half - t * hop), min(window.count, x.count - t * hop + half)) {
                let v = x[t * hop - half + k]
                energy += v * v * window[k]
            }
            return 10 * log10(max(1e-12, energy / Float(half + 1)))
        }
    }

    /// Measures each frame again over only three of its own periods. The long window has settled the octave; the short
    /// one follows slides and vibrato without lag. `x` is the sound without the vowel.
    static func sharpen(_ pass: Pass, _ x: [Float]) -> PitchTrace {
        var trace = pass.trace
        var r = [Float](repeating: 0, count: 1024), windowed = r
        x.withUnsafeBufferPointer { xp in
            for t in 0..<trace.count where pass.f0[t] > 0 {
                let period = analysisRate / Double(pass.f0[t]), length = 3 * period
                let half = Int(length / 2), from = t * hop - half, count = 2 * half + 1
                guard from >= 0, from + count <= xp.count else { continue }
                let low = max(1, Int(period * 0.93) - 9), high = min(half * 2 - 2, Int(period * 1.07) + 10)
                let turn = 2 * Double.pi / length
                for i in 0..<count {
                    let taper = 0.5 + 0.5 * cos(turn * Double(i - half))
                    windowed[i] = xp[from + i] * Float(taper)
                }
                for lag in low...high {
                    var sum: Float = 0
                    for i in 0..<(count - lag) { sum += windowed[i] * windowed[i + lag] }
                    r[lag] = sum / hannOverlap(Double(lag) / length)
                }
                let first = max(low + 1, Int((period * 0.94).rounded())), last = min(high - 1, Int((period * 1.06).rounded()))
                guard first <= last, let lag = (first...last).max(by: { r[$0] < r[$1] }), lag > first, lag < last else { continue }
                let exact = refine(r, lag, from: low, to: high).0
                trace.midi[t] = Float(69 + 12 * log2(analysisRate / exact / 440))
            }
        }
        return trace
    }

    /// Autocorrelation of a Hann window, at a lag given as a share of its length.
    private static func hannOverlap(_ d: Double) -> Float {
        let turn = 2 * Double.pi * d
        let taper = 2.0 / 3 + cos(turn) / 3
        return Float((1 - d) * taper + sin(turn) / (2 * Double.pi))
    }

    struct Pass { var f0: [Float]; var trace: PitchTrace }

    static func pass(_ x: [Float], floor: Double, ceiling: Double) -> Pass {
        let rate = analysisRate
        let frames = x.count / hop + 1
        let length = Int(3 * rate / floor) | 1 // three periods of the lowest pitch
        let half = length / 2
        var size = 1024
        while size < length + Int(rate / floor) + 4 { size *= 2 }
        let maxLag = min(size / 2 - 2, Int((rate / floor).rounded(.up))), minLag = max(2, Int(rate / ceiling))
        let window = (0..<length).map { Float(0.5 - 0.5 * cos(2 * .pi * (Double($0) + 0.5) / Double(length))) }
        let fft = RealFFT(size: size)
        let bins = fft.binCount

        // Autocorrelation of the window, to divide its taper out again.
        var buffer = [Float](repeating: 0, count: size)
        for i in 0..<length { buffer[i] = window[i] }
        var windowShape = correlate(&buffer, fft, bins)
        let w0 = windowShape[0]
        for i in 0..<windowShape.count { windowShape[i] /= w0 }

        var level = [Float](repeating: -120, count: frames), peak = [Float](repeating: 0, count: frames)
        var lags = [Float](repeating: 0, count: frames * candidates), strengths = [Float](repeating: 0, count: frames * candidates)
        var counts = [Int](repeating: 0, count: frames)
        x.withUnsafeBufferPointer { xp in
            for t in 0..<frames {
                let centre = t * hop
                let from = centre - half
                var mean: Float = 0, n: Float = 0
                for i in max(0, from)..<max(max(0, from), min(x.count, from + length)) { mean += xp[i]; n += 1 }
                mean = n > 0 ? mean / n : 0
                var top: Float = 0, energy: Float = 0
                for i in 0..<size { buffer[i] = 0 }
                for i in 0..<length {
                    let k = from + i
                    let v = k >= 0 && k < x.count ? xp[k] - mean : 0
                    top = max(top, abs(v))
                    energy += v * v * window[i]
                    buffer[i] = v * window[i]
                }
                peak[t] = top
                level[t] = 10 * log10(max(1e-12, energy / Float(half)))
                guard top > 1e-5 else { continue }
                var r = correlate(&buffer, fft, bins)
                let r0 = r[0]
                guard r0 > 0 else { continue }
                for lag in 0...(maxLag + 1) { r[lag] = r[lag] / r0 / windowShape[lag] }
                // The strongest peaks, with a small preference for short periods against octave errors.
                var found: [(lag: Float, strength: Float)] = []
                for lag in minLag...maxLag where r[lag] > 0.25 && r[lag] >= r[lag - 1] && r[lag] > r[lag + 1] {
                    let (exact, value) = refine(r, lag, from: 0, to: maxLag + 1)
                    guard exact >= rate / ceiling, exact <= rate / floor else { continue }
                    found.append((Float(exact), Float(min(1, value) - 0.01 * log2(floor * exact / rate))))
                }
                found.sort { $0.strength > $1.strength }
                counts[t] = min(candidates, found.count)
                for (i, c) in found.prefix(candidates).enumerated() {
                    lags[t * candidates + i] = c.lag
                    strengths[t * candidates + i] = c.strength
                }
            }
        }
        let loud = max(1e-4, DSP.percentile(peak, 0.98))
        return bestPath(frames, lags, strengths, counts, peak: peak, loud: loud, level: level)
    }

    /// Silence, breath and consonants win when no candidate is periodic enough.
    private static func bestPath(_ frames: Int, _ lags: [Float], _ strengths: [Float], _ counts: [Int], peak: [Float], loud: Float, level: [Float]) -> Pass {
        let step = Double(hop) / analysisRate
        let scale = Float(0.01 / step)
        let jump = 0.35 * scale, change = 0.14 * scale, threshold: Float = 0.45, silence: Float = 0.02
        let states = candidates + 1 // the last one is "no pitch"
        var score = [Float](repeating: -.infinity, count: states), back = [Int8](repeating: 0, count: frames * states)
        var octave = [Float](repeating: 0, count: frames * candidates)
        for i in 0..<octave.count where lags[i] > 0 { octave[i] = log2(lags[i]) }
        for t in 0..<frames {
            var next = [Float](repeating: -.infinity, count: states)
            let quiet = threshold + max(0, 2 - (peak[t] / loud) / (silence / (1 + threshold)))
            for s in 0..<states {
                let isPitch = s < candidates
                if isPitch, s >= counts[t] { continue }
                let own = isPitch ? strengths[t * candidates + s] : quiet
                if t == 0 { next[s] = own; continue }
                var best: Float = -.infinity, from = 0
                for p in 0..<states where score[p] > -.infinity {
                    var cost: Float = 0
                    if isPitch != (p < candidates) { cost = change }
                    else if isPitch { cost = jump * abs(octave[t * candidates + s] - octave[(t - 1) * candidates + p]) }
                    let v = score[p] - cost
                    if v > best { best = v; from = p }
                }
                next[s] = best + own
                back[t * states + s] = Int8(from)
            }
            score = next
        }
        var state = score.indices.max { score[$0] < score[$1] } ?? candidates
        var f0 = [Float](repeating: 0, count: frames), clarity = f0, midi = [Float](repeating: PitchTrace.unvoiced, count: frames)
        for t in stride(from: frames - 1, through: 0, by: -1) {
            if state < candidates {
                f0[t] = Float(analysisRate) / lags[t * candidates + state]
                midi[t] = 69 + 12 * log2(f0[t] / 440)
                clarity[t] = min(1, max(0, strengths[t * candidates + state]))
            }
            state = Int(back[t * states + state])
        }
        return Pass(f0: f0, trace: PitchTrace(step: step, midi: midi, clarity: clarity, level: level))
    }

    /// Autocorrelation through the power spectrum. The result has `size / 2 + 1` lags.
    private static func correlate(_ x: inout [Float], _ fft: RealFFT, _ bins: Int) -> [Float] {
        let (re, im) = fft.forward(x)
        let size = fft.size
        for k in 0..<bins {
            let p = re[k] * re[k] + im[k] * im[k]
            x[k] = p
            if k > 0, k < size / 2 { x[size - k] = p }
        }
        return fft.forward(x).re
    }

    /// Exact place and height of a peak: a parabola first, then a band-limited search around it.
    private static func refine(_ r: [Float], _ lag: Int, from low: Int, to high: Int) -> (Double, Double) {
        func value(_ at: Double) -> Double {
            let centre = Int(at.rounded(.down)), depth = min(12, centre - low, high - centre)
            guard depth > 0 else { return -.infinity }
            var sum = 0.0
            for k in (centre - depth + 1)...(centre + depth) {
                let d = at - Double(k)
                if abs(d) < 1e-9 { return Double(r[k]) }
                sum += Double(r[k]) * sin(.pi * d) / (.pi * d) * (0.5 + 0.5 * cos(.pi * d / Double(depth)))
            }
            return sum
        }
        var best = Double(lag) + DSP.parabolicOffset(Double(r[lag - 1]), Double(r[lag]), Double(r[lag + 1]))
        var width = 0.25, top = value(best)
        while width > 0.002 {
            let a = value(best - width), b = value(best + width)
            if a > top { best -= width; top = a } else if b > top { best += width; top = b } else { width /= 2 }
        }
        return (best, top)
    }

    /// Takes out handling noise and mains hum below the lowest sung note.
    static func removeRumble(_ x: [Float]) -> [Float] {
        let w = 2 * Double.pi * 50 / analysisRate, q = 0.7071
        let alpha = sin(w) / (2 * q), c = cos(w), a0 = 1 + alpha
        let b0 = (1 + c) / 2 / a0, b1 = -(1 + c) / a0, a1 = -2 * c / a0, a2 = (1 - alpha) / a0
        var x1 = 0.0, x2 = 0.0, y1 = 0.0, y2 = 0.0
        return x.map { v in
            let v = Double(v), y = b0 * v + b1 * x1 + b0 * x2 - a1 * y1 - a2 * y2
            x2 = x1; x1 = v; y2 = y1; y1 = y
            return Float(y)
        }
    }
}
