import Foundation

/// Reads chords from sound that holds them: a song, a guitar, a piano or several voices (E04-REQ-07, 12).
///
/// It looks at how strongly each pitch class sounds, in all registers and in the bass, and weighs that for each of the 24
/// major and minor chords. The weights were learned from 180 guitar recordings (GuitarSet, CC BY 4.0) and 48 songs for
/// voice and piano (Schubert Winterreise Dataset, CC BY 3.0), see THIRD_PARTY_NOTICES. On pieces that were left out, the
/// chord is right for 80 % of the time with a guitar and for 62 % with voice and piano; without the notes of the Basic
/// Pitch model for 75 and 59 %.
public enum SoundChords {
    /// `x` is what `Listener.analysisSound` returns. `notes` are the note strengths of the Basic Pitch model for the same
    /// sound, `BasicPitch.noteBins` for each of its frames. With `beats`, chords change only there.
    public static func read(_ x: [Float], notes: [Float]? = nil, beats: [Double]? = nil) -> [ChordSpan] {
        let duration = Double(x.count) / PitchTracker.analysisRate, edges = edges(beats, duration)
        guard edges.count > 1, x.contains(where: { $0 != 0 }) else { return [] }
        let model = notes.map { fromNotes($0, edges) }, spectrum = fromSpectrum(x, edges), weights = model == nil ? alone : both
        let fits = spectrum.indices.map { t -> [Double] in weights.fits(spectrum[t].evidence + (model?[t].evidence ?? [])) }
        let best = ChordPath(fits: fits, moves: { _ in moves }, first: none, last: none).best()
        // Stretches that follow each other are not independent, so the model is surer than it should be. With two thirds of
        // its certainty, chords that get 80 % are right in four of five cases.
        let modest = fits.map { row in row.map { 0.65 * $0 } }
        let chances = ChordPath(fits: modest, moves: { _ in modestMoves }, first: none, last: none).chances()
        let loudness = loudness(x, edges), quiet = 0.01 * (loudness.max() ?? 0)
        var out: [ChordSpan] = [], from = 0
        for t in best.indices {
            let isSilent = loudness[t] <= quiet, isLast = t + 1 == best.count
            if !isLast, best[t + 1] == best[t], (loudness[t + 1] <= quiet) == isSilent { continue }
            var chord: Chord? = nil
            if !isSilent { chord = coloured(chords[best[t]], model.map { $0[from...t] }) }
            var sure = 0.0
            for k in from...t { sure += chances[k][best[t]] }
            out.append(ChordSpan(start: edges[from], end: edges[t + 1], chord: chord, confidence: isSilent ? 1 : sure / Double(t - from + 1)))
            from = t + 1
        }
        return out
    }

    /// How strongly each pitch class sounds in every `step` seconds, without what sounds all the time.
    static func colours(_ x: [Float], step: Double) -> [[Double]] {
        let count = Int(Double(x.count) / PitchTracker.analysisRate / step)
        guard count > 0 else { return [] }
        let all = fromSpectrum(x, (0...count).map { Double($0) * step }).map(\.all)
        let usual = (0..<12).map { pc in all.reduce(0) { $0 + $1[pc] } / Double(count) }
        return all.map { row in zip(row, usual).map { $0 - 0.7 * $1 } }
    }

    /// The same between two times and the next, as it is.
    static func colours(_ x: [Float], edges: [Double]) -> [[Double]] { fromSpectrum(x, edges).map { $0.all } }

    // MARK: Time

    /// Beats that are too short are taken in twos, long ones in halves. Without beats, about three steps a second.
    private static func edges(_ beats: [Double]?, _ duration: Double) -> [Double] {
        guard let beats, beats.count > 3 else {
            let steps = max(1, Int((duration / 0.37).rounded()))
            return (0...steps).map { duration * Double($0) / Double(steps) }
        }
        let gap = (beats[beats.count - 1] - beats[0]) / Double(beats.count - 1)
        var out = [0.0]
        for (i, beat) in beats.enumerated() {
            if gap > 0.32 || i % 2 == 0 { out.append(beat) }
            if gap > 0.9, i + 1 < beats.count { out.append((beat + beats[i + 1]) / 2) }
        }
        out.append(duration)
        return out.reduce(into: []) { if $1 >= 0, $1 <= duration, $1 - ($0.last ?? -1) > 0.12 { $0.append($1) } }
    }

