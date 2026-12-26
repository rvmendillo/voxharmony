import XCTest
@testable import VoxCore
import VoxDemo

/// Chords from sound, and a take in a song.
final class SoundChordTests: XCTestCase {
    private static let songs = Song.all.enumerated().filter { [0, 3, 5, 9, 11, 14].contains($0.offset) }.map(\.element)

    private func analysisSound(_ x: [Float]) -> [Float] { Listener.analysisSound(AudioSamples(sampleRate: 44_100, channels: [x])) }

    private func sum(_ parts: [[Float]]) -> [Float] {
        var out = [Float](repeating: 0, count: parts.map(\.count).max()!)
        for part in parts { for i in part.indices { out[i] += part[i] } }
        return out
    }

    /// Share of the time with the right root and third.
    private func right(_ read: [ChordSpan], _ truth: [ChordSpan]) -> Double {
        var good = 0.0, all = 0.0
        for t in stride(from: truth[0].start + 0.05, to: truth.last!.end, by: 0.1) {
            all += 1
            guard let i = read.index(at: t), let j = truth.index(at: t), let a = read[i].chord, let b = truth[j].chord else { continue }
            if a.root == b.root, a.contains(a.root + 4) == b.contains(b.root + 4) { good += 1 }
        }
        return good / all
    }

    /// E04-REQ-07 and 12: a guitar alone, with drums, and with a singer on top.
    func testChordsAreReadFromSound() {
        var alone: [Double] = [], together: [Double] = []
        for song in SoundChordTests.songs {
            let truth = song.chordSpans(), beat = 60 / song.beatsPerMinute, guitar = SyntheticBand.guitar(truth, beat: beat)
            let drum = SyntheticBand.drum(beat: beat, seconds: Double(guitar.count) / 44_100), voice = SyntheticVoice().sing(song.sung()).audio.channels[0]
            alone.append(right(SoundChords.read(analysisSound(sum([guitar, drum]))), truth))
            together.append(right(SoundChords.read(analysisSound(sum([guitar, voice]))), truth))
        }
        func mean(_ v: [Double]) -> Double { v.reduce(0, +) / Double(v.count) }
        print(String(format: "Chords from sound: %.0f %% with drums, %.0f %% with a singer", 100 * mean(alone), 100 * mean(together)))
        XCTAssertGreaterThan(mean(alone), 0.85)
        XCTAssertGreaterThan(mean(together), 0.8)
    }

    func testWithBeatsChordsChangeOnlyThere() {
        let song = Song.mary, truth = song.chordSpans(), beat = 60 / song.beatsPerMinute, x = analysisSound(SyntheticBand.guitar(truth, beat: beat))
        let beats = (0..<40).map { 0.4 + Double($0) * beat }, read = SoundChords.read(x, beats: BeatGrid(beats: beats, beatsPerBar: 4, firstBar: 0, confidence: 1))
        for span in read.dropFirst() { XCTAssertLessThan(beats.map { abs($0 - span.start) }.min()!, 1e-9) }
        XCTAssertGreaterThan(right(read, truth), 0.9)
        for (a, b) in zip(read, read.dropFirst()) { XCTAssertEqual(a.end, b.start); XCTAssertNotEqual(a.chord, b.chord) }
    }

