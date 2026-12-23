import Foundation

/// Finds the beat of a song from its sound: strums, drums and new chords (E04-REQ-07).
public enum SoundBeats {
    /// `x` is what `Listener.analysisSound` returns.
    public static func grid(_ x: [Float]) -> BeatGrid? {
        let strokes = strokes(x), starts = strokes.map(\.time), weights = strokes.map(\.weight), duration = Double(x.count) / PitchTracker.analysisRate
        guard strokes.count >= 8 else { return nil }
        // Players strike more often than singers begin a note.
        let (tempo, steadiness) = BeatFinder.pulse(starts, weights, crowd: 0.7), beats = BeatFinder.follow(starts, weights, period: 60 / tempo, duration: duration)
        guard beats.count >= 8 else { return nil }
        let (perBar, first) = bars(x, beats)
        return BeatGrid(beats: beats, beatsPerBar: perBar, firstBar: first, confidence: min(1, max(0, (steadiness - 0.25) / 0.35)))
    }

    /// Moments where the sound of several bands rises, with how much.
    static func strokes(_ x: [Float]) -> [(time: Double, weight: Double)] {
        let rate = PitchTracker.analysisRate, hop = 256, size = 1_024
        let s = DSP.stft(x, sampleRate: rate, nFFT: size, hop: hop, power: true)
        guard s.frames > 4 else { return [] }
        let bands = DSP.applyFilterbank(s, DSP.melFilterbank(sampleRate: rate, nFFT: size, nMels: 32, fMin: 40, fMax: 8_000))
        let top = bands.reduce(Float(1e-9)) { max($0, $1.max() ?? 0) }, floor = top * 1e-5
        let loud = bands.map { row in row.map { log($0 + floor) } }
        var rise = [Double](repeating: 0, count: loud.count)
        for t in 2..<loud.count {
            var sum: Float = 0
            for b in loud[t].indices { sum += max(0, loud[t][b] - max(loud[t - 1][b], loud[t - 2][b])) }
            rise[t] = Double(sum) / Double(loud[t].count)
        }
        // A stroke stands out from its surroundings.
        var out: [(time: Double, weight: Double)] = []
        for t in 2..<(rise.count - 2) where rise[t] >= rise[t - 1] && rise[t] > rise[t + 1] && rise[t] >= rise[t - 2] && rise[t] >= rise[t + 2] {
            let around = rise[max(0, t - 20)..<min(rise.count, t + 20)], mean = around.reduce(0, +) / Double(around.count)
            if rise[t] > 1.3 * mean + 0.05 { out.append((Double(t * hop) / rate, min(3, rise[t]))) }
        }
        return out
    }

    /// Chords change where bars begin, so the metre and the first beat are those with the most change in the sound.
    private static func bars(_ x: [Float], _ beats: [Double]) -> (Int, Int) {
        let colours = SoundChords.colours(x, edges: beats)
        guard colours.count > 8 else { return (4, 0) }
        let change = colours.indices.map { t -> Double in
            guard t > 0 else { return 0 }
            return zip(colours[t], colours[t - 1]).reduce(0) { $0 + abs($1.0 - $1.1) }
        }
        let mean = change.reduce(0, +) / Double(change.count)
        var best = (score: -Double.infinity, perBar: 4, first: 0)
        for (perBar, liking) in [(4, 0.15), (3, 0.0)] {
            for first in 0..<perBar {
                let on = stride(from: first, to: change.count, by: perBar).map { change[$0] }
                let score = on.reduce(0, +) / Double(max(1, on.count)) / max(1e-9, mean) + liking
                if score > best.score { best = (score, perBar, first) }
            }
        }
        return (best.perBar, best.first)
    }
}
