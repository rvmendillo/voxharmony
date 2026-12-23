import XCTest
@testable import VoxCore
import VoxDemo

/// The app listens to a voice whose pitch, notes, key and beat are known.
final class ListenTests: XCTestCase {
    private func sound(_ audio: AudioSamples) -> [Float] { Listener.analysisSound(audio) }

    private func voice(_ seed: UInt64 = 1, vibrato: Double = 45, tuning: Double = 0, breath: Double = 0.05) -> SyntheticVoice {
        var v = SyntheticVoice()
        v.seed = seed; v.vibratoCents = vibrato; v.tuningCents = tuning; v.breath = breath
        return v
    }

    /// Runs the cases side by side. The order of results is the order of cases.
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

    // MARK: Pitch (E02-REQ-01, OKR-4)

    func testPitchIsWithin20CentsFrom80To930Hz() {
        // Lowest notes E♭2, highest A♯5, with vibrato, slides, breath and consonants.
        let cases: [(name: String, shift: Int, breath: Double, head: Double)] =
            [("low", -20, 0.05, 1), ("male", -14, 0.1, 1), ("middle", 0, 0.15, 1.1), ("high", 10, 0.05, 1.2), ("top", 15, 0.1, 1.2)]
        let shares = each(cases) { c -> (Double, Double) in
            var v = self.voice(tuning: 20, breath: c.breath)
            v.formantScale = c.head
            let sung = v.sing(Song.mary.sung(transposedBy: c.shift))
            let trace = PitchTracker.trace(self.sound(sung.audio))
            var voiced = 0, near = 0, silent = 0, wrong = 0
            for i in 0..<trace.count {
                let time = Double(i) * trace.step, place = Int((time / sung.step).rounded())
                let truth = sung.pitch[min(sung.pitch.count - 1, place)]
                if truth > 0 {
                    voiced += 1
                    let midi = 69 + 12 * log2(truth / 440)
                    if trace.isVoiced(i), abs(trace.midi[i] - midi) < 0.2 { near += 1 }
                } else {
                    silent += 1
                    if trace.isVoiced(i) { wrong += 1 }
                }
            }
            return (Double(near) / Double(voiced), Double(wrong) / Double(silent))
        }
        for (c, s) in zip(cases, shares) {
            XCTAssertGreaterThan(s.0, 0.93, c.name)
            XCTAssertLessThan(s.1, 0.10, "\(c.name): pitch heard in silence and consonants")
        }
        let mean = shares.map(\.0).reduce(0, +) / Double(shares.count)
        print(String(format: "OKR-4 share within 20 cents: %.1f %% on average,", 100 * mean), shares.map { String(format: "%.1f %%", 100 * $0.0) }.joined(separator: ", "))
        XCTAssertGreaterThan(mean, 0.95)
    }

    func testSilenceAndNoiseHaveNoPitch() {
        var random = SeededRandom(seed: 5)
        let noise = (0..<44_100).map { _ in Float(random.unit() - 0.5) * 0.3 }
        let heard = PitchTracker.trace(noise)
        XCTAssertLessThan(Double((0..<heard.count).filter(heard.isVoiced).count) / Double(heard.count), 0.03)
        let silence = PitchTracker.trace([Float](repeating: 0, count: 22_050))
        XCTAssertFalse((0..<silence.count).contains(where: silence.isVoiced))
        XCTAssertEqual(PitchTracker.trace([]).count, 1)
        XCTAssertFalse(Listener.listen(to: AudioSamples(sampleRate: 22_050, channels: [noise])).hasMelody)
    }

