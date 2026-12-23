import XCTest
@testable import VoxCore
import VoxDemo

/// The voice that sings the harmonies must sound like the singer, in time and in tune.
final class VoiceTests: XCTestCase {
    private let rate = 44_100.0

    private func shifter(_ x: [Float]) -> VoiceShifter {
        VoiceShifter(x, sampleRate: rate, trace: PitchTracker.trace(DSP.resample(x, from: rate, to: PitchTracker.analysisRate)))
    }

    private func each<T, R>(_ cases: [T], _ work: @escaping (T) -> R) -> [R] {
        var out = [R?](repeating: nil, count: cases.count)
        out.withUnsafeMutableBufferPointer { p in
            nonisolated(unsafe) let p = p
            nonisolated(unsafe) let work = work
            nonisolated(unsafe) let cases = cases
            DispatchQueue.concurrentPerform(iterations: cases.count) { p[$0] = work(cases[$0]) }
        }
        return out.map { $0! }
    }

    /// The first two resonances of a steady vowel: the poles of a linear prediction filter, as Praat finds them.
    private func formants(_ x: [Float]) -> [Double] {
        let all = [10, 11, 12, 13, 14].map { formants(x, order: $0) }.filter { $0.count == 2 }
        return (0..<2).map { k in all.map { $0[k] }.sorted()[all.count / 2] }
    }

    private func formants(_ x: [Float], order: Int) -> [Double] {
        let low = DSP.resample(x, from: rate, to: 11_025), size = 512
        var found: [[Double]] = [[], []]
        for start in stride(from: Int(0.4 * 11_025), to: Int(0.8 * 11_025), by: 256) {
            var frame = [Double](repeating: 0, count: size)
            for i in 0..<size {
                let window = 0.54 - 0.46 * cos(2 * .pi * Double(i) / Double(size - 1))
                frame[i] = Double(low[start + i] - 0.97 * low[start + i - 1]) * window
            }
            var r = (0...order).map { lag -> Double in
                var sum = 0.0
                for i in lag..<size { sum += frame[i] * frame[i - lag] }
                return sum
            }
            r[0] *= 1.000_01
            var a = [Double](repeating: 0, count: order + 1), error = r[0]
            a[0] = 1
            for i in 1...order {
                var sum = 0.0
                for j in 0..<i { sum += a[j] * r[i - j] }
                let k = -sum / error, b = a
                for j in 1...i { a[j] = b[j] + k * b[i - j] }
                error *= 1 - k * k
            }
            // All roots at once (Durand and Kerner).
            var re = [Double](), im = [Double]()
            for i in 0..<order {
                let length = pow(0.9, Double(i)), angle = 1.3 * Double(i) + 0.4
                re.append(length * cos(angle))
                im.append(length * sin(angle))
            }
            for _ in 0..<200 {
                for i in 0..<order {
                    var pr = 1.0, pi = 0.0
                    for k in 1...order { (pr, pi) = (pr * re[i] - pi * im[i] + a[k], pr * im[i] + pi * re[i]) }
                    var qr = 1.0, qi = 0.0
                    for j in 0..<order where j != i { let dr = re[i] - re[j], di = im[i] - im[j]; (qr, qi) = (qr * dr - qi * di, qr * di + qi * dr) }
                    let n = qr * qr + qi * qi
                    re[i] -= (pr * qr + pi * qi) / n; im[i] -= (pi * qr - pr * qi) / n
                }
            }
            let poles = (0..<order).compactMap { i -> Double? in
                let hz = atan2(im[i], re[i]) * 11_025 / (2 * .pi), width = -log(hypot(re[i], im[i])) * 11_025 / .pi
                return hz > 150 && hz < 4_500 && width < 700 ? hz : nil
            }.sorted()
            if poles.count > 1 { found[0].append(poles[0]); found[1].append(poles[1]) }
        }
        return found.compactMap { $0.isEmpty ? nil : $0.sorted()[$0.count / 2] }
    }

    // MARK: Vowel colour (E03-REQ-04, OKR-1)

    /// Levels of the overtones up to 5 kHz in dB, from short windows, so that a pitch that drifts a little does no harm.
    private func overtones(_ x: [Float], _ pitch: Double) -> [Double] {
        let n = Int(0.07 * rate), window = DSP.hann(n).map { Double($0) }
        return (1...Int(5_000 / pitch)).map { k in
            let step = 2 * Double.pi * Double(k) * pitch / rate
            var power = 0.0
            for from in stride(from: Int(0.4 * rate), to: Int(0.75 * rate), by: n) {
                var re = 0.0, im = 0.0
                for i in 0..<n { let v = window[i] * Double(x[from + i]), a = step * Double(i); re += v * cos(a); im += v * sin(a) }
                power += re * re + im * im
            }
            return 10 * log10(power + 1e-12)
        }
    }