    /// E04-REQ-13: the singer corrects the tempo, and the chords are read again on those beats, without the sound.
    func testChordsFollowTheTempoOfTheSinger() throws {
        let song = Song.mary, truth = song.chordSpans(), beat = 60 / song.beatsPerMinute, x = analysisSound(SyntheticBand.guitar(truth, beat: beat))
        var heard = Listener.listen(to: x, trace: PitchTracker.trace(x), events: [])
        heard.hasSeveralVoices = true
        heard.readChords(in: x, strengths: nil)
        // From the store, as when the app was started again.
        heard = try TakeStore.decoder.decode(Analysis.self, from: TakeStore.encoder.encode(heard))
        var take = Take(name: "a", createdAt: Date(timeIntervalSince1970: 0), origin: .imported, duration: heard.duration, audioPath: "a.wav")
        XCTAssertEqual(ChordSheet(take, heard).recording, heard.chords, "nothing chosen, nothing read again")
        take.chosenBeat = BeatChoice(beatsPerMinute: song.beatsPerMinute, beatsPerBar: 4, downbeat: truth[0].start)
        let sheet = ChordSheet(take, heard), read = try XCTUnwrap(sheet.recording), grid = try XCTUnwrap(take.beats(heard))
        for span in read.dropFirst() { let k = grid.beat(at: span.start); XCTAssertEqual(k, k.rounded(), accuracy: 1e-6) }
        XCTAssertGreaterThan(right(read, truth), 0.93)
        XCTAssertEqual(ChordSheet(take, heard, before: sheet), sheet)
        // Another tempo moves the places where chords can change.
        take.chosenBeat = BeatChoice(beatsPerMinute: 71, beatsPerBar: 3, downbeat: 0.1)
        let other = ChordSheet(take, heard, before: sheet), slow = try XCTUnwrap(take.beats(heard))
        XCTAssertNotEqual(other.recording, sheet.recording)
        for span in other.recording?.dropFirst() ?? [] { let k = slow.beat(at: span.start); XCTAssertEqual(k, k.rounded(), accuracy: 1e-6) }
        take.chosenBeat = nil
        XCTAssertEqual(ChordSheet(take, heard, before: other).recording, heard.chords)
    }

    /// The same for a song, whose beats lie elsewhere than those of the take.
    func testASongIsReadOnTheTempoOfTheSinger() throws {
        let voice = SyntheticVoice().sing(Array(Song.mary.sung().prefix(13))).audio.channels[0], beat = 60 / Song.mary.beatsPerMinute
        let read = SongReading(name: "Band", song: song(voice, at: 2.5, seconds: 30), strengths: nil, take: analysisSound(voice), notes: Song.mary.heard())
        let heard = Listener.listen(to: AudioSamples(sampleRate: 44_100, channels: [voice]))
        var take = Take(name: "a", createdAt: Date(timeIntervalSince1970: 0), origin: .recorded, duration: 8, audioPath: "a.wav")
        // The first beat of the song that lies in the take.
        take.chosenBeat = BeatChoice(beatsPerMinute: Song.mary.beatsPerMinute, beatsPerBar: 4, downbeat: 8 * beat - 2.5)
        let chords = try XCTUnwrap(ChordSheet(take, heard, song: read).song), grid = try XCTUnwrap(take.beats(heard))
        for span in chords where span.start > 0 { let k = grid.beat(at: span.start); XCTAssertEqual(k, k.rounded(), accuracy: 0.08, "the place in the song is known to a few hundredths") }
        var good = 0
        let roots = [0, 5, 7, 0]
        for t in stride(from: 0.2, to: 7.8, by: 0.1) {
            let bar = Int((t + 2.5) / beat / 4), wanted = Chord(roots[bar % 4])
            if chords.chord(from: t, to: t + 0.01) == wanted { good += 1 }
        }
        XCTAssertGreaterThan(good, 66, "of 76")
        // A song that an older build read has no evidence. Its chords stay.
        var old = read; old.evidence = nil
        XCTAssertEqual(ChordSheet(take, heard, song: old).song, old.chords(duration: 8))
    }