    private static func loudness(_ x: [Float], _ edges: [Double]) -> [Float] {
        zip(edges, edges.dropFirst()).map { from, to in
            let a = min(x.count, Int(from * PitchTracker.analysisRate)), b = min(x.count, Int(to * PitchTracker.analysisRate))
            var sum: Float = 0
            for i in a..<b { sum += x[i] * x[i] }
            return (sum / Float(max(1, b - a))).squareRoot()
        }
    }

    // MARK: Evidence

    /// How strongly each pitch class sounds in all registers and in the bass. The strongest has 1.
    private struct Colour {
        var all = [Double](repeating: 0, count: 12), bass = [Double](repeating: 0, count: 12)
        var evidence: [Double] { all + bass }

        static func mean(_ frames: ArraySlice<Colour>) -> Colour {
            var sum = Colour()
            for frame in frames { for i in 0..<12 { sum.all[i] += frame.all[i]; sum.bass[i] += frame.bass[i] } }
            func scaled(_ v: [Double]) -> [Double] { let top = v.max()!; return top > 1e-6 ? v.map { $0 / top } : v }
            return Colour(all: scaled(sum.all), bass: scaled(sum.bass))
        }

        /// `time` tells when a frame sounds.
        static func stretches(_ frames: [Colour], _ edges: [Double], time: (Int) -> Double) -> [Colour] {
            var out: [Colour] = [], at = 0
            for end in edges.dropFirst() {
                let from = at
                while at < frames.count, time(at) < end { at += 1 }
                // A stretch that is shorter than a frame takes the one before it.
                out.append(mean(at > from ? frames[from..<at] : frames[max(0, min(from, frames.count) - 1)..<min(from, frames.count)]))
            }
            return out
        }
    }

    /// Peaks of a long spectrum, so that two notes a semitone apart stay apart.
    private static func fromSpectrum(_ x: [Float], _ edges: [Double]) -> [Colour] {
        let rate = PitchTracker.analysisRate, size = 8_192, hop = 2_048, s = DSP.stft(x, sampleRate: rate, nFFT: size, hop: hop)
        let frames = (0..<s.frames).map { t -> Colour in
            var out = Colour()
            for k in 15..<750 where s[t, k] > s[t, k - 1] && s[t, k] >= s[t, k + 1] { // 40 to 2000 Hz
                let place = Double(k) + DSP.parabolicOffset(Double(s[t, k - 1]), Double(s[t, k]), Double(s[t, k + 1])), hz = place * rate / Double(size)
                let midi = 69 + 12 * log2(hz / 440), near = midi.rounded()
                // Far from a piano key: noise or a slide.
                let trust = max(0, 1 - 2 * abs(midi - near)), strength = Double(s[t, k]).squareRoot() * trust, pc = PitchClass.of(Int(near))
                if hz < 220 { out.bass[pc] += strength }
                if hz > 110 { out.all[pc] += strength }
            }
            return out
        }
        return Colour.stretches(frames, edges) { i in Double(i * hop) / rate }
    }

    private static func fromNotes(_ notes: [Float], _ edges: [Double]) -> [Colour] {
        let bins = BasicPitch.noteBins
        let frames = (0..<notes.count / bins).map { t -> Colour in
            var out = Colour(), below = 0.0
            for i in 0..<bins where notes[t * bins + i] > 0.15 {
                let strength = Double(notes[t * bins + i]), pc = PitchClass.of(BasicPitch.midiOffset + i)
                out.all[pc] += strength
                // The bass is what sounds with nothing below it.
                out.bass[pc] += strength * exp(-2.5 * below)
                below += strength
            }
            return out
        }
        return Colour.stretches(frames, edges, time: BasicPitch.frameTime)
    }

