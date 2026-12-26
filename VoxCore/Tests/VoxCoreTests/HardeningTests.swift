import XCTest
@testable import VoxCore
import VoxDemo

/// Cases that the review of E02, E03 and E07 found.
final class HardeningTests: XCTestCase {
    private let rate = 44_100.0

    private func pull(_ mixer: Mixer, _ controls: MixControls, _ count: Int) -> [[Float]] {
        var l = [Float](repeating: 0, count: count), r = l
        l.withUnsafeMutableBufferPointer { l in r.withUnsafeMutableBufferPointer { r in
            mixer.render(from: 0, count: count, controls: controls, left: l.baseAddress!, right: r.baseAddress!)
        } }
        return [l, r]
    }

    // MARK: Mixer and effects

    func testAStemThatDoesNotExistIsSilent() {
        let mixer = Mixer(lead: AudioSamples(sampleRate: rate, channels: [sine(220, level: 0.3, count: 1_000)]))
        XCTAssertEqual(mixer.channelCount, 1)
        XCTAssertEqual(mixer.stem(2, MixControls([.lead, .lead, .lead])), AudioSamples(sampleRate: rate, channelCount: 2, frames: 1_000))
    }

    func testAStereoLeadKeepsItsSides() {
        let left = sine(220, level: 0.3, count: 5_000), right = sine(330, level: 0.2, count: 5_000)
        let mixer = Mixer(lead: AudioSamples(sampleRate: rate, channels: [left, right])), controls = MixControls([Strip(level: 1)])
        for m in [mixer, mixer.copy()] {
            let out = pull(m, controls, 4_000)
            XCTAssertLessThan(largestGap(out[0], left), 1e-6); XCTAssertLessThan(largestGap(out[1], right), 1e-6)
        }
        XCTAssertLessThan(largestGap(mixer.stem(0, controls).channels[1], right), 1e-6)
    }

    func testTheEffectOfSilentHarmoniesIsSilentToo() {
        let x = sine(220, level: 0.2, count: 20_000), mixer = Mixer(lead: AudioSamples(sampleRate: rate, channels: [x]), voices: [x])
        let muted = [Strip.lead, Strip(level: 0.5, isMuted: true)]
        for id in ["old-radio", "great-hall"] {
            let with = MixControls(muted, effects: [nil, EffectChoice(id: id)]), without = MixControls(muted)
            XCTAssertEqual(with, without, id); XCTAssertEqual(mixer.end(with), 20_000)
            XCTAssertEqual(MixControls([.lead], effects: [nil, EffectChoice(id: id)]), MixControls([.lead]), "Just you")
        }
    }

    func testEveryRoomHasFadedWhenItEnds() {
        let voice = SyntheticVoice().sing([.init(midi: 60, start: 0, duration: 0.8, vowel: .a)]).audio, mixer = Mixer(lead: voice)
        for preset in EffectPreset.all where preset.hasSize && preset.chain.hiss == 0 {
            let controls = MixControls([.init(level: 1)], effects: [EffectChoice(id: preset.id, size: 1)]), end = mixer.end(controls)
            XCTAssertLessThan(pull(mixer, controls, end)[0].suffix(4_410).map(abs).max()!, 0.001, preset.id)
        }
    }

    /// Turning a room off while it rings on after the last note.
    func testARoomThatIsTurnedOffFadesAway() {
        let voice = sine(220, level: 0.4, count: 30_000), mixer = Mixer(lead: AudioSamples(sampleRate: rate, channels: [voice]))
        var wish = PlaybackWish(), head = PlaybackHead(), l = [Float](repeating: 0, count: 500), r = l, heard: [Float] = []
        wish.sound = mixer; wish.isPlaying = true; wish.controls = MixControls([.init(level: 1)], effects: [EffectChoice(id: "great-hall", amount: 1)])
        for block in 0..<100 {
            if block == 64 { wish.controls = MixControls([.init(level: 1)]) }
            l.withUnsafeMutableBufferPointer { l in r.withUnsafeMutableBufferPointer { r in head.render(wish, count: 500, left: l.baseAddress!, right: r.baseAddress!) } }
            heard += l
        }
        XCTAssertGreaterThan(heard[31_000..<32_000].map(abs).max()!, 0.02, "it still rang")
        XCTAssertLessThan(largestStep([Float](heard[31_900..<33_000])), 2 * largestStep([Float](heard[31_000..<31_900])))
        XCTAssertTrue(head.reachedEnd); XCTAssertEqual(heard.last, 0)
    }

