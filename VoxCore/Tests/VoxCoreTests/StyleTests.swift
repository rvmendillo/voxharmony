import XCTest
@testable import VoxCore
import VoxDemo

/// The styles from the samples, jazz, and the improvised line (E05).
final class StyleTests: XCTestCase {
    private let c = Key(tonic: 0, mode: .major)

    private func line(_ midi: [Int], step: Double = 0.7) -> [SungNote] {
        midi.enumerated().map { SungNote(start: Double($0.offset) * step, end: Double($0.offset + 1) * step, midi: $0.element) }
    }

    private func over(_ chord: Chord) -> [ChordSpan] { [ChordSpan(start: 0, end: 1_000, chord: chord)] }

    private func plan(_ midi: [Int], _ style: String, _ chord: Chord) -> [[Int]] {
        HarmonyPlanner.plan(line(midi), style: .with(id: style), key: c, chords: over(chord)).map { $0.map(\.target) }
    }

    /// The gaps between neighbours, from the lowest note up, lead included.
    private func gaps(_ lead: Int, _ voices: [Int]) -> [Int] {
        let all = (voices + [lead]).sorted()
        return zip(all.dropFirst(), all).map { $0 - $1 }
    }

    /// E05-REQ-01: root, third and fifth, close together, with the lead on top.
    func testAcapellaTriadCompletesAChordUnderTheLead() {
        for (lead, expected) in [(60, [55, 52]), (64, [60, 55]), (67, [64, 60])] { XCTAssertEqual(plan([lead], "acapella-triad", Chord(0)).map { $0[0] }, expected) }
        for chord in Chord.family(of: c) + [Chord(4), Chord(9), Chord(10)] {
            for lead in 60...72 where chord.contains(lead) {
                let voices = plan([lead], "acapella-triad", chord).map { $0[0] }, all = voices + [lead]
                XCTAssertEqual(Set(all.map(PitchClass.of)), Set(chord.classes)); XCTAssertLessThan(all.max()! - all.min()!, 12); XCTAssertEqual(all.max(), lead)
            }
        }
    }

    /// INV-7: the triad gives the owner's answer by itself, once below and once an octave lower.
    func testAcapellaTriadKeepsTheSignature() {
        for chord in [Chord(0), Chord(5), Chord(9, .minor), Chord(4)] {
            XCTAssertEqual(plan([64, 62, 60], "acapella-triad", chord), [[60, 57, 55], [55, 53, 52]], "do, la, sol and sol, fa, mi over \(chord.name())")
        }
    }

    /// E05-REQ-02: a fourth, then a third, and an octave double.
    func testChoirStackIsASecondInversionWithOctaves() {
        for chord in Chord.family(of: c).dropLast() {
            for lead in 60...72 where chord.contains(lead) {
                let voices = plan([lead], "choir-stack", chord).map { $0[0] }, g = gaps(lead, voices), all = (voices + [lead]).sorted()
                XCTAssertEqual(PitchClass.of(all[0]), chord.classes[2], "\(chord.name()): the fifth is the lowest")
                XCTAssertEqual(g[0], 5); XCTAssertTrue([3, 4].contains(g[1])); XCTAssertTrue(all.contains(all[0] + 12) || all.contains(all[1] + 12))
            }
        }
        // The lowest voice holds its note while the lead moves through the chord.
        XCTAssertEqual(plan([64, 60, 67, 64], "choir-stack", Chord(0))[2], [55, 55, 55, 55])
    }

    /// E05-REQ-04.
    func testPentatonicParallelStaysTwoStepsApart() {
        let steps = Key.Mode.major.pentatonicSteps
        func place(_ midi: Int) -> Int { 5 * (midi / 12) + steps.firstIndex(of: midi % 12)! }
        var two = 0, all = 0
        for song in Song.all where song.key.mode == .major {
            let notes = song.heard().filter { steps.contains(PitchClass.of($0.midi - song.key.tonic)) }.map { SungNote(start: $0.start, end: $0.end, midi: $0.midi - song.key.tonic) }
            let voices = HarmonyPlanner.plan(notes, style: .with(id: "pentatonic-parallel"), key: c)
            for i in notes.indices {
                let row = ([notes[i].midi] + voices.map { $0[i].target }).map(place)
                for (a, b) in zip(row, row.dropFirst()) { all += 1; if a - b == 2 { two += 1 } }
            }
        }
        XCTAssertGreaterThan(Double(two) / Double(all), 0.9)
    }