    /// The singer says only where the bars begin. The tempo stays that of the song, whatever the singing sounds like.
    func testBarsAreSetOnTheBeatOfTheSong() throws {
        let voice = SyntheticVoice().sing(Array(Song.mary.sung().prefix(13))).audio.channels[0]
        let read = SongReading(name: "Band", song: song(voice, at: 2.5, seconds: 30), strengths: nil, take: analysisSound(voice), notes: Song.mary.heard())
        var heard = Listener.listen(to: AudioSamples(sampleRate: 44_100, channels: [voice]))
        heard.beats = BeatGrid(beatsPerMinute: 71, beatsPerBar: 4, downbeat: 0, duration: 8)
        var take = Take(name: "a", createdAt: Date(timeIntervalSince1970: 0), origin: .recorded, duration: 8, audioPath: "a.wav")
        let base = try XCTUnwrap(take.heardBeats(heard, song: read))
        XCTAssertEqual(base.beatsPerMinute, Song.mary.beatsPerMinute, accuracy: 1.5)
        var choice = BeatChoice(from: base)
        choice.downbeat = base.beats[2]; choice.beatsPerBar = 3
        take.chosenBeat = choice
        let grid = try XCTUnwrap(take.beats(heard, song: read))
        XCTAssertEqual(grid.beatsPerMinute, Song.mary.beatsPerMinute, accuracy: 1.5); XCTAssertEqual(grid.beatsPerBar, 3); XCTAssertTrue(grid.startsBar(2))
        XCTAssertEqual(take.heardBeats(heard)?.beatsPerMinute ?? 0, 71, accuracy: 0.1, "without the song it is the singing")
        // The screen says that a tempo is kept on the players only when there are some.
        XCTAssertTrue(take.hasPlayers(heard, song: read))
        var alone = heard; alone.chordEvidence = nil
        var unsure = read; unsure.place.confidence = 0
        XCTAssertFalse(take.hasPlayers(alone)); XCTAssertFalse(take.hasPlayers(alone, song: unsure))
        XCTAssertLessThan(try XCTUnwrap(SoundBeats.grid(analysisSound(song(voice, at: 2.5, seconds: 30)))).confidence, 1, "one is kept for beats that were set")
    }

    /// Players who slow down, and a tempo that was typed two in a hundred wrong: the beats stay on the strokes.
    func testATempoThatWasSetIsKeptOnThePlayers() {
        var time = 0.4, gap = 0.5, strokes: [(time: Double, weight: Double)] = []
        while time < 60 { strokes.append((time, 1)); if strokes.count % 3 == 0 { strokes.append((time + gap / 2, 0.4)) }; time += gap; gap *= 1.0004 }
        strokes.sort { $0.time < $1.time }
        let true4 = strokes.filter { $0.weight == 1 }.map(\.time), grid = SoundBeats.follow(strokes, beatsPerMinute: 118, beatsPerBar: 4, downbeat: true4[8], duration: 60)
        XCTAssertTrue(grid.beats.indices.contains { grid.startsBar($0) && abs(grid.beats[$0] - true4[8]) < 1e-9 }, "the bar begins where the singer said")
        for t in true4.dropFirst(4) { XCTAssertLessThan(grid.beats.map { abs($0 - t) }.min()!, 0.05, "at \(t)") }
        XCTAssertGreaterThan(BeatGrid(beatsPerMinute: 118, beatsPerBar: 4, downbeat: true4[8], duration: 60).beats.map { abs($0 - true4[100]) }.min()!, 0.1, "even beats would not")
        // Nothing to hold on to: even beats.
        let even = SoundBeats.follow([], beatsPerMinute: 100, beatsPerBar: 3, downbeat: 1, duration: 10)
        for (a, b) in zip(even.beats, even.beats.dropFirst()) { XCTAssertEqual(b - a, 0.6, accuracy: 1e-9) }
        XCTAssertLessThanOrEqual(even.beats[0], 0); XCTAssertGreaterThanOrEqual(even.beats.last!, 10); XCTAssertTrue(even.startsBar(even.beats.firstIndex { abs($0 - 1) < 1e-9 }!))
    }