    func testAPausedPlayerLetsGoOfOldSounds() {
        var wish = PlaybackWish(), head = PlaybackHead()
        weak var old: Mixer?
        do {
            let first = Mixer(lead: AudioSamples(sampleRate: rate, channels: [sine(220, level: 0.3, count: 5_000)]))
            old = first; wish.sound = first; wish.jump = 1; wish.jumpFrame = 2_000
            head.settle(wish)
        }
        XCTAssertNotNil(old); XCTAssertEqual(head.frame, 2_000)
        wish.sound = Mixer(lead: AudioSamples(sampleRate: rate, channels: [sine(330, level: 0.3, count: 5_000)]))
        head.settle(wish)
        XCTAssertNil(old); XCTAssertEqual(head.frame, 2_000); XCTAssertTrue(head.soundInUse === wish.sound)
    }

    func testFiltersDoWhatTheirNamesSay() {
        func gain(_ filter: Biquad, _ hz: Double) -> Double {
            var f = filter, top: Float = 0
            for (i, v) in sine(hz, level: 0.5, count: 20_000).enumerated() { var l = v, r = v; f.run(&l, &r); if i > 10_000 { top = max(top, abs(l)) } }
            return 20 * log10(Double(top) / 0.5)
        }
        XCTAssertEqual(gain(.highPass(420, rate), 420), -3, accuracy: 0.2); XCTAssertLessThan(gain(.highPass(420, rate), 100), -20); XCTAssertEqual(gain(.highPass(420, rate), 4_000), 0, accuracy: 0.2)
        XCTAssertEqual(gain(.lowPass(3_000, rate), 3_000), -3, accuracy: 0.2); XCTAssertEqual(gain(.lowPass(3_000, rate), 200), 0, accuracy: 0.2)
        XCTAssertEqual(gain(.bell(1_500, 5, rate), 1_500), 5, accuracy: 0.2); XCTAssertEqual(gain(.bell(1_500, 5, rate), 60), 0, accuracy: 0.2)
        XCTAssertEqual(gain(.shelf(6_000, 2.5, rate), 200), 0, accuracy: 0.2); XCTAssertEqual(gain(.shelf(6_000, 2.5, rate), 14_000), 2.5, accuracy: 0.4)
    }

    func testEvenLevelBringsQuietAndLoudCloser() {
        let loud = sine(330, level: 0.4, count: 60_000), quiet = sine(330, level: 0.1, count: 60_000)
        let out = pull(Mixer(lead: AudioSamples(sampleRate: rate, channels: [loud + quiet])), MixControls([.init(level: 1)], effects: [EffectChoice(id: "even-level", amount: 1)]), 120_000)[0]
        let gap = 20 * log10(Double(out[40_000..<55_000].map(abs).max()! / out[100_000..<115_000].map(abs).max()!))
        XCTAssertLessThan(gap, 8.5, "12 dB before"); XCTAssertGreaterThan(gap, 2)
    }

    func testPausesDoNotCountForTheLoudness() {
        var random = SeededRandom(seed: 9)
        let voice = SyntheticVoice().sing([.init(midi: 60, start: 0, duration: 2, vowel: .a)]).audio.channels[0]
        let breath = (0..<441_000).map { _ in Float.random(in: -0.004...0.004, using: &random) }
        XCTAssertEqual(20 * log10(Loudness.of(voice + breath, sampleRate: rate) / Loudness.of(voice, sampleRate: rate)), 0, accuracy: 0.3)
    }

    // MARK: Voices