    /// E05-REQ-03 and 05: shares of the intervals between neighbouring voices, in percent of the time, measured in the
    /// owner's samples within an octave.
    func testStylesFollowTheIntervalsOfTheirSamples() {
        let samples: [(id: String, shares: [String: Double])] = [
            ("acapella-triad", ["second": 10, "third": 52, "fourth": 29, "fifth": 4, "sixth": 3]),
            ("choir-stack", ["second": 5, "third": 42, "fourth": 34, "fifth": 4, "sixth": 9, "octave": 5]),
            ("open-tides", ["second": 7, "third": 25, "fourth": 26, "fifth": 21, "sixth": 10, "seventh": 4, "octave": 7]),
            ("pentatonic-parallel", ["third": 19, "fourth": 59, "fifth": 16, "octave": 6]),
        ]
        let names = [1: "second", 2: "second", 3: "third", 4: "third", 5: "fourth", 6: "tritone", 7: "fifth", 8: "sixth", 9: "sixth", 10: "seventh", 11: "seventh", 12: "octave"]
        for sample in samples {
            var time: [String: Double] = [:], all = 0.0
            for song in Song.all {
                let notes = song.heard(), voices = HarmonyPlanner.plan(notes, style: .with(id: sample.id), key: song.key, chords: song.chordSpans())
                for i in notes.indices {
                    for gap in gaps(notes[i].midi, voices.map { $0[i].target }) where gap > 0 && gap <= 12 { time[names[gap]!, default: 0] += notes[i].duration; all += notes[i].duration }
                }
            }
            let shares = time.mapValues { 100 * $0 / all }
            print("\(sample.id):", Set(names.values).sorted().map { String(format: "%@ %.0f/%.0f", $0, shares[$0] ?? 0, sample.shares[$0] ?? 0) }.joined(separator: ", "))
            for name in Set(names.values) { XCTAssertEqual(shares[name] ?? 0, sample.shares[name] ?? 0, accuracy: 15, "\(sample.id), \(name)") }
            if sample.id == "open-tides" { XCTAssertGreaterThan((shares["fourth"] ?? 0) + (shares["fifth"] ?? 0), 1.5 * (shares["third"] ?? 0)) }
        }
    }

    /// E05-REQ-06 and 08.
    func testTheOldStylesKeepTheirBalance() {
        let expected: [String: [(Double, Double)]] = ["wide-halo": [(0.42, -0.58), (0.48, 0.44), (0.18, -0.18), (0.14, 0.18)], "jazz-color": [(0.52, 0.44), (0.46, -0.44)],
                                                      "pop-jazz-stack": [(0.52, 0.36), (0.44, -0.46), (0.28, 0.62)]]
        for (id, voices) in expected {
            let style = Style.with(id: id)
            XCTAssertEqual(style.id, id); XCTAssertEqual(style.voices.count, voices.count)
            for (voice, (level, pan)) in zip(style.voices, voices) { XCTAssertEqual(voice.strip.level, level * 0.72, accuracy: 1e-9); XCTAssertEqual(voice.strip.pan, pan) }
        }
        XCTAssertEqual(Style.all.count, 13)
        XCTAssertEqual(Set(Style.all.map { style in HarmonyPlanner.plan(Song.mary.heard(), style: style, key: c, chords: Song.mary.chordSpans()).map { $0.map(\.target) } }).count, 12, "each has its own notes; the humming choir sings those of Full Acapella")
    }

