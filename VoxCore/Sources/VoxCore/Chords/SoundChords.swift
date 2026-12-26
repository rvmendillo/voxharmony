import Foundation

/// Reads chords from sound that holds them: a song, a guitar, a piano or several voices (E04-REQ-07, 12).
///
/// It looks at how strongly each pitch class sounds, in all registers and in the bass, and weighs that for each of the 24
/// major and minor chords. Three things about music help it: chords change mostly where a bar begins, less often in the middle
/// of a bar and hardly ever between beats; most of them belong to the key of that moment; and a chord is held rather than left.
///
/// The numbers were learned from 180 guitar recordings (GuitarSet, CC BY 4.0) and 48 songs for voice and piano (Schubert
/// Winterreise Dataset, CC BY 3.0), see THIRD_PARTY_NOTICES. On pieces that were left out, the chord is right for 85 % of the
/// time with a guitar when tempo and bars are right, for 81 % with the beats that the app hears itself, and for 80 % without
/// beats. With voice and piano it is about 67 % each time.
public enum SoundChords {
    static let hop = 2_048

    /// `x` is what `Listener.analysisSound` returns. `notes` are the note strengths of the Basic Pitch model for the same
    /// sound, `BasicPitch.noteBins` for each of its frames.
    public static func read(_ x: [Float], notes: [Float]? = nil, beats: BeatGrid? = nil) -> [ChordSpan] { read(ChordEvidence(x, notes: notes), beats: beats) }