    /// The model hears single notes, and with them sevenths and chords without a third. The spectrum cannot tell these from
    /// overtones, so without the model it stays with major and minor.
    private static func coloured(_ plain: Chord, _ heard: ArraySlice<Colour>?) -> Chord {
        guard let heard else { return plain }
        let sum = Colour.mean(heard).all
        func strength(_ step: Int) -> Double { sum[PitchClass.of(plain.root + step)] }
        let isMajor = plain.kind == .major, third = strength(isMajor ? 4 : 3)
        if !isMajor, strength(6) > 0.3, strength(7) < 0.15 { return Chord(plain.root, strength(10) > 0.25 ? .halfDiminished : .diminished) }
        if third < 0.12, strength(5) > 0.3, strength(7) > 0.3 { return Chord(plain.root, .sus4) }
        if third < 0.12, strength(2) > 0.3, strength(7) > 0.3 { return Chord(plain.root, .sus2) }
        if strength(10) > 0.25, strength(10) > strength(11) { return Chord(plain.root, isMajor ? .dominant7 : .minor7) }
        if isMajor, strength(11) > 0.25 { return Chord(plain.root, .major7) }
        return plain
    }

    // MARK: Weights

    /// Twelve major chords, then twelve minor ones.
    private static let chords = [Chord.Kind.major, .minor].flatMap { kind in (0..<12).map { Chord($0, kind) } }
    private static let none = [Double](repeating: 0, count: 24)
    /// A chord usually stays for more than one stretch.
    private static let moves: [[Double]] = (0..<24).map { a in (0..<24).map { b -> Double in a == b ? 0 : -4 } }

    private static let modestMoves: [[Double]] = moves.map { row in row.map { 0.65 * $0 } }

    /// What speaks for a chord, for steps above its root: rows of twelve for all registers and the bass.
    private struct Weights {
        let major: [Double], minor: [Double], plainMajor: Double

        init(plainMajor: Double, major: String, minor: String) {
            func numbers(_ text: String) -> [Double] { text.split { $0 == " " || $0 == "\n" }.map { Double($0)! } }
            self.major = numbers(major); self.minor = numbers(minor); self.plainMajor = plainMajor
        }

        /// How well each chord fits, as a logarithm.
        func fits(_ evidence: [Double]) -> [Double] {
            [(major, plainMajor), (minor, -plainMajor)].flatMap { weights, liking in
                (0..<12).map { root -> Double in
                    var sum = liking
                    for i in weights.indices { sum += weights[i] * evidence[i - i % 12 + (i + root) % 12] }
                    return sum
                }
            }
        }
    }

    /// For the spectrum alone.
    private static let alone = Weights(plainMajor: 0.70,
        major: """
             2.22 -0.98 -0.27 -3.73  3.63 -0.95 -2.02  3.27 -1.21 -1.33  1.00  0.55
             1.90 -0.75 -0.38  0.15 -0.51  0.14  0.35  0.46 -0.59 -1.45 -0.04  0.11
            """,
        minor: """
             3.11 -1.65 -0.25  3.02 -2.11 -1.61 -1.33  4.42 -1.99 -1.42  0.72 -1.10
             1.88 -0.90  0.05 -0.53  0.03  0.45  0.61  0.65 -0.68 -0.15 -0.49 -0.30
            """)

    /// For the spectrum, then the notes of the model.
    private static let both = Weights(plainMajor: 0.68,
        major: """
             1.13 -0.20 -0.29 -2.36  1.71 -0.07 -0.91  1.14 -0.28 -0.13  0.35 -0.05
             1.24 -0.42 -0.16  0.03 -0.36  0.16  0.29  0.35 -0.35 -1.13 -0.17  0.09
             1.00 -0.26  0.08 -0.77  1.72 -0.76 -0.59  1.60 -1.10 -0.15  0.57 -0.02
             0.84 -0.30 -0.56  0.24 -0.43  0.35 -0.26 -0.09  0.12 -0.70  0.29  0.03
            """,
        minor: """
             1.54 -0.92 -0.46  1.54 -0.79 -0.83 -0.45  1.61 -0.40 -0.56  0.09 -0.41
             1.24 -0.54 -0.07 -0.33  0.10  0.24  0.52  0.39 -0.29  0.00 -0.57 -0.27
             1.12 -0.67  0.23  2.21 -2.07 -0.66 -0.78  1.79 -0.89 -0.81  0.24 -1.00
             0.99 -0.42 -0.05 -0.93  0.34  0.57  0.02  0.23 -0.55 -0.37  0.18  0.49
            """)
}