    /// E05-REQ-07.
    func testJazzVoicesSingThirdsSeventhsAndNinths() {
        XCTAssertEqual(JazzVoice.colours(of: Chord(0), in: c), [4, 11, 2]); XCTAssertEqual(JazzVoice.colours(of: Chord(7), in: c), [11, 5, 9])
        XCTAssertEqual(JazzVoice.colours(of: Chord(2, .minor), in: c), [5, 0, 4]); XCTAssertEqual(JazzVoice.colours(of: Chord(4), in: Key(tonic: 9, mode: .minor)), [8, 2, 5])
        for song in Song.all {
            let notes = song.heard(), chords = song.chordSpans(), voices = HarmonyPlanner.plan(notes, style: .with(id: "jazz-color"), key: song.key, chords: chords)
            var moves = 0.0, count = 0.0
            for voice in voices {
                for (i, note) in voice.enumerated() {
                    let distance = abs(note.target - note.lead)
                    XCTAssertTrue((3...11).contains(distance) || distance == 12 - 3, "\(song.name)")
                    if i > 0 { moves += Double(abs(note.target - voice[i - 1].target)); count += 1 }
                    guard notes[i].duration >= HarmonyPlanner.held, let chord = chords.chord(from: note.start, to: note.end) else { continue }
                    XCTAssertTrue(JazzVoice.colours(of: chord, in: song.key).contains(PitchClass.of(note.target)), "\(song.name): \(note.target) over \(chord.name())")
                }
            }
            XCTAssertLessThan(moves / count, 3, "\(song.name): the voices move little")
            for voice in voices {
                var longest = 0, same = 0
                for (a, b) in zip(voice, voice.dropFirst()) {
                    if a.lead == b.lead { continue }
                    same = a.target == b.target ? same + 1 : 0
                    longest = max(longest, same)
                }
                XCTAssertLessThan(longest, 5, "\(song.name): but they do move")
            }
        }
    }

    // MARK: A cappella

    /// E05-REQ-12: the bass sings the root, deep below the lead, and does not leap about.
    func testTheBassSingsTheRoot() {
        for song in Song.all {
            let chords = song.chordSpans(), notes = song.heard()
            for id in ["full-acapella", "barbershop", "humming-choir"] {
                let style = Style.with(id: id), i = style.voices.firstIndex { $0.rule == .bass }!, plan = HarmonyPlanner.plan(notes, style: style, key: song.key, chords: chords), bass = plan[i]
                for (k, note) in bass.enumerated() {
                    XCTAssertTrue(HarmonyPlanner.range.contains(note.target))
                    XCTAssertLessThanOrEqual(note.target, note.lead - 8, song.name)
                    XCTAssertEqual(plan.map { $0[k].target }.min(), note.target, "\(song.name): nobody sings below the bass")
                    if k > 0 { XCTAssertLessThanOrEqual(abs(note.target - bass[k - 1].target), 12) }
                }
                let right = bass.filter { note in chords.chord(from: note.start, to: note.end).map { PitchClass.of($0.root) == PitchClass.of(note.target) } ?? true }.count
                XCTAssertGreaterThan(Double(right) / Double(bass.count), 0.7, song.name)
            }
        }
    }

    /// E05-REQ-13: with the bass, the group sings the whole chord under every held note of it.
    func testTheGroupSingsTheWholeChord() {
        for chord in Chord.family(of: c).dropLast() {
            for lead in 60...72 where chord.contains(lead) {
                let all = plan([lead], "full-acapella", chord).map { $0[0] } + [lead]
                XCTAssertEqual(Set(all.map(PitchClass.of)), Set(chord.classes), chord.name()); XCTAssertEqual(Set(all).count, 5)
            }
        }
    }