    /// Recordings hold hum, thumps and rumble too. None of it may stop the app.
    func testStrangeSoundsDoNoHarm() {
        var random = SeededRandom(seed: 11)
        var sounds: [[Float]] = [55, 60, 61, 65, 70, 1_140, 1_150, 1_300].map { hz in
            let turn = 2 * Double.pi * hz / 22_050
            return (0..<22_050).map { (i: Int) -> Float in
                let t = turn * Double(i)
                let sum = 0.4 * sin(t) + 0.3 * sin(2 * t + 1) + 0.2 * sin(3 * t)
                return Float(sum)
            }
        }
        sounds.append([Float](repeating: 1, count: 10_000))
        sounds.append((0..<22_050).map { $0 % 367 == 0 ? 1 : 0 })
        sounds.append((0..<22_050).map { _ in random.chance(0.001) ? 1 : 0 })
        sounds += [1, 2, 5, 100, 1_000].map { n in (0..<n).map { _ in Float(random.unit()) } }
        // A tone that glides through the whole range and beyond.
        var phase = 0.0
        sounds.append((0..<88_200).map { (i: Int) -> Float in
            let hz = 40 * pow(2, Double(i) / 88_200 * 5.5)
            phase += 2 * Double.pi * hz / 22_050
            return Float(sin(phase) + 0.5 * sin(2 * phase))
        })
        for x in sounds {
            let audio = AudioSamples(sampleRate: 22_050, channels: [x]), heard = Listener.listen(to: audio)
            XCTAssertTrue(heard.trace.midi.allSatisfy { $0 == PitchTrace.unvoiced || (30...100).contains($0) })
            let shifter = VoiceShifter(x, sampleRate: 22_050, trace: heard.trace)
            for style in Style.all {
                let plan = HarmonyPlanner.plan(heard.notes, style: style, key: heard.keys.first?.key ?? Key(tonic: 0, mode: .major))
                let stems = VoiceRenderer.stems(plan, with: shifter, seed: 1, looseness: 1) ?? []
                XCTAssertTrue(stems.allSatisfy { $0.count == x.count && $0.allSatisfy(\.isFinite) })
            }
        }
    }

    func testATraceSurvivesStorage() throws {
        let trace = PitchTracker.trace(sound(voice().sing(Array(Song.mary.sung().prefix(3))).audio))
        let back = try JSONDecoder().decode(PitchTrace.self, from: JSONEncoder().encode(trace))
        XCTAssertEqual(back.count, trace.count)
        for i in 0..<trace.count {
            XCTAssertEqual(back.isVoiced(i), trace.isVoiced(i))
            XCTAssertEqual(back.midi[i], trace.midi[i], accuracy: 0.003)
            XCTAssertEqual(back.level[i], trace.level[i], accuracy: 0.006)
        }
    }

    // MARK: Tuning and notes (E02-REQ-02 to 04)

    func testTuningIsHeard() {
        let offsets = each([-40.0, -18, 0, 35]) { Tuning.offset(PitchTracker.trace(self.sound(self.voice(tuning: $0).sing(Song.mary.sung(transposedBy: -5)).audio))) }
        for (heard, sung) in zip(offsets, [-40.0, -18, 0, 35]) { XCTAssertEqual(heard, sung, accuracy: 5) }
    }

    func testEverySongIsWrittenDownCorrectly() {
        func joined(_ v: [Int]) -> [Int] { v.enumerated().filter { $0.offset == 0 || v[$0.offset - 1] != $0.element }.map(\.element) }
        let cases: [(Int, Double)] = Song.all.indices.flatMap { [($0, 45.0), ($0, 90.0)] }
        let results = each(cases) { (c: (Int, Double)) -> (Bool, Int, Int, Double) in
            let (i, vibrato) = c
            let sung = self.voice(UInt64(i), vibrato: vibrato, tuning: [-40, -18, 0, 35][i % 4]).sing(Song.all[i].sung(transposedBy: [-14, -7, 0, 5][i % 4]))
            let x = self.sound(sung.audio), trace = PitchTracker.trace(x)
            let notes = NoteFinder.notes(trace, sound: x, tuning: Tuning.offset(trace))
            let want = sung.notes.map { Int($0.midi) }, got = notes.map(\.midi)
            // Where every note was found, each must start on time.
            let late = want == got ? zip(sung.notes, notes).map { abs($0.start - $1.start) }.max()! : 0
            return (joined(want) == joined(got), got.count, want.count, late)
        }
        for ((i, vibrato), r) in zip(cases, results) {
            XCTAssertTrue(r.0, "\(Song.all[i].name) with \(vibrato) cents of vibrato")
            XCTAssertLessThan(r.3, vibrato < 60 ? 0.06 : 0.1, "\(Song.all[i].name): a note starts too late or too early")
        }
        // Repeats of one pitch without any gap or consonant are the hard part.
        let found = results.map(\.1).reduce(0, +), sung = results.map(\.2).reduce(0, +)
        XCTAssertEqual(Double(found) / Double(sung), 1, accuracy: 0.08)
    }

