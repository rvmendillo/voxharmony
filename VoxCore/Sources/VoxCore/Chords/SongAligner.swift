import Foundation

/// Finds where a take lies in a song (E04-REQ-08).
public enum SongAligner {
    public struct Place: Codable, Equatable, Sendable {
        /// Time in the song at which the take begins. Below zero when the song begins later than the take.
        public var offset: Double
        /// 0 to 1. From `sure` on the two belong together; below it the singer moves the song by ear (E04-REQ-09).
        public var confidence: Double

        public static let sure = 0.5
        public init(offset: Double, confidence: Double) { self.offset = offset; self.confidence = confidence }
    }

    /// Both sounds are what `Listener.analysisSound` returns. `notes` are the sung ones, for a song in which somebody else
    /// sings or nobody at all.
    public static func place(of take: [Float], in song: [Float], notes: [SungNote]) -> Place {
        let recording = sameRecording(take, song)
        if recording.confidence >= Place.sure { return recording }
        return sameMelody(notes, song) ?? recording
    }

    // MARK: The same recording

    /// Half the analysis rate is enough for a voice.
    private static let rate = PitchTracker.analysisRate / 2

    /// Slides the loudest passages of the take along the song. All frequencies count alike, so that a loud bass does not
    /// hide the voice. With 20 real singers in real guitar pieces, the right place stood out from the noise 24 times and
    /// more, and all passages agreed on it. In songs without the singer the best place stood out at most 15 times.
    static func sameRecording(_ take: [Float], _ song: [Float]) -> Place {
        let a = halved(take), b = halved(song), length = 1 << 16, size = 1 << 17
        guard a.count > Int(rate), b.count > Int(rate) else { return Place(offset: 0, confidence: 0) }
        let fft = ComplexFFT(size: size), hop = size - length
        var blocks: [(start: Int, re: [Double], im: [Double])] = []
        for start in stride(from: -length, to: b.count, by: hop) { blocks.append(whitened(b, start, size, fft).at(start)) }
        var found: [(offset: Double, height: Double)] = []
        for start in passages(a, length) {
            let piece = whitened(a, start, length, fft)
            var top = 0.0, place = 0, energy = 0.0
            for block in blocks {
                var re = [Double](repeating: 0, count: size), im = re
                for k in 0..<size {
                    re[k] = block.re[k] * piece.re[k] + block.im[k] * piece.im[k]
                    im[k] = block.im[k] * piece.re[k] - block.re[k] * piece.im[k]
                }
                fft.transform(re: &re, im: &im, inverse: true)
                for lag in 0..<hop {
                    energy += re[lag] * re[lag]
                    if re[lag] > top { top = re[lag]; place = block.start + lag }
                }
            }
            found.append((Double(place - start) / rate, top / max(1e-12, (energy / Double(hop * blocks.count)).squareRoot())))
        }
        guard let best = found.max(by: { $0.height < $1.height }) else { return Place(offset: 0, confidence: 0) }
        let agree = found.filter { abs($0.offset - best.offset) < 0.03 }.count > 1
        return Place(offset: best.offset, confidence: min(1, max(0, (best.height * (agree ? 1.5 : 1) - 10) / 20)))
    }

    private struct Spectrum {
        var re: [Double], im: [Double]
        func at(_ start: Int) -> (start: Int, re: [Double], im: [Double]) { (start, re, im) }
    }

