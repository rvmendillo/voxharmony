import Foundation

/// Sings a recording again at other pitches with the same vowels and timing (pitch-synchronous overlap-add on the
/// excitation of the voice, AD-9).
///
/// A voice is a row of pulses from the vocal folds that ring in the mouth. For every period this takes the pulse apart from
/// the resonances of the mouth, lays the pulse down at its new place, and lets it ring there as it would have in the
/// singer's mouth. Closer together sounds higher, further apart lower. The resonances, which carry the vowel, stay.
public struct VoiceShifter: Sendable {
    let x: [Float]
    let sampleRate: Double
    let marks: PeriodMarks

    /// When it is told to stop, the shifter is of no use.
    public init(_ x: [Float], sampleRate: Double, trace: PitchTrace, stop: StopSign? = nil) {
        self.x = x
        self.sampleRate = sampleRate
        marks = PeriodMarks.find(x, sampleRate: sampleRate, trace: trace, stop: stop)
    }

    public var frameCount: Int { x.count }

    /// What to do at one moment of the output.
    public struct Move {
        /// Semitones up or down.
        public var interval: Double
        /// Seconds by which this voice is late.
        public var delay: Double
        /// Above 1 for a smaller head.
        public var formant: Double

        public init(interval: Double, delay: Double = 0, formant: Double = 1) {
            self.interval = interval; self.delay = delay; self.formant = formant
        }
    }

    /// Sings the whole recording again. `restLevel` is the level of sounds without a clear pitch, such as an s or a breath.
    /// Returns an empty stem when it is told to stop.
    public func sing(restLevel: Float, stop: StopSign? = nil, _ move: (Double) -> Move) -> [Float] {
        var out = [Float](repeating: 0, count: x.count)
        let places = marks.places
        guard places.count > 2 else { return out }
        var ring = Ring(sampleRate: sampleRate)
        var at = places[0], j = 0, wasVoiced = false
        while at < Double(x.count) {
            if stop?.isUp == true { return [] }
            let m = move(at / sampleRate)
            let wanted = at - m.delay * sampleRate
            while j + 1 < places.count, abs(places[j + 1] - wanted) <= abs(places[j] - wanted) { j += 1 }
            while j > 0, abs(places[j - 1] - wanted) < abs(places[j] - wanted) { j -= 1 }
            let left = j > 0 ? places[j] - places[j - 1] : places[1] - places[0]
            let right = j + 1 < places.count ? places[j + 1] - places[j] : left
            if marks.isVoiced[j] {
                let ratio = pow(2, m.interval / 12)
                if ring.mark != j { ring.strike(x, mark: j, at: places[j], left: left, right: right) }
                ring.add(to: &out, at: at, formant: m.formant, gain: Float(pow(ratio, -0.5)))
                at += right / ratio
            } else {
                // After a sung sound the output lies between two marks. A consonant starts again at its own place.
                if wasVoiced { at = places[j] + m.delay * sampleRate }
                copy(from: places[j], left, right, formant: m.formant, gain: restLevel, to: at, into: &out)
                at += right
            }
            wasVoiced = marks.isVoiced[j]
        }
        return out
    }

    /// Adds a stretch of the recording as it is, softly cut on both sides.
    private func copy(from place: Double, _ left: Double, _ right: Double, formant: Double, gain: Float, to at: Double, into out: inout [Float]) {
        let first = max(0, Int((at - left).rounded(.up))), last = min(out.count - 1, Int((at + right).rounded(.down)))
        guard first <= last else { return }
        x.withUnsafeBufferPointer { p in
            out.withUnsafeMutableBufferPointer { o in
                for n in first...last {
                    let d = Double(n) - at, share = d < 0 ? d / left : d / right
                    let weight = gain * Float(DSP.arch(share))
                    o[n] += weight * Kernel.read(p, place + d * formant)
                }
            }
        }
    }
}

/// Tells work on other threads that nobody waits for it any more.
public final class StopSign: @unchecked Sendable {
    private let lock = NSLock()
    private var isRaised = false
    public init() {}
    public var isUp: Bool { lock.lock(); defer { lock.unlock() }; return isRaised }
    public func raise() { lock.lock(); isRaised = true; lock.unlock() }
}