    func testTheSamePitchSungAgainIsANewNote() {
        func count(_ gap: Double) -> Int {
            let notes = (0..<3).map { SyntheticVoice.Note(midi: 57, start: 0.2 + 0.5 * Double($0), duration: 0.5 - gap, vowel: .a) }
            let x = sound(voice().sing(notes).audio), trace = PitchTracker.trace(x)
            return NoteFinder.notes(trace, sound: x, tuning: 0).count
        }
        XCTAssertEqual(count(0.08), 3, "do do do with short gaps")
        XCTAssertEqual(count(0), 3, "do do do on one breath")
    }

    func testAHeldNoteStaysOneNote() {
        for vibrato in [0.0, 50, 100] {
            let x = sound(voice(vibrato: vibrato).sing([.init(midi: 55, start: 0.2, duration: 3, vowel: .o)]).audio), trace = PitchTracker.trace(x)
            let notes = NoteFinder.notes(trace, sound: x, tuning: 0)
            XCTAssertEqual(notes.map(\.midi), [55], "vibrato \(vibrato)")
        }
    }

    // MARK: Several voices, no melody (E02-REQ-06, 07)

    func testOvertonesAreNotOtherVoices() {
        func event(_ from: Int, _ to: Int, _ pitch: Int, _ loud: Double) -> BasicPitch.NoteEvent { .init(startFrame: from, endFrame: to, pitch: pitch, amplitude: loud) }
        XCTAssertEqual(Listener.shareOfTogether([]), 0)
        XCTAssertEqual(Listener.shareOfTogether([event(0, 100, 60, 0.6), event(0, 100, 72, 0.5), event(0, 60, 79, 0.5)]), 0, "octave and twelfth")
        XCTAssertEqual(Listener.shareOfTogether([event(0, 100, 60, 0.6), event(0, 100, 64, 0.5)]), 1, "a third is a second voice")
        XCTAssertEqual(Listener.shareOfTogether([event(0, 100, 60, 0.6), event(0, 100, 64, 0.2)]), 0, "a faint ghost note is not")
        XCTAssertEqual(Listener.shareOfTogether([event(0, 90, 60, 0.6), event(90, 100, 60, 0.6), event(90, 100, 67, 0.6)]), 0.1, accuracy: 1e-9)
    }

    // MARK: Key (E02-REQ-10, OKR-5)

    func testTheKeyIsHeardInAllTwelveKeys() {
        var first = 0, three = 0, all = 0
        for song in Song.all {
            for up in 0..<12 {
                let right = Key(tonic: song.key.tonic + up, mode: song.key.mode), ranked = KeyFinder.rank(song.heard(transposedBy: up))
                all += 1
                if ranked[0].key == right { first += 1 }
                if ranked.prefix(3).contains(where: { $0.key == right }) { three += 1 }
                XCTAssertLessThanOrEqual(ranked.prefix(3).reduce(0) { $0 + $1.confidence }, 1 + 1e-9)
                XCTAssertEqual(ranked.map(\.confidence), ranked.map(\.confidence).sorted(by: >))
            }
        }
        print(String(format: "OKR-5 right key first: %.0f %%, among three: %.0f %%", 100 * Double(first) / Double(all), 100 * Double(three) / Double(all)))
        XCTAssertGreaterThanOrEqual(Double(first) / Double(all), 0.9)
        XCTAssertEqual(three, all)
    }

    /// Singers often record a phrase, not a whole song.
    func testTheKeyOfAFirstHalfIsUsuallyAmongThree() {
        let found = Song.all.filter { song in
            let notes = song.heard()
            return KeyFinder.rank(Array(notes.prefix(notes.count / 2))).prefix(3).contains { $0.key == song.key }
        }
        XCTAssertGreaterThanOrEqual(found.count, 13, "of \(Song.all.count)")
    }

    // MARK: Beat (E02-REQ-13 to 15)