    /// Between two beats a chord hardly ever changes, and at the start of a bar easily. A key makes its own chords likelier.
    func testBarsAndKeyDecideWhatTheSoundLeavesOpen() {
        // C and F for a bar each, with a strum of the next chord half a beat too early.
        let beat = 0.5
        var truth: [ChordSpan] = [], early: [ChordSpan] = []
        for k in 0..<8 {
            let start = 2 * Double(k), end = start + 2, chord = Chord(k % 2 == 0 ? 0 : 5)
            truth.append(ChordSpan(start: start, end: end, chord: chord))
            early.append(ChordSpan(start: k == 0 ? 0 : start - 0.25, end: k == 7 ? end : end - 0.25, chord: chord))
        }
        let x = analysisSound(SyntheticBand.guitar(early, beat: beat)), read = SoundChords.read(x, beats: BeatGrid(beatsPerMinute: 120, beatsPerBar: 4, downbeat: 0, duration: 16))
        XCTAssertGreaterThan(right(read, truth), 0.95)
        for span in read.dropFirst() { XCTAssertEqual(span.start.truncatingRemainder(dividingBy: 2), 0, accuracy: 1e-9, "on the bar") }
        XCTAssertEqual(ChordEvidence([]).stretches([0, 1]).count, 0); XCTAssertEqual(SoundChords.read(ChordEvidence([])), [])
        XCTAssertLessThan(SoundChords.read(ChordEvidence([Float](repeating: 0.1, count: 30))).count, 2, "a thousandth of a second")
    }

    func testNotesOfTheModelShowSevenths() {
        // Strengths as the model gives them: G, then G7, then Gsus4, then silence.
        func frames(_ midi: [Int], _ count: Int) -> [Float] {
            var row = [Float](repeating: 0, count: BasicPitch.noteBins)
            for m in midi { row[m - BasicPitch.midiOffset] = 0.8 }
            return (0..<count).flatMap { _ in row }
        }
        let notes = frames([43, 59, 62, 67], 172) + frames([43, 53, 59, 62], 172) + frames([43, 60, 62, 67], 172)
        var x = [Float](repeating: 0, count: 3 * 44_032)
        for (i, midi) in [[43, 59, 62, 67], [43, 53, 59, 62], [43, 60, 62, 67]].enumerated() {
            for m in midi { for (k, v) in sine(440 * pow(2, Double(m - 69) / 12), level: 0.1, count: 44_032, rate: 22_050).enumerated() { x[i * 44_032 + k] += v } }
        }
        let read = SoundChords.read(x, notes: notes, beats: BeatGrid(beats: (0...6).map { Double($0) * 0.997 }, beatsPerBar: 2, firstBar: 0, confidence: 1))
        XCTAssertEqual(read.map(\.chord?.root), read.map { _ in 7 })
        XCTAssertTrue(read.contains { $0.chord == Chord(7, .dominant7) } || read.count == 1, "\(read.map { $0.chord?.name() ?? "–" })")
        let quiet = SoundChords.read(x + [Float](repeating: 0, count: 44_100))
        XCTAssertNil(quiet.last?.chord, "nothing is played at the end")
        XCTAssertEqual(SoundChords.read([]), []); XCTAssertEqual(SoundChords.read([Float](repeating: 0, count: 50_000)), [])
    }

    // MARK: A take in a song

    private func song(_ voice: [Float]?, at offset: Double, seconds: Double) -> [Float] {
        let beat = 60 / Song.mary.beatsPerMinute, chords = (0..<Int(seconds / beat / 4)).map { k -> ChordSpan in
            ChordSpan(start: Double(4 * k) * beat, end: Double(4 * k + 4) * beat, chord: Chord([0, 5, 7, 0][k % 4]))
        }
        var parts = [SyntheticBand.guitar(chords, beat: beat, level: 0.2), SyntheticBand.drum(beat: beat, seconds: seconds)]
        if let voice { parts.append([Float](repeating: 0, count: Int(offset * 44_100)) + voice) }
        return analysisSound(sum(parts))
    }