    /// E03-REQ-08 on a stem as the app makes it.
    func testAnSIsHalfAsLoudInTheFinishedStem() throws {
        let x = SyntheticVoice().sing([.init(midi: 55, start: 0.1, duration: 0.5), .init(midi: 55, start: 0.8, duration: 0.5, consonant: .s)]).audio
        let shifter = VoiceShifter(x.channels[0], sampleRate: rate, trace: PitchTracker.trace(Listener.analysisSound(x)))
        let hiss = Int(0.72 * rate)..<Int(0.78 * rate)
        func rms(_ x: [Float]) -> Float { AudioSamples(sampleRate: rate, channels: [Array(x[hiss])]).rms }
        for interval in [-12, -5, 4, 7, 12] {
            let y = VoiceRenderer.stem([PlannedNote(start: 0, end: 2, lead: 55, target: 55 + interval)], with: shifter, human: Humanizer(seed: 1, voice: 0, looseness: 0), restLevel: 0.45)
            XCTAssertLessThanOrEqual(rms(y) / rms(x.channels[0]), 0.5, "\(interval)")
            XCTAssertGreaterThan(rms(y) / rms(x.channels[0]), 0.3, "\(interval)")
        }
    }

    /// The app works at 44.1 and 48 kHz. Files of other rates are converted to 48 kHz first.
    func testOtherSampleRatesKeepThePitch() {
        let sung = SyntheticVoice().sing(Array(Song.mary.sung().prefix(4))).audio
        for source in [8_000.0, 16_000, 48_000, 96_000] {
            let low = DSP.resample(sung.channels[0], from: rate, to: source)
            let x = AudioSamples(sampleRate: 48_000, channels: [DSP.resample(low, from: source, to: 48_000)]), heard = Listener.listen(to: x)
            XCTAssertEqual(heard.notes.map(\.midi), Song.mary.notes.prefix(4).map(\.midi), "\(source)")
            let notes = heard.notes.map { PlannedNote(start: $0.start, end: $0.end, lead: $0.midi, target: $0.midi + 4) }
            let y = VoiceRenderer.stem(notes, with: VoiceShifter(x.channels[0], sampleRate: 48_000, trace: heard.trace), human: Humanizer(seed: 1, voice: 0, looseness: 0), restLevel: 0.45)
            let again = Listener.listen(to: AudioSamples(sampleRate: 48_000, channels: [y]))
            XCTAssertEqual(again.notes.map(\.midi), notes.map(\.target), "\(source)")
        }
    }

    func testALooseVoiceIsLateAndNeverEarly() {
        let sung = SyntheticVoice().sing([.init(midi: 55, start: 0.1, duration: 0.5), .init(midi: 57, start: 0.8, duration: 0.5)]).audio, x = sung.channels[0]
        let shifter = VoiceShifter(x, sampleRate: rate, trace: PitchTracker.trace(Listener.analysisSound(sung)))
        let y = shifter.sing(restLevel: 0.45) { _ in .init(interval: 0, delay: 0.01) }
        var best = (lag: 0, dot: -Double.infinity)
        for lag in stride(from: -900, through: 900, by: 3) {
            var dot = 0.0
            for i in stride(from: 5_000, to: x.count - 5_000, by: 2) { dot += Double(x[i]) * Double(y[i + lag]) }
            if dot > best.dot { best = (lag, dot) }
        }
        XCTAssertEqual(Double(best.lag) / rate, 0.01, accuracy: 0.001)
    }

    func testMarksAlwaysRise() {
        // Two voices at once confuse the search for periods.
        let a = SyntheticVoice().sing(Song.mary.sung()).audio.channels[0], b = SyntheticVoice().sing(Song.mary.sung().map { var n = $0; n.midi -= 5; return n }).audio.channels[0]
        let x = zip(a, b).map { $0 + 0.8 * $1 }, sound = AudioSamples(sampleRate: rate, channels: [x])
        let places = PeriodMarks.find(x, sampleRate: rate, trace: PitchTracker.trace(Listener.analysisSound(sound))).places
        XCTAssertTrue(zip(places, places.dropFirst()).allSatisfy { $0 < $1 })
    }

    // MARK: Listening