    func testTheTempoIsHeard() {
        for (i, song) in Song.all.enumerated() {
            for speed in [0.8, 1, 1.2] {
                var random = SeededRandom(seed: UInt64(i))
                let notes = song.heard(speed: speed).map { n -> SungNote in
                    var n = n
                    n.start += 0.03 * (random.unit() + random.unit() - 1) // people are not machines
                    return n
                }
                let bpm = song.beatsPerMinute * speed
                guard let grid = BeatFinder.grid(notes, duration: notes.last!.end + 0.3) else { XCTFail(song.name); continue }
                let ratio = grid.beatsPerMinute / bpm
                XCTAssertTrue([0.5, 1, 2].contains { abs(ratio / $0 - 1) < 0.03 }, "\(song.name) at \(bpm): heard \(grid.beatsPerMinute)")
                XCTAssertGreaterThan(grid.confidence, 0.5, song.name)
            }
        }
    }

    func testFreeSingingHasNoBeat() {
        for seed in 0..<40 {
            var random = SeededRandom(seed: UInt64(seed)), t = 0.4, notes: [SungNote] = []
            for _ in 0..<30 {
                let length = 0.2 + 1.3 * random.unit()
                notes.append(SungNote(start: t, end: t + length * 0.9, midi: 60 + random.int(0...7)))
                t += length
            }
            XCTAssertLessThan(BeatFinder.grid(notes, duration: t)?.confidence ?? 0, 0.5, "seed \(seed)")
        }
        XCTAssertNil(BeatFinder.grid(Song.mary.heard().dropLast(22), duration: 5), "four notes are no beat")
    }

    func testAChosenTempoIsKeptExactly() throws {
        let grid = try XCTUnwrap(BeatChoice(beatsPerMinute: 88, beatsPerBar: 3, downbeat: 2).grid(heard: nil, duration: 60))
        XCTAssertEqual(grid.beatsPerMinute, 88, accuracy: 1e-9)
        XCTAssertEqual(grid.confidence, 1)
        XCTAssertLessThanOrEqual(grid.beats[0], 0)
        XCTAssertGreaterThan(grid.beats[1], 0)
        XCTAssertGreaterThanOrEqual(grid.beats.last!, 60)
        let down = Int(grid.beat(at: 2).rounded())
        XCTAssertEqual(grid.time(ofBeat: Double(down)), 2, accuracy: 1e-9)
        XCTAssertTrue(grid.startsBar(down)); XCTAssertTrue(grid.startsBar(down + 3)); XCTAssertFalse(grid.startsBar(down + 1))
        for t in [-1, 0, 0.3, 17.77, 59, 70] { XCTAssertEqual(grid.time(ofBeat: grid.beat(at: t)), t, accuracy: 1e-9) }
        let uneven = BeatGrid(beats: [0, 0.5, 1.1, 1.5], beatsPerBar: 4, firstBar: 0, confidence: 1)
        XCTAssertEqual(uneven.beat(at: 0.8), 1.5, accuracy: 1e-9)
        XCTAssertEqual(uneven.time(ofBeat: 2.5), 1.3, accuracy: 1e-9)
        for downbeat in [-0.7, 0, 0.1, 5] {
            let g = try XCTUnwrap(BeatChoice(beatsPerMinute: 120, downbeat: downbeat).grid(heard: nil, duration: 4))
            let k = g.beat(at: downbeat)
            XCTAssertEqual(k, k.rounded(), accuracy: 1e-9); XCTAssertTrue(g.startsBar(Int(k.rounded())), "\(downbeat)")
        }
    }