    /// A shifted vowel against the same singer really singing that pitch. Both have the same overtones, so what differs is
    /// the colour. High notes have few overtones, and resonances between them cannot be measured. The levels still can.
    func testVowelsKeepTheirColour() {
        struct Case { var vowel: SyntheticVoice.Vowel, midi: Double, interval: Int }
        let cases = SyntheticVoice.Vowel.allCases.flatMap { v in [45.0, 52, 57].flatMap { m in [-12, -7, -5, -3, 3, 4, 5, 7, 12].map { Case(vowel: v, midi: m, interval: $0) } } }
        func sing(_ vowel: SyntheticVoice.Vowel, _ midi: Double) -> [Float] {
            var voice = SyntheticVoice()
            voice.vibratoCents = 0
            return voice.sing([.init(midi: midi, start: 0.1, duration: 0.8, vowel: vowel)]).audio.channels[0]
        }
        let results = each(cases) { c -> (moves: [Double], level: Double) in
            let pitch = 440 * pow(2, (c.midi + Double(c.interval) - 69) / 12)
            let shifted = self.shifter(sing(c.vowel, c.midi)).sing(restLevel: 0.45) { _ in .init(interval: Double(c.interval)) }
            let real = sing(c.vowel, c.midi + Double(c.interval))
            let a = self.overtones(shifted, pitch), b = self.overtones(real, pitch), top = b.max()!
            func power(_ v: [Double]) -> Double {
                var sum = 0.0
                for level in v { sum += pow(10, level / 10) }
                return 10 * log10(sum)
            }
            let louder = power(a) - power(b)
            var squares = 0.0, count = 0.0
            for i in b.indices where b[i] > top - 35 {
                let off = a[i] - louder - b[i]
                squares += off * off; count += 1
            }
            let level = (squares / count).squareRoot()
            func distances(_ x: [Double], _ y: [Double]) -> [Double] { zip(x, y).map { pair -> Double in abs(pair.0 / pair.1 - 1) } }
            // The meter is trusted only where it finds the resonances that the real voice was built with.
            let truth = c.vowel.formants, meter = self.formants(real)
            guard truth[0] > pitch, distances(meter, truth).allSatisfy({ $0 < 0.1 }) else { return ([], level) }
            return (distances(self.formants(shifted), meter), level)
        }
        let moves = results.flatMap(\.moves).sorted(), levels = results.map(\.level).sorted()
        let worst = zip(cases, results).filter { !$0.1.moves.isEmpty }.max { $0.1.moves.max()! < $1.1.moves.max()! }!
        if ProcessInfo.processInfo.environment["SHOW"] != nil {
            for (c, r) in zip(cases, results) where r.level > 3 || (r.moves.max() ?? 0) > 0.06 { print("   ", c.vowel, c.midi, c.interval, r.moves.map { Int(1000 * $0) }, String(format: "%.1f dB", r.level)) }
        }
        print(String(format: "OKR-1 formants moved: worst %.1f %% (%@), 9 of 10 below %.1f %%, median %.1f %%; overtone levels off by %.1f dB at the median, %.1f dB at worst",
                     100 * moves.last!, "\(worst.0.vowel) at \(worst.0.midi) by \(worst.0.interval)", 100 * moves[moves.count * 9 / 10], 100 * moves[moves.count / 2], levels[levels.count / 2], levels.last!))
        XCTAssertGreaterThan(moves.count, 150, "enough cases that can be measured")
        XCTAssertLessThan(moves.last!, 0.10)
        XCTAssertLessThan(levels[levels.count / 2], 1.5); XCTAssertLessThan(levels.last!, 6)
    }

    // MARK: Time and tune (E03-REQ-05, 06, OKR-2, OKR-3)