    /// The same with a seventh: the bass has the root, and third, fifth and seventh are shared.
    func testTheGroupSingsSevenths() {
        for kind in [Chord.Kind.dominant7, .minor7, .major7, .halfDiminished, .diminished7] {
            for root in 0..<12 {
                let chord = Chord(root, kind)
                for lead in 58...74 where chord.contains(lead) {
                    let group = plan([lead], "full-acapella", chord).map { $0[0] }, all = group + [lead], isRoot = PitchClass.of(lead) == PitchClass.of(root)
                    // The seventh of a major seventh chord would rub against a lead on the root.
                    let wanted = isRoot && kind == .major7 ? chord.triad.classes : chord.classes
                    XCTAssertEqual(Set(all.map(PitchClass.of)), Set(wanted), "\(chord.name()) under \(lead)")
                    XCTAssertEqual(PitchClass.of(group[3]), PitchClass.of(root)); XCTAssertEqual(group.min(), group[3])
                    XCTAssertFalse(group.contains { abs($0 - lead) == 1 }, "\(chord.name()) under \(lead)")
                    // Four parts sing the seventh too. Under a root they can do without the fifth.
                    let four = Set((plan([lead], "barbershop", chord).map { $0[0] } + [lead]).map(PitchClass.of))
                    XCTAssertTrue(four.isSuperset(of: isRoot ? wanted.filter { $0 != PitchClass.of(root + (chord.kind.steps[2])) } : wanted), "\(chord.name()) under \(lead)")
                    XCTAssertFalse(plan([lead], "acapella-triad", chord).contains { !chord.triad.contains($0[0]) } && chord.triad.contains(lead), "without a bass it stays plain")
                }
            }
        }
    }

    /// E05-REQ-14: no words, no hiss, the same notes.
    func testAHumHasNoConsonants() {
        let sung = SyntheticVoice().sing([.init(midi: 55, start: 0.1, duration: 0.5), .init(midi: 55, start: 0.8, duration: 0.5, consonant: .s)]).audio, heard = Listener.listen(to: sung)
        let notes = [PlannedNote(start: 0, end: 2, lead: 55, target: 60)], shifter = VoiceShifter(sung.channels[0], sampleRate: 44_100, trace: heard.trace)
        func stem(_ hum: Bool) -> [Float] { VoiceRenderer.stems([notes], parts: [Voice("x", "", .octaves(0), level: 1, pan: 0, isHummed: hum)], with: shifter, seed: 1, looseness: 0)![0] }
        func rms(_ x: [Float], _ from: Double, _ to: Double) -> Float { AudioSamples(sampleRate: 44_100, channels: [Array(x[Int(from * 44_100)..<Int(to * 44_100)])]).rms }
        let hum = stem(true), words = stem(false)
        XCTAssertLessThan(rms(hum, 0.72, 0.77), 0.1 * rms(words, 0.72, 0.77))
        XCTAssertEqual(rms(hum, 0.2, 0.5) / rms(words, 0.2, 0.5), 1, accuracy: 0.25)
        XCTAssertEqual(Listener.listen(to: AudioSamples(sampleRate: 44_100, channels: [hum])).notes.map(\.midi), [60, 60])
    }

    /// E05-REQ-15: every hit lies on the singer's own beats, also when they breathe.
    func testTheBeatboxFollowsTheSinger() throws {
        let grid = BeatGrid(beats: [0.4, 1, 1.7, 2.3, 2.8, 3.5, 4.1, 4.6, 5.2], beatsPerBar: 4, firstBar: 1, confidence: 0.9)
        let easy = try XCTUnwrap(Beatbox(id: "easy-pop", beats: grid)), hits = easy.times(until: 6)
        XCTAssertEqual(hits.filter { $0.sound == .snare }.map(\.time), grid.beats.filter { [1, 3].contains(PitchClass.wrap(Int(grid.beat(at: $0).rounded()) - 1, 4)) })
        XCTAssertTrue(hits.contains { $0.sound == .kick && abs($0.time - 1) < 1e-9 }, "one is a kick")
        for bar in 2...7 {
            var other = grid; other.beatsPerBar = bar
            for pattern in Beatbox.all { XCTAssertFalse(try XCTUnwrap(Beatbox(id: pattern.id, beats: other)).times(until: 6).isEmpty, "\(pattern.id) in \(bar)") }
        }
        XCTAssertNil(Beatbox(id: "no such", beats: grid))
        let sound = easy.sound(count: 6 * 44_100, sampleRate: 44_100, loudness: 0.1, seed: 5)
        XCTAssertEqual(sound, easy.sound(count: 6 * 44_100, sampleRate: 44_100, loudness: 0.1, seed: 5))
        XCTAssertGreaterThan(sound.map(abs).max()!, 0.2); XCTAssertLessThan(sound.map(abs).max()!, 0.8)
        func energy(_ t: Double) -> Float { sound[Int(t * 44_100)..<Int((t + 0.03) * 44_100)].reduce(0) { $0 + $1 * $1 } }
        XCTAssertGreaterThan(energy(1), 20 * energy(0.95 - 0.03))
    }

