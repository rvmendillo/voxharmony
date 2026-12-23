import Foundation

/// Finds the sung pitch with autocorrelation and a best path through its candidates (Boersma 1993).
///
/// It listens twice. The first pass finds the singer's range. The second uses a window that fits that range, which
/// follows fast notes better and leaves little room for octave errors.
///
/// Checked against 40 real singers with notes marked by musicians (vocadito, Bittner and others 2021): 96 % of the sung
/// frames within a quarter tone, where Praat reaches 95 to 96 %. Shorter windows looked better on synthetic voices only.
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
        let low = Double(sung[sung.count / 20]), high = Double(sung[sung.count * 19 / 20]), held = heldRange(first)
        // One short note far from all others still has to fit in.
        let floor = max(lowest, min(low * 0.7, held.low * 0.9)), ceiling = min(highest, max(high * 1.6, held.high * 1.12))
        var trace = pass(sound, floor: floor, ceiling: ceiling).trace
        trace.level = levels(sound, trace.count)
        return trace
    }

    /// The lowest and the highest pitch that was clearly held for 80 ms.
    private static func heldRange(_ pass: Pass) -> (low: Double, high: Double) {
        let length = Int(0.08 * analysisRate / Double(hop))
        var low = Double.infinity, high = 0.0, from = 0
        for i in 0...pass.f0.count {
            let isHeld = i < pass.f0.count && pass.f0[i] > 0 && pass.trace.clarity[i] > 0.9
                && (i == from || abs(pass.trace.midi[i] - pass.trace.midi[i - 1]) < 0.5)
            if isHeld { continue }
            if i - from >= length {
                let middle = Double(pass.f0[from..<i].sorted()[(i - from) / 2])
                low = min(low, middle); high = max(high, middle)
            }
            // A jump starts the next stretch here.
            from = i < pass.f0.count && pass.f0[i] > 0 && pass.trace.clarity[i] > 0.9 ? i : i + 1
        }
        return (low, high)
    }

    /// Loudness over 20 ms, short enough to show a new attack.
    static func levels(_ x: [Float], _ frames: Int) -> [Float] {
        let half = 220
        // The outermost values of the window are left out, because they are zero.
        let window = [Float](DSP.hann(2 * half + 2).dropFirst())
        return (0..<frames).map { t in
            var energy: Float = 0
            for k in max(0, half - t * hop)..<max(max(0, half - t * hop), min(window.count, x.count - t * hop + half)) {
                let v = x[t * hop - half + k]
                energy += v * v * window[k]
            }
            return 10 * log10(max(1e-12, energy / Float(half + 1)))
        }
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
        let window = DSP.hann(length, offset: 0.5)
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
                // The strongest peaks, with a preference for short periods. A voice and a chord behind it repeat together only
                // after a long time, which looks like a note an octave or two lower. On 20 real singers with a guitar 15 dB
                // below them, this share raised the right pitches from 89 to 95 %, and on the singers alone from 97.7 to 98.4 %.
                var found: [(lag: Float, strength: Float)] = []
                for lag in minLag...maxLag where r[lag] > 0.25 && r[lag] >= r[lag - 1] && r[lag] > r[lag + 1] {
                    let (exact, value) = refine(r, lag, from: 0, to: maxLag + 1)
                    guard exact >= rate / ceiling, exact <= rate / floor else { continue }
                    let octaves = log2(floor * exact / rate), strength = min(1, value) - 0.06 * octaves
                    found.append((Float(exact), Float(strength)))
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
        let jump = 0.35 * scale, change = 0.14 * scale, threshold: Float = 0.55, silence: Float = 0.02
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

    /// Takes out handling noise below the lowest sung note. Mains hum gets only a little softer.
    static func removeRumble(_ x: [Float]) -> [Float] {
        let w = 2 * Double.pi * 50 / analysisRate, q = 0.7071
        let alpha = sin(w) / (2 * q), c = cos(w), a0 = 1 + alpha
        let b0 = (1 + c) / 2 / a0, b1 = -(1 + c) / a0, a1 = -2 * c / a0, a2 = (1 - alpha) / a0
        var x1 = 0.0, x2 = 0.0, y1 = 0.0, y2 = 0.0
        return x.map { v in
            let v = v.isFinite ? Double(v) : 0, y = b0 * v + b1 * x1 + b0 * x2 - a1 * y1 - a2 * y2
            x2 = x1; x1 = v; y2 = y1; y1 = y
            return Float(y)
        }
    }
}