    /// Singers breathe. Changing the count must not flatten the beats that were heard.
    func testAChangedCountStillFollowsTheSinging() throws {
        let heard = BeatGrid(beats: [0.4, 1, 1.7, 2.3, 2.8, 3.5, 4.1, 4.6, 5.2], beatsPerBar: 4, firstBar: 1, confidence: 0.9)
        var choice = BeatChoice(from: heard)
        XCTAssertEqual(try XCTUnwrap(choice.grid(heard: heard, duration: 6)).beats, heard.beats)
        XCTAssertEqual(choice.downbeat, 1)
        choice.beatsPerBar = 3; choice.downbeat = 1.75 // near the third beat
        var grid = try XCTUnwrap(choice.grid(heard: heard, duration: 6))
        XCTAssertEqual(grid.beats, heard.beats)
        XCTAssertEqual(heard.beats.indices.filter(grid.startsBar), [2, 5, 8])
        choice.change(.double)
        grid = try XCTUnwrap(choice.grid(heard: heard, duration: 6))
        XCTAssertEqual(Array(grid.beats.prefix(4)), [0.4, 0.7, 1, 1.35])
        XCTAssertTrue(grid.startsBar(Int(grid.beat(at: 1.7).rounded())))
        choice.change(.half); choice.change(.half)
        grid = try XCTUnwrap(choice.grid(heard: heard, duration: 6))
        XCTAssertEqual(grid.beats, [0.4, 1.7, 2.8, 4.1, 5.2], "every second beat, with the one at which the singer starts a bar")
        choice.change(.half)
        XCTAssertEqual(choice.pace, .half, "there is no quarter pace")
        choice.set(90); choice.change(.double)
        XCTAssertEqual(choice.beatsPerMinute, 180)
        XCTAssertNil(BeatChoice().grid(heard: nil, duration: 6))
        XCTAssertEqual(BeatChoice(from: nil).beatsPerMinute, 100, "free singing starts from a walking pace")
    }

    func testTapsMoveTheBeatsUnderThem() throws {
        var choice = BeatChoice(beatsPerMinute: 100, downbeat: 2)
        choice.tapped(120, at: 7.1)
        let grid = try XCTUnwrap(choice.grid(heard: nil, duration: 20))
        let k = grid.beat(at: 7.1)
        XCTAssertEqual(k, k.rounded(), accuracy: 1e-9)
        XCTAssertEqual(choice.downbeat, 2, accuracy: 0.25, "the bar still starts near the old place")
        choice.tapped(90, at: nil)
        XCTAssertEqual(choice.beatsPerMinute, 90)
    }

    func testTapsGiveATempo() {
        var taps = TapTempo(), random = SeededRandom(seed: 3), bpm: Double?
        XCTAssertNil(taps.tap(at: 10))
        for k in 1...8 { bpm = taps.tap(at: 10 + 0.6 * Double(k) + 0.02 * (random.unit() - 0.5)) }
        XCTAssertEqual(bpm!, 100, accuracy: 2)
        XCTAssertNil(taps.tap(at: 60), "a pause starts again")
        XCTAssertEqual(taps.tap(at: 60.5)!, 120, accuracy: 1e-6)
        XCTAssertEqual(BeatChoice(beatsPerMinute: 5_000).beatsPerMinute, 300)
        XCTAssertEqual(BeatChoice(beatsPerMinute: 1).beatsPerMinute, 30)
    }

    // MARK: Names (E02-REQ-12)

    func testSolfege() {
        let c = Key(tonic: 0, mode: .major), a = Key(tonic: 9, mode: .minor)
        XCTAssertEqual([60, 62, 64, 65, 67, 69, 71, 72].map { Solfege.syllable($0, in: c) }, ["do", "re", "mi", "fa", "sol", "la", "ti", "do"])
        XCTAssertEqual([57, 59, 60, 62, 64, 65, 68, 69].map { Solfege.syllable($0, in: a) }, ["la", "ti", "do", "re", "mi", "fa", "si", "la"])
        XCTAssertEqual(Solfege.syllable(61, in: c, next: 62), "di")
        XCTAssertEqual(Solfege.syllable(61, in: c, next: 60), "ra")
        for up in 0..<12 { XCTAssertEqual([64, 62, 60].map { Solfege.syllable($0 + up, in: Key(tonic: up, mode: .major)) }, ["mi", "re", "do"]) }
    }

    func testKeysAndNotesHaveTheirUsualNames() {
        XCTAssertEqual(Key.all.filter { $0.mode == .major }.map(\.shortName), ["C", "D♭", "D", "E♭", "E", "F", "F♯", "G", "A♭", "A", "B♭", "B"])
        XCTAssertEqual(Key.all.filter { $0.mode == .minor }.map(\.shortName), ["Cm", "C♯m", "Dm", "E♭m", "Em", "Fm", "F♯m", "Gm", "G♯m", "Am", "B♭m", "Bm"])
        XCTAssertEqual(Key(tonic: 1, mode: .major).name, "D♭ major")
        XCTAssertEqual(PitchClass.fullName(60), "C4"); XCTAssertEqual(PitchClass.fullName(59), "B3"); XCTAssertEqual(PitchClass.fullName(61, in: Key(tonic: 1, mode: .major)), "D♭4")
    }