    /// Detached notes on one vowel: every start is a clear mark in time, and the vowel itself does not change the level.
    func testVoicesAreInTimeAndInTune() {
        let notes = [57, 55, 53, 55, 57, 57, 57, 55, 55, 57, 60].enumerated().map { i, midi in
            SyntheticVoice.Note(midi: Double(midi), start: 0.3 + 0.45 * Double(i), duration: 0.32, vowel: .a)
        }
        let sung = SyntheticVoice().sing(notes)
        let x = sung.audio.channels[0], shifter = shifter(x)
        let lead = PitchTracker.trace(DSP.resample(x, from: rate, to: PitchTracker.analysisRate))
        /// Rises and falls of the level, 1 ms apart.
        func loudness(_ x: [Float]) -> [Float] {
            let step = Int(rate / 1_000)
            var level: [Float] = [], smooth: [Float] = []
            for i in 0..<(x.count / step) {
                var sum: Float = 0
                for k in (i * step)..<((i + 1) * step) { sum += x[k] * x[k] }
                level.append(sum)
            }
            // 60 ms, longer than any period, so that single pulses do not count.
            let window = (-30...30).map { i in Float(DSP.arch(Double(i) / 31)) }
            for i in level.indices {
                var sum: Float = 0
                for k in -30...30 where level.indices.contains(i + k) { sum += level[i + k] * window[k + 30] }
                smooth.append(sum.squareRoot())
            }
            return zip(smooth.dropFirst(), smooth).map { $0 - $1 }
        }
        let results = each([-12, -5, -3, 0, 4, 7, 12]) { interval -> (Double, Double) in
            let y = shifter.sing(restLevel: 0.45) { _ in .init(interval: Double(interval)) }
            let r = ComplexFFT.crossCorrelation(loudness(y), loudness(x), maxLag: 50)
            let k = min(99, max(1, r.indices.max { r[$0] < r[$1] }!))
            let delay = Double(k - 50) + DSP.parabolicOffset(r[k - 1], r[k], r[k + 1])
            let heard = PitchTracker.trace(DSP.resample(y, from: self.rate, to: PitchTracker.analysisRate))
            var errors: [Double] = []
            for i in 0..<min(heard.count, lead.count) where heard.isVoiced(i) && lead.isVoiced(i) {
                let moved = Double(heard.midi[i] - lead.midi[i])
                errors.append(abs(moved - Double(interval)) * 100)
            }
            errors.sort()
            return (abs(delay), errors[errors.count / 2])
        }
        if ProcessInfo.processInfo.environment["SHOW"] != nil { print("   ", results.map { String(format: "%.2f ms %.1f c", $0.0, $0.1) }) }
        print(String(format: "OKR-2 delay: worst %.2f ms   OKR-3 pitch error: worst median %.1f cents", results.map(\.0).max()!, results.map(\.1).max()!))
        for (delay, cents) in results { XCTAssertLessThan(delay, 2); XCTAssertLessThan(cents, 10) }
    }

    func testWithoutAChangeTheRecordingComesBack() {
        let x = SyntheticVoice().sing(Array(Song.mary.sung().prefix(5))).audio.channels[0]
        let y = shifter(x).sing(restLevel: 1) { _ in .init(interval: 0) }
        var off = 0.0, own = 0.0
        for i in x.indices { off += pow(Double(x[i] - y[i]), 2); own += pow(Double(x[i]), 2) }
        XCTAssertLessThan(10 * log10(off / own), -30, "dB")
    }

    func testVoicesAreAsLoudAsTheLead() {
        let x = SyntheticVoice().sing(Array(Song.mary.sung(transposedBy: -7).prefix(6))).audio, shifter = shifter(x.channels[0])
        for interval in [-12, -5, 4, 7, 12] {
            let notes = [PlannedNote(start: 0, end: 9, lead: 60, target: 60 + interval)], human = Humanizer(seed: 1, voice: 0, looseness: 0)
            let y = AudioSamples(sampleRate: rate, channels: [VoiceRenderer.stem(notes, with: shifter, human: human, restLevel: 0.45)])
            XCTAssertEqual(20 * log10(Double(y.rms / x.rms)), 0, accuracy: 0.1, "\(interval) semitones")
        }
    }

    // MARK: Glides and consonants (E03-REQ-07, 08)

    func testAVoiceGlidesToItsNextNote() {
        let notes = [PlannedNote(start: 0, end: 1, lead: 60, target: 64), PlannedNote(start: 1, end: 2, lead: 62, target: 65),
                     PlannedNote(start: 2.5, end: 3, lead: 60, target: 55)]
        var line = IntervalLine(notes)
        let values = stride(from: 0.0, to: 3, by: 0.001).map { line.value(at: $0) }
        XCTAssertEqual(values[0], 4); XCTAssertEqual(values[970], 4); XCTAssertEqual(values[1_030], 3); XCTAssertEqual(values[2_200], 3); XCTAssertEqual(values[2_300], -5)
        XCTAssertEqual(values[1_000], 3.5, accuracy: 0.02)
        let moving = values[900..<1_100].filter { $0 != 3 && $0 != 4 }.count
        XCTAssertLessThanOrEqual(moving, 60, "ms")
        for k in 0..<2_000 { XCTAssertLessThan(abs(values[k + 5] - values[k]), 1, "no jump inside a phrase") }
        XCTAssertEqual(line.value(at: 0.5), 4, "it can start again")
        var empty = IntervalLine([]); XCTAssertEqual(empty.value(at: 1), 0)
    }