/// One period of a voice: its pulse, ringing on its own in the mouth it was sung with.
private struct Ring {
    /// The period that is loaded.
    private(set) var mark = -1

    private let order: Int
    private let sampleRate: Double
    /// Longest time that a resonance is followed.
    private let tail: Int
    private static let emphasis = 0.97

    private var frame: [Float] = []
    /// Prediction filter: the inverse of the mouth. Newest sample first.
    private var filter: [Double]
    private var sound: [Double] = []
    private var ringing: [Float] = []
    private var length = 0
    /// Where the middle of the period is in `ringing`.
    private var centre = 0.0

    init(sampleRate: Double) {
        self.sampleRate = sampleRate
        order = min(64, max(8, Int((0.8 * sampleRate / 1_000).rounded()) + 1))
        tail = Int(0.03 * sampleRate)
        filter = [Double](repeating: 0, count: order + 2)
    }

    /// Loads the period around `place`.
    mutating func strike(_ x: [Float], mark: Int, at place: Double, left: Double, right: Double) {
        self.mark = mark
        findMouth(x, Int(place.rounded()), period: (left + right) / 2)
        let first = Int((place - left).rounded(.up)), pulse = max(1, Int((place + right).rounded(.down)) - first + 1), total = pulse + tail
        if sound.count < total { sound = [Double](repeating: 0, count: total); ringing = [Float](repeating: 0, count: total) }
        centre = place - Double(first)
        length = total
        let taps = filter.count
        x.withUnsafeBufferPointer { x in
            filter.withUnsafeBufferPointer { a in
                sound.withUnsafeMutableBufferPointer { y in
                    var loudest = 0.0, recent = 0.0
                    for i in 0..<total {
                        var v = 0.0
                        if i < pulse {
                            let k = first + i
                            if k >= taps, k < x.count {
                                for q in 0..<taps { v += a[q] * Double(x[k - q]) }
                            } else {
                                for q in 0..<taps where k - q >= 0 && k - q < x.count { v += a[q] * Double(x[k - q]) }
                            }
                            let d = Double(i) - centre
                            v *= DSP.arch(d < 0 ? d / left : d / right)
                        }
                        // The pulse rings: each sample also holds what the resonances kept of the ones before.
                        if i >= taps {
                            var sum = SIMD4<Double>.zero, q = 1
                            while q + 3 < taps {
                                let k = i - q
                                let weights = SIMD4<Double>(a[q], a[q + 1], a[q + 2], a[q + 3])
                                let past = SIMD4<Double>(y[k], y[k - 1], y[k - 2], y[k - 3])
                                sum += weights * past
                                q += 4
                            }
                            v -= sum.sum()
                            while q < taps { v -= a[q] * y[i - q]; q += 1 }
                        } else if i > 0 {
                            for q in 1...i { v -= a[q] * y[i - q] }
                        }
                        y[i] = v
                        recent = max(recent, abs(v))
                        if i % 64 == 63 {
                            loudest = max(loudest, recent)
                            // 60 dB down nobody hears it any more.
                            if i > pulse, recent < 0.001 * loudest { length = i + 1; break }
                            recent = 0
                        }
                    }
                }
            }
        }
        let fade = min(length, Int(0.004 * sampleRate))
        for i in 0..<length { ringing[i] = Float(sound[i]) }
        for i in 0..<fade { ringing[length - 1 - i] *= Float(i) / Float(fade) }
    }

    func add(to out: inout [Float], at: Double, formant: Double, gain: Float) {
        let first = max(0, Int((at - centre / formant).rounded(.up)))
        let last = min(out.count - 1, Int((at + (Double(length - 1) - centre) / formant).rounded(.down)))
        guard first <= last else { return }
        ringing.withUnsafeBufferPointer { p in
            let p = UnsafeBufferPointer(rebasing: p[0..<length])
            out.withUnsafeMutableBufferPointer { o in
                for n in first...last { o[n] += gain * Kernel.read(p, centre + (Double(n) - at) * formant) }
            }
        }
    }