    func testABeatboxJoinsEveryStyle() throws {
        let audio = SyntheticVoice().sing(Song.mary.sung()).audio, heard = Listener.listen(to: audio)
        var take = Take(name: "x", createdAt: Date(timeIntervalSince1970: 0), origin: .recorded, audioPath: "a.wav")
        take.styleID = Style.solo.id
        XCTAssertNil(Arrangement(take, heard))
        take.beatbox = "doo-wop"
        take.strips[1].level = 0.33
        let made = try XCTUnwrap(Arrangement(take, heard)), stems = try XCTUnwrap(made.sing(heard, with: VoiceShifter(audio.voice(), sampleRate: 44_100, trace: heard.trace))).stems
        XCTAssertEqual(stems.count, 1); XCTAssertEqual(stems[0].count, audio.frameCount); XCTAssertGreaterThan(stems[0].map(abs).max()!, 0.05)
        take.styleID = "full-acapella"; take.rollAdLib()
        XCTAssertEqual(take.strips.count, 7); XCTAssertEqual(take.strips[6].level, 0.33, "its balance goes with it")
        take.adLibSeed = nil
        XCTAssertEqual(take.strips.last?.level, 0.33)
        // Free singing: the best guess counts, and without any there is no beatbox.
        var unsure = heard; unsure.beats?.confidence = 0.1
        XCTAssertNil(take.beats(unsure)); XCTAssertEqual(try XCTUnwrap(Arrangement(take, unsure)).beatbox?.beats, unsure.beats)
        var free = heard; free.beats = nil
        XCTAssertEqual(try XCTUnwrap(Arrangement(take, free)).beatbox, nil)
    }

    // MARK: The improvised line

    /// E05-REQ-09.
    func testLongNotesGetARunAndShortOnesSilence() {
        let notes = [SungNote(start: 0, end: 0.3, midi: 60), SungNote(start: 0.3, end: 0.6, midi: 62), SungNote(start: 0.6, end: 1.8, midi: 64), SungNote(start: 2, end: 2.3, midi: 60)]
        for seed in 0..<50 as Range<UInt64> {
            let single = AdLib.line([SungNote(start: 0, end: 0.6, midi: 64)], key: c, chords: [Chord(0)], beat: 0.6, seed: seed)
            XCTAssertTrue([2, 3].contains(single.count), "a small turn for a single beat"); XCTAssertNotEqual(single[0].target, single[1].target)
            let run = AdLib.line(notes, key: c, chords: notes.map { _ in Chord(0) }, beat: 0.6, seed: seed)
            XCTAssertGreaterThanOrEqual(run.count, 3)
            XCTAssertEqual(run[0].start, 0.6); XCTAssertEqual(run.last!.end, 1.8, accuracy: 1e-9)
            for (a, b) in zip(run, run.dropFirst()) { XCTAssertEqual(a.end, b.start, accuracy: 1e-9); XCTAssertNotEqual(a.target, b.target, "it moves") }
            XCTAssertTrue(run.allSatisfy { $0.end - $0.start >= 0.1 })
        }
    }