    func testANoteIsFoundByItsTime() {
        let notes = [SungNote(start: 1, end: 1.5, midi: 60), SungNote(start: 1.5, end: 2, midi: 62), SungNote(start: 3, end: 4, midi: 64)]
        XCTAssertEqual([0, 1, 1.2, 1.5, 2.5, 3.9, 4].map { notes.index(atOrAfter: $0) }, [0, 0, 0, 1, 2, 2, nil])
        XCTAssertEqual([0, 1, 1.2, 1.5, 2.5, 3.9, 4].map { notes.index(at: $0) }, [nil, 0, 0, 1, nil, 2, nil])
        XCTAssertNil([SungNote]().index(atOrAfter: 0))
    }

    // MARK: Choices (E02-REQ-11, E02-REQ-14, INV-6)

    func testWhatTheSingerChoseCountsMoreThanWhatWasHeard() throws {
        var take = Take(name: "x", createdAt: Date(timeIntervalSince1970: 0), origin: .recorded, duration: 20, audioPath: "Takes/x/audio.wav")
        let heard = Listener.listen(to: voice().sing(Song.mary.sung()).audio)
        XCTAssertEqual(take.key(heard), Key(tonic: 0, mode: .major))
        XCTAssertEqual(take.beats(heard), heard.beats)
        XCTAssertNil(take.key(nil)); XCTAssertNil(take.beats(nil))
        take.chosenKey = Key(tonic: 7, mode: .major)
        take.chosenBeat = BeatChoice(beatsPerMinute: 88)
        let opened = try TakeStore.decoder.decode(Take.self, from: TakeStore.encoder.encode(take))
        XCTAssertEqual(opened, take)
        let again = Listener.listen(to: voice(9).sing(Song.mary.sung()).audio) // heard once more
        XCTAssertEqual(opened.key(again), Key(tonic: 7, mode: .major))
        XCTAssertEqual(try XCTUnwrap(opened.beats(again)).beatsPerMinute, 88, accuracy: 1e-9)
        var unsure = heard; unsure.beats?.confidence = 0.3
        take.chosenBeat = nil
        XCTAssertNil(take.beats(unsure), "the singing counts as free")
    }

    func testAnOlderTakeStillOpens() throws {
        let old = #"{"audioPath":"Takes/A/audio.wav","createdAt":"2026-12-23T00:00:00Z","duration":3,"id":"6F9619FF-8B86-D011-B42D-00C04FC964FF","name":"From 0.4.0","origin":"recorded","version":1}"#
        let take = try TakeStore.decoder.decode(Take.self, from: Data(old.utf8))
        XCTAssertEqual(take.name, "From 0.4.0"); XCTAssertNil(take.chosenKey); XCTAssertNil(take.chosenBeat)
    }

    // MARK: All together

    func testAWholeTakeIsHeard() throws {
        let sung = voice(tuning: -18).sing(Song.mary.sung())
        let began = Date()
        let heard = Listener.listen(to: sung.audio)
        print(String(format: "OKR-7 listening to %.0f s took %.2f s", sung.audio.duration, Date().timeIntervalSince(began)))
        XCTAssertEqual(heard.keys.count, 3)
        XCTAssertEqual(heard.keys[0].key, Song.mary.key)
        XCTAssertFalse(heard.hasSeveralVoices)
        XCTAssertEqual(try XCTUnwrap(heard.beats).beatsPerMinute, 104, accuracy: 3)
        XCTAssertEqual(Array(Solfege.syllables(heard.notes, in: heard.keys[0].key).prefix(3)), ["mi", "re", "do"])
        XCTAssertEqual(try JSONDecoder().decode(Analysis.self, from: JSONEncoder().encode(heard)), heard, "nothing is lost by storing it")
    }
}