    /// The spectrum of a passage, with every frequency from 100 to 5000 Hz equally loud.
    private static func whitened(_ x: [Float], _ start: Int, _ length: Int, _ fft: ComplexFFT) -> Spectrum {
        let size = fft.size
        var re = [Double](repeating: 0, count: size), im = re
        var squares = 0.0, fourths = 0.0
        for i in max(0, -start)..<max(0, -start, min(length, x.count - start)) {
            let v = Double(x[start + i])
            re[i] = v; squares += v * v; fourths += v * v * v * v
        }
        // How much of the passage really sounds. Without this, the end of a song, with a moment of sound and much silence,
        // would be blown up and stand out by itself.
        let share = fourths > 0 ? squares * squares / fourths / Double(length) : 0
        fft.transform(re: &re, im: &im)
        let low = Int(100 / rate * Double(size)), high = Int(5_000 / rate * Double(size))
        for k in 0..<size {
            let f = min(k, size - k), power = (re[k] * re[k] + im[k] * im[k]).squareRoot()
            let gain = f >= low && f <= high && power > 1e-9 ? share.squareRoot() / power : 0
            re[k] *= gain; im[k] *= gain
        }
        return Spectrum(re: re, im: im)
    }

    /// Where the loudest passages of the take begin, at most three.
    private static func passages(_ x: [Float], _ length: Int) -> [Int] {
        guard x.count > length else { return [0] }
        let step = length / 4
        var energy: [(start: Int, sum: Float)] = []
        for start in stride(from: 0, through: x.count - length, by: step) {
            var sum: Float = 0
            for i in start..<(start + length) { sum += x[i] * x[i] }
            energy.append((start, sum))
        }
        var out: [Int] = []
        for piece in energy.sorted(by: { $0.sum > $1.sum }) where out.count < 3 && out.allSatisfy({ abs($0 - piece.start) >= length / 2 }) { out.append(piece.start) }
        return out
    }

    private static func halved(_ x: [Float]) -> [Float] { DSP.resample(x, from: PitchTracker.analysisRate, to: rate) }

    // MARK: The same melody

    /// Slides the sung notes along the pitch classes of the song, then moves the best place until the notes begin where the
    /// song has beats. That is a guess: refrains come back, so it never counts as sure.
    static func sameMelody(_ notes: [SungNote], _ song: [Float]) -> Place? {
        guard let first = notes.first, let last = notes.last else { return nil }
        let step = 0.1, colours = SoundChords.colours(song, step: step), start = first.start
        guard colours.count > 10 else { return nil }
        var sung = [Int](repeating: -1, count: Int((last.end - start) / step) + 1)
        for note in notes { for t in Int((note.start - start) / step)...Int((note.end - start) / step) where t < sung.count { sung[t] = PitchClass.of(note.midi) } }
        var scores: [Double] = []
        for lag in 0..<colours.count {
            var sum = 0.0, count = 0.0
            for (t, pc) in sung.enumerated() where pc >= 0 && lag + t < colours.count { sum += colours[lag + t][pc]; count += 1 }
            // Less than half of the take in the song is too little to judge.
            scores.append(count > Double(sung.count) * 0.4 ? sum / count : 0)
        }
        guard let best = scores.indices.max(by: { scores[$0] < scores[$1] }), scores[best] > 0 else { return nil }
        let far = scores.indices.filter { abs($0 - best) > 5 }.map { scores[$0] }.max() ?? 0
        return Place(offset: Double(best) * step - start + nudge(notes, song, Double(best) * step - start), confidence: min(0.45, max(0, 4 * (scores[best] / max(far, 1e-9) - 1))))
    }

    /// Seconds by which the take has to move, at most a quarter, so that its notes begin where the song gets louder.
    private static func nudge(_ notes: [SungNote], _ song: [Float], _ offset: Double) -> Double {
        let rate = PitchTracker.analysisRate, hop = 220, reach = 25
        func rise(_ time: Double) -> Double {
            let i = Int(time * rate)
            guard i - 2 * hop >= 0, i + 2 * hop < song.count else { return 0 }
            var before: Float = 1e-6, after: Float = 1e-6
            for k in 0..<(2 * hop) { before += song[i - 1 - k] * song[i - 1 - k]; after += song[i + k] * song[i + k] }
            return max(0, log(Double(after / before)))
        }
        let totals = (-reach...reach).map { k in notes.reduce(0.0) { $0 + rise($1.start + offset + 0.01 * Double(k)) } }
        return 0.01 * Double(totals.indices.max { totals[$0] < totals[$1] }! - reach)
    }
}