    /// E05-REQ-10.
    func testEveryRunStartsAndEndsOnTheChordAndStaysInKey() {
        var random = SeededRandom(seed: 3), outside = 0
        for seed in 0..<1_000 as Range<UInt64> {
            let key = Key.all[random.int(0...23)], family = Chord.family(of: key), chord = family[random.int(0...(family.count - 1))], lead = random.int(50...70)
            let run = AdLib.line([SungNote(start: 0, end: 2, midi: lead)], key: key, chords: [chord], beat: 0.5, seed: seed).map(\.target)
            XCTAssertTrue(chord.contains(run[0])); XCTAssertTrue(chord.contains(run.last!), "\(run) over \(chord.name())")
            let strange = run.filter { !key.contains($0) && !chord.contains($0) }.count
            XCTAssertLessThanOrEqual(strange, 1); outside += strange
            XCTAssertTrue(run.allSatisfy { $0 > lead && $0 <= lead + 16 })
            XCTAssertLessThanOrEqual(zip(run, run.dropFirst()).map { abs($0 - $1) }.max()!, 9)
        }
        XCTAssertGreaterThan(outside, 20, "some have an approach note")
    }

    /// E05-REQ-11, AD-8.
    func testReRollGivesAnotherLine() throws {
        let notes = Song.mary.heard(), key = c
        var take = Take(name: "x", createdAt: Date(timeIntervalSince1970: 0), origin: .recorded, audioPath: "a.wav")
        XCTAssertEqual(take.style.voices.count, 2)
        func line() -> [PlannedNote] { HarmonyPlanner.plan(notes, style: take.style, key: key, beat: 0.58, seed: take.adLibSeed ?? 0).last! }
        take.rollAdLib()
        XCTAssertEqual(take.style.voices.count, 3); XCTAssertEqual(take.strips.count, 4)
        let first = line()
        XCTAssertEqual(line(), first, "the same seed gives the same line")
        take.strips[3].level = 0.11
        take.rollAdLib()
        XCTAssertNotEqual(line(), first)
        let second = line()
        take.rollAdLib()
        XCTAssertNotEqual(line(), second)
        let opened = try TakeStore.decoder.decode(Take.self, from: TakeStore.encoder.encode(take))
        XCTAssertEqual(opened, take)
        take.adLibSeed = nil
        take.strips[1].level = 0.2
        XCTAssertEqual(take.strips.count, 3)
        take.rollAdLib()
        XCTAssertEqual(take.strips[3].level, 0.11, "its strip was kept while it was away")
    }

    func testTheImprovisedVoiceIsSilentBetweenItsNotes() throws {
        let audio = SyntheticVoice().sing(Song.mary.sung()).audio, heard = Listener.listen(to: audio)
        var take = Take(name: "x", createdAt: Date(timeIntervalSince1970: 0), origin: .recorded, audioPath: "a.wav")
        take.styleID = Style.solo.id
        take.rollAdLib()
        let arrangement = try XCTUnwrap(Arrangement(take, heard)), plan = arrangement.plan[0]
        XCTAssertEqual(arrangement.parts.map(\.rule), [.improvised])
        let stem = try XCTUnwrap(arrangement.sing(heard, with: VoiceShifter(audio.mono(), sampleRate: 44_100, trace: heard.trace))).stems[0]
        func loudness(_ from: Double, _ to: Double) -> Float { let part = stem[Int(from * 44_100)..<Int(to * 44_100)]; return (part.reduce(0) { $0 + $1 * $1 } / Float(part.count)).squareRoot() }
        XCTAssertGreaterThan(plan.count, 3)
        for note in plan { XCTAssertGreaterThan(loudness(note.start + 0.04, note.end - 0.02), 0.01) }
        for (a, b) in zip(plan, plan.dropFirst()) where b.start - a.end > 0.4 { XCTAssertEqual(loudness(a.end + 0.15, b.start - 0.15), 0) }
        // What is planned is what sounds.
        let trace = PitchTracker.trace(DSP.resample(stem, from: 44_100, to: PitchTracker.analysisRate))
        var right = 0
        for note in plan {
            let middle = trace.index(at: note.start + 0.6 * (note.end - note.start))
            if trace.isVoiced(middle), abs(Double(trace.midi[middle]) - Double(note.target)) < 0.5 { right += 1 }
        }
        XCTAssertGreaterThan(Double(right) / Double(plan.count), 0.85)
    }
}