    func testAShortHighNoteIsHeardInItsOctave() {
        var notes: [SyntheticVoice.Note] = (0..<24).map { .init(midi: [45, 47, 48][$0 % 3], start: Double($0) * 0.6, duration: 0.55) }
        notes.append(.init(midi: 69, start: 14.5, duration: 0.3))
        let heard = Listener.listen(to: SyntheticVoice().sing(notes).audio)
        XCTAssertEqual(heard.notes.last?.midi, 69)
    }

    func testABrokenSampleDoesNoHarm() {
        var audio = SyntheticVoice().sing(Array(Song.mary.sung().prefix(5))).audio
        let count = Listener.listen(to: audio).notes.count
        audio.channels[0][100] = .nan; audio.channels[0][30_000] = .infinity
        audio.removeBrokenSamples()
        XCTAssertTrue(audio.channels[0].allSatisfy(\.isFinite)); XCTAssertEqual(Listener.listen(to: audio).notes.count, count)
        XCTAssertTrue(PitchTracker.removeRumble([0.1, .nan, 0.1, .infinity, 0.2]).allSatisfy(\.isFinite))
    }

    func testTheSingerIsFoundInOneChannel() {
        let x = sine(220, level: 0.4, count: 2_000), silence = [Float](repeating: 0, count: 2_000), minus = x.map { -$0 }
        func voice(_ a: [Float], _ b: [Float]) -> [Float] { AudioSamples(sampleRate: rate, channels: [a, b]).voice() }
        XCTAssertEqual(voice(x, silence), x); XCTAssertEqual(voice(silence, x), x); XCTAssertEqual(voice(x, x), x)
        XCTAssertGreaterThan(voice(x, minus).map(abs).max()!, 0.3, "turned round, they would cancel")
    }

    func testAFewWindowsAreTheSameAsFromAll() {
        let x = (0..<400_000).map { Float($0 % 1_000) }, all = BasicPitch.windows(x)
        XCTAssertEqual(all.count, BasicPitch.windowCount(x.count))
        XCTAssertEqual(BasicPitch.windows(x, most: 4), (0..<4).map { all[$0 * all.count / 4] })
        XCTAssertEqual(BasicPitch.windows(x, most: 99), all)
    }

    // MARK: Choices

    func testAChosenTempoSurvivesANewListening() throws {
        func heard(_ bpm: Double) -> BeatGrid { BeatGrid(beatsPerMinute: bpm, beatsPerBar: 4, downbeat: 0, duration: 30) }
        var half = BeatChoice(from: heard(140))
        half.change(.half)
        for bpm in [140.0, 70, 71, 35.5] { XCTAssertEqual(try XCTUnwrap(half.grid(heard: heard(bpm), duration: 30)).beatsPerMinute, 70, accuracy: 1.5, "\(bpm)") }
        let bars = BeatChoice(from: heard(100))
        XCTAssertEqual(try XCTUnwrap(bars.grid(heard: heard(200), duration: 30)).beatsPerMinute, 100, accuracy: 1)
        let back = try JSONDecoder().decode(BeatChoice.self, from: JSONEncoder().encode(half))
        XCTAssertEqual(back, half)
        var unsure = heard(87)
        unsure.confidence = 0.2
        XCTAssertEqual(try XCTUnwrap(BeatChoice(from: unsure).beatsPerMinute), 87, accuracy: 1e-9)
    }

    func testABarStartsWhereTheSingerSaysAtHalfThePace() throws {
        let heard = BeatGrid(beatsPerMinute: 120, beatsPerBar: 4, downbeat: 0, duration: 20)
        for time in [2.0, 2.5, 3, 3.5] {
            var choice = BeatChoice(from: heard)
            choice.change(.half)
            choice.downbeat = time
            let grid = try XCTUnwrap(choice.grid(heard: heard, duration: 20)), beat = grid.beat(at: time)
            XCTAssertEqual(beat, beat.rounded(), accuracy: 1e-6); XCTAssertTrue(grid.startsBar(Int(beat.rounded())))
        }
    }