    func testAnSStaysAnSAndGetsSofter() {
        let sung = SyntheticVoice().sing([.init(midi: 55, start: 0.1, duration: 0.5), .init(midi: 55, start: 0.8, duration: 0.5, consonant: .s)])
        let x = sung.audio.channels[0], y = shifter(x).sing(restLevel: 0.45) { _ in .init(interval: 5) }
        let hiss = Int(0.72 * rate)..<Int(0.78 * rate)
        let before = AudioSamples(sampleRate: rate, channels: [Array(x[hiss])]).rms, after = AudioSamples(sampleRate: rate, channels: [Array(y[hiss])]).rms
        XCTAssertGreaterThan(before, 0.01)
        XCTAssertLessThanOrEqual(after / before, 0.5)
        XCTAssertGreaterThan(after / before, 0.3)
        // Unshifted: the same samples, only softer.
        var dot = 0.0, own = 0.0, other = 0.0
        for i in hiss { dot += Double(x[i] * y[i]); own += Double(x[i] * x[i]); other += Double(y[i] * y[i]) }
        XCTAssertGreaterThan(dot / (own * other).squareRoot(), 0.95)
    }

    func testSilenceStaysSilent() {
        XCTAssertTrue(shifter([Float](repeating: 0, count: 20_000)).sing(restLevel: 0.45) { _ in .init(interval: 4) }.allSatisfy { $0 == 0 })
        XCTAssertEqual(shifter([]).sing(restLevel: 0.45) { _ in .init(interval: 4) }, [])
        XCTAssertEqual(shifter([0.1, 0.2]).sing(restLevel: 0.45) { _ in .init(interval: 4) }.count, 2)
    }

    // MARK: Humanising (E03-REQ-09, 10)

    func testHumanisingStaysWithinItsLimits() {
        for seed in 0..<50 {
            for voice in 0..<4 {
                let human = Humanizer(seed: UInt64(seed), voice: voice, looseness: 1)
                for t in stride(from: 0.0, to: 60, by: 0.37) {
                    let delay = human.delay(at: t)
                    XCTAssertGreaterThanOrEqual(delay, 0); XCTAssertLessThanOrEqual(delay, Humanizer.latest)
                    XCTAssertLessThanOrEqual(abs(human.cents(at: t)), Humanizer.furthest)
                }
                XCTAssertEqual(human.formant, 1, accuracy: 0.021)
            }
        }
        let machine = Humanizer(seed: 3, voice: 1, looseness: 0)
        XCTAssertEqual(machine.delay(at: 5), 0); XCTAssertEqual(machine.cents(at: 5), 0); XCTAssertEqual(machine.formant, 1)
    }

    func testTheSameSeedSingsTheSame() {
        let audio = SyntheticVoice().sing(Array(Song.mary.sung().prefix(5))).audio, heard = Listener.listen(to: audio)
        let plan = HarmonyPlanner.plan(heard.notes, style: .with(id: "pop-pentatonic"), key: Song.mary.key)
        let shifter = VoiceShifter(audio.channels[0], sampleRate: rate, trace: heard.trace)
        let one = VoiceRenderer.stems(plan, with: shifter, seed: 7, looseness: 0.6)
        XCTAssertEqual(one, VoiceRenderer.stems(plan, with: shifter, seed: 7, looseness: 0.6))
        XCTAssertNotEqual(one, VoiceRenderer.stems(plan, with: shifter, seed: 8, looseness: 0.6))
        XCTAssertEqual(one?.map(\.count), [audio.frameCount, audio.frameCount])
        XCTAssertNotEqual(one?[0], one?[1])
        let stop = StopSign()
        stop.raise()
        XCTAssertNil(VoiceRenderer.stems(plan, with: shifter, seed: 7, looseness: 0.6, stop: stop))
    }

    /// From singing to harmony, all the way: the notes that come out are the notes of the plan.
    func testTheHarmonyOfASongIsHeardAsPlanned() throws {
        var voice = SyntheticVoice()
        voice.tuningCents = -18
        let audio = voice.sing(Song.mary.sung(transposedBy: -7)).audio, heard = Listener.listen(to: audio)
        let plan = HarmonyPlanner.plan(heard.notes, style: .with(id: "pop-pentatonic"), key: heard.keys[0].key)
        let shifter = VoiceShifter(audio.channels[0], sampleRate: rate, trace: heard.trace)
        for (stem, notes) in zip(try XCTUnwrap(VoiceRenderer.stems(plan, with: shifter, seed: 1, looseness: 0.6)), plan) {
            let back = Listener.listen(to: AudioSamples(sampleRate: rate, channels: [stem]))
            XCTAssertEqual(back.tuning, -18, accuracy: 6, "it keeps the tuning of the singer")
            func joined(_ v: [Int]) -> [Int] { v.enumerated().filter { $0.offset == 0 || v[$0.offset - 1] != $0.element }.map(\.element) }
            XCTAssertEqual(joined(back.notes.map(\.midi)), joined(notes.map(\.target)))
        }
    }
}