    /// E04-REQ-08 and 09.
    func testATakeIsFoundInASong() {
        let voice = SyntheticVoice().sing(Array(Song.mary.sung().prefix(13))).audio.channels[0], take = analysisSound(voice), notes = Song.mary.heard()
        for offset in [0, 2.5, 13.37] {
            let place = SongAligner.place(of: take, in: song(voice, at: offset, seconds: 30), notes: notes)
            XCTAssertEqual(place.offset, offset, accuracy: 0.05)
            XCTAssertGreaterThanOrEqual(place.confidence, SongAligner.Place.sure)
        }
        let without = SongAligner.place(of: take, in: song(nil, at: 0, seconds: 30), notes: notes)
        XCTAssertLessThan(without.confidence, SongAligner.Place.sure, "the singer has to move it")
        XCTAssertLessThan(SongAligner.place(of: take, in: [], notes: notes).confidence, 0.5)
        XCTAssertLessThan(SongAligner.place(of: [], in: take, notes: []).confidence, 0.5)
    }

    /// Somebody else sings the same tune, 3 seconds later: the guess is close enough to nudge.
    func testTheSameMelodyGivesAGuess() throws {
        var other = SyntheticVoice()
        other.formantScale = 1.2; other.seed = 9
        let theirs = other.sing(Song.mary.sung()).audio.channels[0]
        let guess = try XCTUnwrap(SongAligner.sameMelody(Song.mary.heard(), analysisSound([Float](repeating: 0, count: 3 * 44_100) + theirs)))
        XCTAssertEqual(guess.offset, 3, accuracy: 0.15)
        XCTAssertLessThan(guess.confidence, SongAligner.Place.sure)
    }

    // MARK: A song for a take

    /// The whole way: a song with the singer in it 2.5 seconds later gives the chords and the beats in the time of the take.
    func testASongGivesItsChordsToTheTake() throws {
        let voice = SyntheticVoice().sing(Array(Song.mary.sung().prefix(13))).audio.channels[0], beat = 60 / Song.mary.beatsPerMinute
        let read = SongReading(name: "Band", song: song(voice, at: 2.5, seconds: 30), strengths: nil, take: analysisSound(voice), notes: Song.mary.heard())
        XCTAssertEqual(read.place.offset, 2.5, accuracy: 0.02)
        let chords = read.chords(duration: 8), truth = (0..<13).map { k in ChordSpan(start: Double(4 * k) * beat - 2.5, end: Double(4 * k + 4) * beat - 2.5, chord: Chord([0, 5, 7, 0][k % 4])) }
        XCTAssertGreaterThanOrEqual(chords[0].start, 0); XCTAssertLessThanOrEqual(chords.last!.end, 8)
        var right = 0
        for t in stride(from: 0.2, to: 7.8, by: 0.1) where chords.chord(from: t, to: t + 0.01) == truth.chord(from: t, to: t + 0.01) { right += 1 }
        XCTAssertGreaterThan(right, 64, "of 76")
        let later = read.chords(nudge: 0.5, duration: 8)
        XCTAssertEqual(try XCTUnwrap(later.first { $0.start > 0 }).start, try XCTUnwrap(chords.first { $0.start > 0.5 }).start - 0.5, accuracy: 1e-9)
        let beats = try XCTUnwrap(read.beats(duration: 8))
        XCTAssertEqual(beats.beatsPerMinute, Song.mary.beatsPerMinute, accuracy: 1.5)
        XCTAssertLessThan(beats.beats[0], beat); XCTAssertGreaterThan(beats.beats.last!, 7)
        XCTAssertEqual(try JSONDecoder().decode(SongReading.self, from: JSONEncoder().encode(read)), read)
    }

    func testBeatsAreFoundInStrums() throws {
        for song in SoundChordTests.songs {
            let beat = 60 / song.beatsPerMinute, guitar = SyntheticBand.guitar(song.chordSpans(), beat: beat)
            let drum = SyntheticBand.drum(beat: beat, seconds: Double(guitar.count) / 44_100).suffix(from: 0)
            let shifted = [Float](repeating: 0, count: Int((0.4 + song.pickup * beat).truncatingRemainder(dividingBy: beat) * 44_100)) + drum
            let grid = try XCTUnwrap(SoundBeats.grid(analysisSound(sum([guitar, shifted]))), song.name)
            let ratio = grid.beatsPerMinute / song.beatsPerMinute
            XCTAssertTrue([0.5, 1, 2].contains { abs(ratio - $0) < 0.03 * $0 }, "\(song.name): \(grid.beatsPerMinute) for \(song.beatsPerMinute)")
        }
        XCTAssertNil(SoundBeats.grid([])); XCTAssertNil(SoundBeats.grid([Float](repeating: 0, count: 100_000)))
    }