    func testMyTuneComesBackAfterAnEffect() {
        var take = Take(name: "a", createdAt: Date(timeIntervalSince1970: 0), origin: .recorded, audioPath: "a.wav")
        let mine = Tune(strength: 0.33, speed: 0.1)
        take.tune = mine
        take.setLeadEffect(EffectChoice(id: "robot")); XCTAssertEqual(take.tuneInUse, .hard)
        take.setLeadEffect(EffectChoice(id: "tuned-pop")); XCTAssertEqual(take.tuneInUse, .pop)
        take.setLeadEffect(EffectChoice(id: "great-hall")); XCTAssertEqual(take.tuneInUse, mine)
        take.setLeadEffect(EffectChoice(id: "robot")); take.tune = .gentle
        take.setLeadEffect(nil); XCTAssertEqual(take.tuneInUse, .gentle, "a change made meanwhile stays")
        take.tune = nil
        take.setLeadEffect(EffectChoice(id: "robot", amount: 0)); XCTAssertTrue(take.tuneInUse.isOff, "nothing of it is left")
    }

    func testHarmoniesTakeTheStrongerTune() throws {
        let heard = Listener.listen(to: SyntheticVoice().sing(Array(Song.mary.sung().prefix(5))).audio)
        var take = Take(name: "a", createdAt: Date(timeIntervalSince1970: 0), origin: .recorded, audioPath: "a.wav")
        take.tune = .gentle; take.harmonyEffect = EffectChoice(id: "robot")
        let both = try XCTUnwrap(Arrangement(take, heard))
        XCTAssertEqual(both.harmonyTune, .hard); XCTAssertEqual(both.tune, .gentle)
        take.harmonyEffect = nil
        XCTAssertEqual(Arrangement(take, heard)?.harmonyTune, .gentle)
        XCTAssertEqual(EffectChoice(id: "deep-voice", amount: 0.51).formant, EffectChoice(id: "deep-voice", amount: 0.49).formant, "steps of 5 %")
    }

    /// E10-REQ-10 across builds: 0.12.0 wrote moved notes without the lead that they belong to.
    func testMovedNotesOfAnOlderBuildStayWithTheirLead() throws {
        var take = Take(name: "a", createdAt: Date(timeIntervalSince1970: 0), origin: .recorded, audioPath: "a.wav")
        take.moveHarmony("Low", noteAt: 1, to: 50)
        take.tracks = [Track(name: "x")]; take.leadTrack = take.tracks![0].id
        var fields = try XCTUnwrap(JSONSerialization.jsonObject(with: TakeStore.encoder.encode(take)) as? [String: Any])
        fields["version"] = 4
        var read = try TakeStore.decoder.decode(Take.self, from: JSONSerialization.data(withJSONObject: fields))
        XCTAssertEqual(read.harmonyEdits("Low").map(\.target), [50])
        // The same voice under the old and the new name must not stop the app.
        if var edits = fields["harmonyEdits"] as? [String: Any], let one = edits.first, let lead = fields["leadTrack"] as? String {
            edits[lead + "/" + one.key] = one.value; fields["harmonyEdits"] = edits
            XCTAssertNotNil(try TakeStore.decoder.decode(Take.self, from: JSONSerialization.data(withJSONObject: fields)))
        } else { XCTFail("no changes in the old take") }
        read.leadTrack = nil
        XCTAssertTrue(read.harmonyEdits("Low").isEmpty)
    }

