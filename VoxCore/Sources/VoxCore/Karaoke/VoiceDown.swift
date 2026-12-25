import Foundation

/// Turns down what stands in the middle of a stereo song, which is where singers usually are (E11-REQ-02).
///
/// It compares both sides, frequency by frequency. What is the same on both sides goes, what differs stays. A bass drum and a
/// bass stand in the middle too, so everything low stays as it is. This cannot tell a voice from another sound in the middle,
/// and the room around a voice remains.
public enum VoiceDown {
    static let size = 4_096
    static let hop = 1_024
    /// Below the first the middle stays, above the second it goes. Between them it fades.
    static let low = (110.0, 180.0)

    /// How much of a song differs between its sides, 0 to 1. A song with nearly none of it is mono, and would only get silent.
    public static func width(_ song: AudioSamples) -> Double {
        guard song.channelCount > 1 else { return 0 }
        var side = 0.0, all = 0.0
        let l = song.channels[0], r = song.channels[1]
        for i in stride(from: 0, to: min(l.count, r.count), by: 7) {
            let a = Double(l[i]), b = Double(r[i])
            side += (a - b) * (a - b) / 2; all += a * a + b * b
        }
        return all > 0 ? min(1, side / all) : 0
    }

    public static func isPossible(_ song: AudioSamples) -> Bool { width(song) > 0.005 }

    /// Returns nil when `stop` is raised. A song without two different sides comes back as it is.
    public static func process(_ song: AudioSamples, stop: StopSign? = nil) -> AudioSamples? {
        guard isPossible(song) else { return song }
        let n = size, count = song.frameCount, fft = ComplexFFT(size: n), left = song.channels[0], right = song.channels[1]
        let window = (0..<n).map { i in sin(Double.pi * (Double(i) + 0.5) / Double(n)) }
        // Four windows overlap everywhere. The square of a sine adds up to two.
        let scale = 0.5
        let keep = (0...n / 2).map { k -> Double in
            let hz = Double(k) * song.sampleRate / Double(n)
            return min(1, max(0, 1 - (hz - low.0) / (low.1 - low.0)))
        }
        var outL = [Float](repeating: 0, count: count), outR = outL
        var re = [Double](repeating: 0, count: n), im = re, gains = [Double](repeating: 1, count: n / 2 + 1)
        var start = hop - n, round = 0
        while start < count {
            if round & 63 == 0, stop?.isUp == true { return nil }
            round += 1
            for i in 0..<n {
                let at = start + i, isInside = at >= 0 && at < count
                re[i] = isInside ? Double(left[at]) * window[i] : 0
                im[i] = isInside ? Double(right[at]) * window[i] : 0
            }
            // Both sides go through one transform: left as the real part, right as the imaginary one.
            fft.transform(re: &re, im: &im)
            for k in 0...n / 2 {
                let m = (n - k) & (n - 1)
                let lr = (re[k] + re[m]) / 2, li = (im[k] - im[m]) / 2, rr = (im[k] + im[m]) / 2, ri = (re[m] - re[k]) / 2
                let all = lr * lr + li * li + rr * rr + ri * ri, side = (lr - rr) * (lr - rr) + (li - ri) * (li - ri)
                let gone = all > 1e-20 ? max(0, 1 - side / all) : 0
                let gain = 1 - gone * (1 - keep[k])
                // It falls at once and comes back slowly, which avoids the sound of water.
                gains[k] = min(gain, gains[k] + 0.25)
            }
            for k in 0...n / 2 {
                let m = (n - k) & (n - 1)
                re[k] *= gains[k]; im[k] *= gains[k]
                if m != k { re[m] *= gains[k]; im[m] *= gains[k] }
            }
            fft.transform(re: &re, im: &im, inverse: true)
            for i in max(0, -start)..<max(max(0, -start), min(n, count - start)) {
                outL[start + i] += Float(re[i] * window[i] * scale); outR[start + i] += Float(im[i] * window[i] * scale)
            }
            start += hop
        }
        return AudioSamples(sampleRate: song.sampleRate, channels: [outL, outR])
    }
}