    /// Linear prediction over a few periods. The spectrum is smoothed by a quarter of the pitch first, so that the filter
    /// follows the resonances and not the overtones between them.
    private mutating func findMouth(_ x: [Float], _ centre: Int, period: Double) {
        let half = Int(max(0.012 * sampleRate, 2 * period)), size = 2 * half + 1
        if frame.count < size { frame = [Float](repeating: 0, count: size) }
        let turn = Double.pi / Double(half + 1)
        for i in 0..<size {
            let k = centre + i - half
            guard k > 0, k < x.count else { frame[i] = 0; continue }
            frame[i] = Float((Double(x[k]) - Ring.emphasis * Double(x[k - 1])) * (0.5 + 0.5 * cos(turn * Double(i - half))))
        }
        var r = [Double](repeating: 0, count: order + 1)
        frame.withUnsafeBufferPointer { f in
            for lag in 0...order {
                var sum = SIMD8<Float>.zero, i = lag
                while i + 7 < size {
                    let a = UnsafeRawPointer(f.baseAddress! + i).loadUnaligned(as: SIMD8<Float>.self)
                    let b = UnsafeRawPointer(f.baseAddress! + i - lag).loadUnaligned(as: SIMD8<Float>.self)
                    sum += a * b
                    i += 8
                }
                var rest = sum.sum()
                while i < size { rest += f[i] * f[i - lag]; i += 1 }
                r[lag] = Double(rest)
            }
        }
        for q in filter.indices { filter[q] = 0 }
        filter[0] = 1
        guard r[0] > 1e-9 else { return }
        let width = 2 * Double.pi * 0.25 / period
        for lag in 1...order { r[lag] *= exp(-0.5 * (width * Double(lag)) * (width * Double(lag))) }
        r[0] *= 1.000_1
        // Levinson and Durbin's recursion.
        var a = [Double](repeating: 0, count: order + 1), b = a, error = r[0]
        a[0] = 1
        for i in 1...order {
            var k = -r[i]
            for j in 1..<i { k -= a[j] * r[i - j] }
            k /= error
            b = a
            for j in 1..<i { a[j] = b[j] + k * b[i - j] }
            a[i] = k
            error *= 1 - k * k
        }
        // The emphasis belongs to the filter too.
        for i in 0...order { filter[i] = a[i] - (i > 0 ? Ring.emphasis * a[i - 1] : 0) }
        filter[order + 1] = -Ring.emphasis * a[order]
    }
}

/// Reads a sound between its samples.
enum Kernel {
    static let taps = 8, phases = 256
    private static let table: [Float] = {
        var t = [Float](repeating: 0, count: (phases + 1) * taps)
        for k in 0...phases {
            let f = Double(k) / Double(phases)
            var row = (0..<taps).map { i -> Double in
                let d = Double(i - taps / 2 + 1) - f
                let angle = Double.pi * d, sinc = abs(d) < 1e-12 ? 1 : sin(angle) / angle
                return sinc * DSP.arch(d / Double(taps / 2))
            }
            let sum = row.reduce(0, +)
            row = row.map { $0 / sum }
            for i in 0..<taps { t[k * taps + i] = Float(row[i]) }
        }
        return t
    }()

    @inline(__always)
    static func read(_ x: UnsafeBufferPointer<Float>, _ place: Double) -> Float {
        let base = Int(place.rounded(.down))
        let row = Int((place - Double(base)) * Double(phases) + 0.5) * taps
        let from = base - taps / 2 + 1
        return table.withUnsafeBufferPointer { t in
            if from >= 0, from + taps <= x.count {
                let a = UnsafeRawPointer(x.baseAddress! + from).loadUnaligned(as: SIMD8<Float>.self)
                let b = UnsafeRawPointer(t.baseAddress! + row).loadUnaligned(as: SIMD8<Float>.self)
                return (a * b).sum()
            }
            var sum: Float = 0
            for i in 0..<taps where from + i >= 0 && from + i < x.count { sum += x[from + i] * t[row + i] }
            return sum
        }
    }
}