    /// A new field needs a new version, or an older build drops it without keeping a copy.
    func testEveryFieldOfATakeBelongsToAVersion() throws {
        var take = Take(name: "a", createdAt: Date(timeIntervalSince1970: 0), origin: .recorded, duration: 3, audioPath: "a.wav")
        take.chosenKey = Key(tonic: 0, mode: .major); take.chosenBeat = BeatChoice(beatsPerMinute: 90); take.styleID = "x"
        take.leadStrip = .lead; take.voiceStrips = ["x": [.lead]]; take.looseness = 1; take.seed = 4; take.tune = .pop; take.ownTune = .hard
        take.leadEffect = EffectChoice(id: "robot"); take.harmonyEffect = EffectChoice(id: "dream"); take.chordChoice = ChordChoice(); take.adLibSeed = 4; take.beatbox = "easy-pop"; take.tracks = [Track(name: "x", clips: [Clip(file: "a", start: 1, length: 2, footage: Footage(file: "b", offset: 1))], effect: EffectChoice(id: "dream"), part: InstrumentPart(program: 1), drums: DrumPart(), backing: Backing(id: "oohs"))]; take.leadTrack = take.id; take.loop = LoopRange(start: 0, end: 1); take.moveHarmony("Low", noteAt: 1, to: 50); take.footage = Footage(file: "c", offset: 0); take.lyrics = Lyrics("la")
        take.lyricsSong = .init(take.tracks![0].clips[0]); take.points = 50
        take.tracks![0].clips[0].whole = .init(from: 0, length: 3, fadeIn: 1, fadeOut: 1)
        let data = try TakeStore.encoder.encode(take), fields = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        // A row stays as it is once a build with it has left the house. New fields get a new row.
        let four: Set<String> = ["tracks", "leadTrack", "loop", "adLibSeed", "beatbox", "version", "id", "name", "createdAt", "origin", "duration", "audioPath", "chosenKey", "chosenBeat", "chordChoice", "styleID", "leadStrip",
                                 "voiceStrips", "looseness", "seed", "tune", "ownTune", "leadEffect", "harmonyEffect"]
        let known: [Int: Set<String>] = [4: four, 5: four.union(["harmonyEdits"]), 6: four.union(["harmonyEdits", "footage", "lyrics"]), 7: four.union(["harmonyEdits", "footage", "lyrics", "lyricsSong", "points"])]
        XCTAssertEqual(Set(fields.keys), known[Take.currentVersion])
        let track = try XCTUnwrap((fields["tracks"] as? [[String: Any]])?.first), clip = try XCTUnwrap((track["clips"] as? [[String: Any]])?.first)
        let inTracks: [Int: Set<String>] = [4: ["id", "name", "clips", "strip", "effect"], 5: ["id", "name", "clips", "strip", "effect", "part", "drums", "backing"], 6: ["id", "name", "clips", "strip", "effect", "part", "drums", "backing"], 7: ["id", "name", "clips", "strip", "effect", "part", "drums", "backing"]]
        XCTAssertEqual(Set(track.keys), inTracks[Take.currentVersion]); XCTAssertEqual(Set(clip.keys), ["id", "file", "start", "from", "length", "fadeIn", "fadeOut", "footage", "whole"])
        XCTAssertEqual(try TakeStore.decoder.decode(Take.self, from: data), take)
        // What a later build may write.
        var strange = fields
        strange["chosenKey"] = ["tonic": 0, "mode": "dorian"]; strange["tune"] = "very"
        let opened = try TakeStore.decoder.decode(Take.self, from: JSONSerialization.data(withJSONObject: strange))
        XCTAssertNil(opened.chosenKey); XCTAssertNil(opened.tune); XCTAssertEqual(opened.name, "a"); XCTAssertEqual(opened.seed, 4)
    }

    func testAnOldAnalysisIsNotUsed() throws {
        let store = try TakeStore(root: FileManager.default.temporaryDirectory.appendingPathComponent("old-\(UUID().uuidString)"))
        defer { try? FileManager.default.removeItem(at: store.root) }
        let new = try store.prepare(name: "a", origin: .recorded, fileExtension: "wav")
        var heard = Listener.listen(to: SyntheticVoice().sing(Array(Song.mary.sung().prefix(2))).audio)
        try store.save(heard, of: new.take); XCTAssertEqual(store.analysis(of: new.take), heard)
        heard.version -= 1
        try store.save(heard, of: new.take); XCTAssertNil(store.analysis(of: new.take))
    }

    func testBeatsAndBarsOfTheDemoSongs() {
        var bars = 0
        for song in Song.all {
            let heard = Listener.listen(to: SyntheticVoice().sing(song.sung()).audio)
            if heard.beats?.beatsPerBar == song.beatsPerBar { bars += 1 }
        }
        print("bars right: \(bars) of \(Song.all.count)")
        XCTAssertGreaterThanOrEqual(bars, Song.all.count * 4 / 5)
    }
}
