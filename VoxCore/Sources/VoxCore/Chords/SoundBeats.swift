import Foundation

/// Finds the beat of a song from its sound: strums, drums and new chords (E04-REQ-07).
public enum SoundBeats {
    /// `x` is what `Listener.analysisSound` returns.
    public static func grid(_ x: [Float]) -> BeatGrid? {
        grid(x, strokes: strokes(x))
    }

    /// `strokes` are those of the same sound.
    static func grid(_ x: [Float], strokes: [(time: Double, weight: Double)]) -> BeatGrid? {
        let starts = strokes.map(\.time), weights = strokes.map(\.weight), duration = Double(x.count) / PitchTracker.analysisRate
        guard strokes.count >= 8 else { return nil }
        // Players strike more often than singers begin a note.
        let (tempo, steadiness) = BeatFinder.pulse(starts, weights, crowd: 0.7), beats = BeatFinder.follow(starts, weights, period: 60 / tempo, duration: duration)
        guard beats.count >= 8 else { return nil }
        let (perBar, first) = bars(x, beats)
        // One is kept for beats that the singer set.
        return BeatGrid(beats: beats, beatsPerBar: perBar, firstBar: first, confidence: min(0.99, max(0, (steadiness - 0.25) / 0.35)))
    }

    /// Beats at a tempo that the singer set, kept on the strokes of the players. People do not play like a clock, and nobody
    /// types a tempo to the tenth, so even beats would lie beside the music after a minute. `downbeat` is where a bar begins.
    ///
    /// From there it goes on beat by beat, both ways. A stroke near the next beat pulls it a little, and the tempo with it, but
    /// never by more than a twentieth from the one that was set.
    static func follow(_ strokes: [(time: Double, weight: Double)], beatsPerMinute: Double, beatsPerBar: Int, downbeat: Double, duration: Double) -> BeatGrid {
        let usual = 60 / beatsPerMinute, times = strokes.map(\.time)
        func walk(_ way: Double, to end: Double) -> [Double] {
            var out: [Double] = [], beat = downbeat, gap = usual
            while (end - beat) * way > 0, out.count < 20_000 {
                let next = beat + way * gap, reach = 0.18 * gap
                var pull = 0.0, best = 0.15, i = times.partition { $0 < next - reach }
                while i < times.count, times[i] <= next + reach {
                    let off = times[i] - next, fit = min(1, strokes[i].weight) * exp(-0.5 * pow(off / (0.07 * gap), 2))
                    if fit > best { best = fit; pull = off }
                    i += 1
                }
                beat = next + 0.35 * pull
                gap = min(1.05 * usual, max(0.95 * usual, gap + way * 0.08 * pull))
                out.append(beat)
            }
            return out
        }
        let before = walk(-1, to: 0), after = walk(1, to: duration)
        return BeatGrid(beats: before.reversed() + [downbeat] + (after.isEmpty ? [downbeat + usual] : after), beatsPerBar: beatsPerBar, firstBar: PitchClass.wrap(before.count, beatsPerBar), confidence: 1)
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

extension [Double] {
    /// The first place where `isBefore` is no longer true, in a rising row.
    func partition(_ isBefore: (Double) -> Bool) -> Int {
        var low = 0, high = count
        while low < high { let middle = (low + high) / 2; if isBefore(self[middle]) { low = middle + 1 } else { high = middle } }
        return low
    }
}