    /// E04-REQ-12: a singer with a guitar. The chords are read, and the melody is still found.
    func testATakeWithAGuitarHasItsOwnChords() {
        var noteShares: [Double] = [], chordShares: [Double] = []
        for song in SoundChordTests.songs {
            let truth = song.chordSpans(), beat = 60 / song.beatsPerMinute, sung = SyntheticVoice().sing(song.sung())
            let x = analysisSound(sum([SyntheticBand.guitar(truth, beat: beat, level: 0.05), sung.audio.channels[0]]))
            var heard = Listener.listen(to: x, trace: PitchTracker.trace(x), events: [])
            heard.readChords(in: x, strengths: nil)
            XCTAssertNil(heard.chords, "one voice has none")
            heard.hasSeveralVoices = true
            heard.readChords(in: x, strengths: nil)
            chordShares.append(right(heard.chords ?? [], truth))
            var good = 0.0, all = 0.0
            for t in stride(from: 0.5, to: sung.audio.duration - 0.2, by: 0.05) {
                guard let i = sung.notes.lastIndex(where: { $0.start <= t && t < $0.end }) else { continue }
                all += 1
                if let j = heard.notes.index(at: t), heard.notes[j].midi == Int(sung.notes[i].midi.rounded()) { good += 1 }
            }
            noteShares.append(good / all)
        }
        func text(_ v: [Double]) -> String { v.map { String(format: "%.0f %%", 100 * $0) }.joined(separator: ", ") }
        print("Melody with a guitar behind it: \(text(noteShares)); its chords: \(text(chordShares))")
        XCTAssertGreaterThan(noteShares.reduce(0, +) / Double(noteShares.count), 0.85)
        XCTAssertGreaterThan(chordShares.reduce(0, +) / Double(chordShares.count), 0.8)
    }

    /// E04-REQ-11: the guide is heard in the preview and only there.
    func testTheGuidePlaysOnlyInThePreview() {
        let lead = AudioSamples(sampleRate: 44_100, channels: [sine(220, level: 0.2, count: 44_100)]), mixer = Mixer(lead: lead), controls = MixControls([.init(level: 1)])
        let song = GuideSound.Song(sine(880, level: 0.5, count: 66_150, rate: 22_050)), guide = GuideSound(mixer.copy(), song: song, offset: 1)
        func pull(_ sound: any PlayableSound, from: Int, _ count: Int) -> [Float] {
            var l = [Float](repeating: 0, count: count), r = l
            l.withUnsafeMutableBufferPointer { l in r.withUnsafeMutableBufferPointer { r in sound.render(from: from, count: count, controls: controls, left: l.baseAddress!, right: r.baseAddress!) } }
            return l
        }
        let alone = pull(mixer.copy(), from: 0, 8_820), together = pull(guide, from: 0, 8_820), theirs = sine(880, level: 0.5, count: 60_000)
        let expected = alone.indices.map { 0.55 * alone[$0] + 0.45 * theirs[$0 + 44_100] }
        XCTAssertLessThan(largestGap(together, expected), 0.01, "the song starts a second in")
        var exported: [Float] = []
        mixer.render(controls) { exported += $0.channels[0] }
        XCTAssertEqual([Float](exported[..<8_820]), alone)
        XCTAssertEqual(guide.end(controls), mixer.end(controls)); XCTAssertEqual(guide.frameCount, 44_100)
        let before = GuideSound(mixer.copy(), song: song, offset: -0.5)
        XCTAssertLessThan(largestGap(pull(before, from: 0, 4_410), alone.prefix(4_410).map { 0.55 * $0 }), 1e-6, "the song has not begun")
    }
}