    /// With `beats`, chords change only there. They may end before the sound does, and then go on evenly.
    public static func read(_ evidence: ChordEvidence, beats: BeatGrid? = nil) -> [ChordSpan] {
        let (edges, places) = edges(beats, evidence.duration)
        guard edges.count > 1 else { return [] }
        let stretches = evidence.stretches(edges)
        guard !stretches.isEmpty else { return [] }
        let weights = evidence.hasNotes ? both : alone, plain = stretches.map { weights.fits($0.colours) }
        var fits = plain, best = path(fits, places).best()
        // The key comes from the chords, and the chords come from the key. Twice around is enough.
        for _ in 0..<2 {
            let liking = keys(best, edges)
            fits = plain.indices.map { t -> [Double] in zip(plain[t], liking[t]).map { $0 + $1 } }
            best = path(fits, places).best()
        }
        // Stretches that follow each other are not independent, so the model is surer than it should be. With about half of
        // its certainty, chords that get 80 % are right in four of five cases.
        let chances = path(fits, places, trust: 0.55).chances()
        let quiet = 0.01 * (stretches.map(\.loudness).max() ?? 0)
        var out: [ChordSpan] = [], from = 0
        for t in best.indices {
            let isSilent = stretches[t].loudness <= quiet, isLast = t + 1 == best.count
            if !isLast, best[t + 1] == best[t], (stretches[t + 1].loudness <= quiet) == isSilent { continue }
            var chord: Chord? = nil
            if !isSilent { chord = coloured(chords[best[t]], evidence.notes(from: edges[from], to: edges[t + 1])) }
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
        let all = colours(x, edges: (0...count).map { Double($0) * step })
        let usual = (0..<12).map { pc in all.reduce(0) { $0 + $1[pc] } / Double(count) }
        return all.map { row in zip(row, usual).map { $0 - 0.7 * $1 } }
    }

    /// The same between two times and the next, as it is.
    static func colours(_ x: [Float], edges: [Double]) -> [[Double]] {
        ChordEvidence(x, notes: nil, strokes: []).stretches(edges).map { Array($0.colours.prefix(12)) }
    }

    // MARK: Time

    /// Where a stretch begins. It says how likely a new chord is there.
    private enum Place: Int { case bar, halfBar, beat, between, free }

    /// Beats that are too short are taken in twos or in whole bars, long ones in halves. Without beats, about three steps a
    /// second, any of which can bring a new chord.
    private static func edges(_ beats: BeatGrid?, _ duration: Double) -> ([Double], [Place]) {
        guard duration > 0 else { return ([], []) }
        guard let beats, beats.beats.count > 3 else {
            let steps = max(1, Int((duration / 0.37).rounded()))
            return ((0...steps).map { duration * Double($0) / Double(steps) }, [Place](repeating: .free, count: steps))
        }
        let gap = 60 / beats.beatsPerMinute, perBar = max(1, beats.beatsPerBar)
        var edges = [0.0], places = [Place.beat]
        func add(_ time: Double, _ place: Place) {
            guard time < duration - 0.12 else { return }
            if time - edges[edges.count - 1] > 0.12 { edges.append(time); places.append(place) } else if place.rawValue < places[places.count - 1].rawValue { places[places.count - 1] = place }
        }
        for k in Int(beats.beat(at: 0).rounded(.up))...max(Int(beats.beat(at: 0).rounded(.up)), Int(beats.beat(at: duration).rounded(.down))) {
            let inBar = PitchClass.wrap(k - beats.firstBar, perBar), isMiddle = perBar % 2 == 0 && inBar == perBar / 2
            if gap <= 0.32, perBar % 2 == 0 ? inBar % 2 != 0 : inBar != 0 { continue }
            add(beats.time(ofBeat: Double(k)), inBar == 0 ? .bar : isMiddle ? .halfBar : .beat)
            // Between two slow beats, but not when the singer has said which beats there are.
            if gap > 0.9, beats.confidence < 1 { add(beats.time(ofBeat: Double(k) + 0.5), .between) }
        }
        return (edges + [duration], places)
    }

    // MARK: Evidence

    /// Peaks of a long spectrum, so that two notes a semitone apart stay apart.
    static func fromSpectrum(_ x: [Float]) -> [[Double]] {
        let rate = PitchTracker.analysisRate, size = 8_192, s = DSP.stft(x, sampleRate: rate, nFFT: size, hop: hop)
        return (0..<s.frames).map { t -> [Double] in
            var out = [Double](repeating: 0, count: 24)
            for k in 15..<750 where s[t, k] > s[t, k - 1] && s[t, k] >= s[t, k + 1] { // 40 to 2000 Hz
                let place = Double(k) + DSP.parabolicOffset(Double(s[t, k - 1]), Double(s[t, k]), Double(s[t, k + 1])), hz = place * rate / Double(size)
                let midi = 69 + 12 * log2(hz / 440), near = midi.rounded()
                // Far from a piano key: noise or a slide.
                let trust = max(0, 1 - 2 * abs(midi - near)), strength = Double(s[t, k]).squareRoot() * trust, pc = PitchClass.of(Int(near))
                if hz < 220 { out[12 + pc] += strength }
                if hz > 110 { out[pc] += strength }
            }
            return out
        }
    }

    /// The notes of the model, in the frames of the spectrum.
    static func fromNotes(_ notes: [Float], frames count: Int) -> [[Double]] {
        let bins = BasicPitch.noteBins
        var out = [[Double]](repeating: [Double](repeating: 0, count: 24), count: count), sizes = [Double](repeating: 0, count: count)
        guard count > 0 else { return out }
        for t in 0..<notes.count / bins {
            let frame = min(count - 1, max(0, Int((BasicPitch.frameTime(t) / ChordEvidence.step).rounded())))
            var below = 0.0
            sizes[frame] += 1
            for i in 0..<bins where notes[t * bins + i] > 0.15 {
                let strength = Double(notes[t * bins + i]), pc = PitchClass.of(BasicPitch.midiOffset + i)
                out[frame][pc] += strength
                // The bass is what sounds with nothing below it.
                out[frame][12 + pc] += strength * exp(-2.5 * below)
                below += strength
            }
        }
        for t in 0..<count where sizes[t] > 1 { for i in 0..<24 { out[t][i] /= sizes[t] } }
        return out
    }

    /// The model hears single notes, and with them sevenths and chords without a third. The spectrum cannot tell these from
    /// overtones, so without the model it stays with major and minor.
    private static func coloured(_ plain: Chord, _ sum: [Double]?) -> Chord {
        guard let sum else { return plain }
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

    /// What a new chord costs at the start of a bar, in its middle, on another beat, between beats, and in free time.
    private static let costs: [Double] = [1.5, 3, 4.5, 9, 3]

    private static func path(_ fits: [[Double]], _ places: [Place], trust: Double = 1) -> ChordPath {
        let moves = costs.map { cost in (0..<24).map { a in (0..<24).map { b -> Double in a == b ? 0 : -trust * cost } } }
        return ChordPath(fits: trust == 1 ? fits : fits.map { row in row.map { trust * $0 } }, moves: { moves[places[$0].rawValue] }, first: none, last: none)
    }

    // MARK: The key of the moment

    /// How often a chord is heard in a major and in a minor key: major chords, then minor ones, for steps above the tonic.
    private static let inKey = Chances.table("""
        426 1 2 2 1 235 1 183 1 1 3 1 5 1 3 1 64 1 1 2 1 69 1 1
        24 3 11 111 1 7 1 180 108 2 113 1 310 5 1 3 1 107 1 9 1 2 2 1
        """)
    /// The same for each of the 24 keys and the chords as they are numbered here.
    private static let likings: [[Double]] = (0..<24).map { key in
        (0..<24).map { chord -> Double in inKey[key / 12][PitchClass.wrap(chord % 12 - key % 12, 12) + 12 * (chord / 12)] }
    }

    /// How welcome each chord is in every stretch. The key is the one that suits the chords around it best, so it may change on
    /// the way, as it does in many songs.
    private static func keys(_ best: [Int], _ edges: [Double]) -> [[Double]] {
        let width = 10.0, middles = best.indices.map { (edges[$0] + edges[$0 + 1]) / 2 }
        var from = 0, before = -1, liking = none
        return best.indices.map { t -> [Double] in
            while middles[t] - middles[from] > 3 * width { from += 1 }
            var share = none, k = from
            while k < best.count, middles[k] - middles[t] < 3 * width {
                let away = (middles[k] - middles[t]) / width
                share[best[k]] += exp(-away * away / 2) * (edges[k + 1] - edges[k])
                k += 1
            }
            var top = (score: -Double.infinity, key: 0)
            for key in 0..<24 {
                var sum = 0.0
                for chord in 0..<24 { sum += share[chord] * likings[key][chord] }
                if sum > top.score { top = (sum, key) }
            }
            if top.key != before { before = top.key; liking = likings[top.key].map { 0.5 * $0 } }
            return liking
        }
    }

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
    private static let alone = Weights(plainMajor: 0.80,
        major: """
             2.25 -1.54 -0.32 -3.77  3.67 -0.90 -1.66  3.25 -1.40 -1.49  1.34  0.59
             1.85 -0.72 -0.26  0.16 -0.29  0.06  0.04  0.50 -0.23 -1.06 -0.30 -0.27
            """,
        minor: """
             3.00 -1.49  0.07  3.01 -1.91 -1.43 -1.42  4.13 -2.12 -1.73  1.10 -1.23
             2.08 -0.86  0.11 -0.26 -0.11  0.08  0.27  1.02 -0.77 -0.19 -0.50 -0.34
            """)

    /// For the spectrum, then the notes of the model.
    private static let both = Weights(plainMajor: 0.73,
        major: """
             1.16 -0.87 -0.33 -2.21  1.64 -0.08 -0.45  1.21 -0.58 -0.31  0.41  0.25
             1.09 -0.32 -0.02  0.06 -0.27  0.18 -0.03  0.39  0.04 -0.79 -0.46 -0.31
             1.01 -0.03  0.01 -1.02  1.72 -0.75 -0.70  1.60 -1.04 -0.23  0.85 -0.18
             1.03 -0.42 -0.47  0.35 -0.24  0.28 -0.07 -0.13  0.10 -0.28  0.34 -0.09
            """,
        minor: """
             1.47 -0.78 -0.19  1.57 -0.61 -0.51 -0.56  1.25 -0.64 -0.81  0.49 -0.53
             1.32 -0.40  0.06 -0.17  0.03 -0.02  0.14  0.64 -0.41  0.09 -0.55 -0.29
             0.99 -0.82  0.25  2.23 -1.92 -0.78 -0.77  1.94 -0.83 -0.78  0.06 -0.84
             1.23 -0.38 -0.23 -0.88 -0.10  0.47 -0.02  0.21 -0.47 -0.52  0.16  0.14
            """)
}
