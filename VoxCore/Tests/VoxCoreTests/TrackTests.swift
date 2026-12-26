import XCTest
@testable import VoxCore
import VoxDemo

/// Tracks, clips, loop, metronome and recording over the music (E09).
final class TrackTests: XCTestCase {
    private let rate = 44_100.0
    private func empty() -> Take { Take(name: "song", createdAt: Date(timeIntervalSince1970: 0), origin: .recorded, audioPath: "a.wav") }
    private func sound(_ x: [Float]) -> AudioSamples { AudioSamples(sampleRate: rate, channels: [x]) }

    private func song(_ clip: Clip) -> Take { var t = empty(); t.addTrack(Track(name: "One", clips: [clip])); return t }

    private func play(_ track: Track, _ files: [String: AudioSamples], frames: Int) -> [Float] {
        let s = TrackSound.make(track, recordings: files, sampleRate: rate)
        return s.floats(s.left, frames: frames)
    }

    func testAClipSoundsWhereItLies() {
        let x = sine(220, level: 0.5, count: 44_100), clip = Clip(file: "a", start: 0.5, from: 0.25, length: 0.5)
        let out = play(Track(name: "t", clips: [clip]), ["a": sound(x)], frames: 60_000)
        XCTAssertTrue(out[..<22_050].allSatisfy { $0 == 0 }); XCTAssertTrue(out[44_101...].allSatisfy { $0 == 0 })
        for i in [23_000, 30_000, 43_000] { XCTAssertEqual(out[i], x[i - 22_050 + 11_025], accuracy: 1e-4) }
        XCTAssertLessThan(abs(out[22_055]), 0.05, "it fades in")
    }

    func testEditsKeepTheRestInPlace() throws {
        let clip = Clip(file: "a", start: 1, from: 0.5, length: 2), grid = BeatGrid(beatsPerMinute: 120, beatsPerBar: 4, downbeat: 0, duration: 20)
        var t = song(clip)
        t.moveClip(clip.id, to: 1.7, beats: grid); XCTAssertEqual(t.clip(clip.id)!.start, 1.5, accuracy: 1e-9)
        t.moveClip(clip.id, to: 1.7); XCTAssertEqual(t.clip(clip.id)!.start, 1.7)
        t.moveClip(clip.id, to: -3); XCTAssertEqual(t.clip(clip.id)!.start, 0)
        t = song(clip)
        t.trimStart(clip.id, to: 1.4)
        var c = try XCTUnwrap(t.clip(clip.id))
        XCTAssertEqual(c.start - c.from, 0.5, accuracy: 1e-9, "the sound stays where it was"); XCTAssertEqual(c.end, 3, accuracy: 1e-9)
        t.trimStart(clip.id, to: 0); XCTAssertEqual(t.clip(clip.id)!.from, 0, accuracy: 1e-9, "not before the recording")
        t.trimStart(clip.id, to: 9); XCTAssertEqual(t.clip(clip.id)!.length, Clip.shortest, accuracy: 1e-9)
        t = song(clip)
        t.trimEnd(clip.id, to: 99, recording: 4); XCTAssertEqual(t.clip(clip.id)!.length, 3.5)
        t.trimEnd(clip.id, to: 0, recording: 4); XCTAssertEqual(t.clip(clip.id)!.length, Clip.shortest)
        t = song(clip)
        let copy = try XCTUnwrap(t.duplicateClip(clip.id, beats: grid)); c = try XCTUnwrap(t.clip(copy))
        XCTAssertEqual(c.start, 3, accuracy: 1e-6); XCTAssertEqual(c.from, 0.5)
        t.removeClip(clip.id); XCTAssertNil(t.clip(clip.id)); XCTAssertNotNil(t.clip(copy))
        t.fadeClip(copy, in: 0, out: 99); XCTAssertEqual(t.clip(copy)!.fadeIn, Clip.shortestFade); XCTAssertEqual(t.clip(copy)!.fadeOut, 2)
    }

    /// E09-REQ-06: also a cut through a long fade cannot be heard, wherever it is, and also a second one.
    func testASplitInsideAFadeCannotBeHeard() throws {
        let clip = Clip(file: "a", start: 0.2, length: 1.6, fadeIn: 0.8, fadeOut: 0.6)
        for cuts in [[0.5], [1.5], [0.9], [0.4, 0.7], [0.5, 1.6], [1.1, 1.4, 0.35]] {
            var t = song(clip)
            for cut in cuts { XCTAssertNotNil(t.splitClip(try XCTUnwrap(t.trackList[0].clips.first { $0.start < cut && cut < $0.end }).id, at: cut)) }
            XCTAssertEqual(t.trackList[0].clips.count, cuts.count + 1)
            for time in stride(from: 0.0, to: 2, by: 0.0007) {
                let sum = t.trackList[0].clips.reduce(0) { $0 + $1.gain(at: time) }
                // The first five milliseconds of a fade are too quiet to matter.
                XCTAssertEqual(sum, clip.gain(at: time), accuracy: 0.01, "\(cuts) at \(time)")
            }
            // Who then moves a fade by hand sets a new one.
            let id = t.trackList[0].clips[0].id
            t.fadeClip(id, in: 0.1); XCTAssertNil(t.clip(id)?.whole); XCTAssertEqual(t.clip(id)?.fadeIn, 0.1)
        }
        var t = song(clip)
        let second = try XCTUnwrap(t.splitClip(clip.id, at: 0.5)), before = try XCTUnwrap(t.clip(second)).gain(at: 0.8)
        t.trimStart(second, to: 0.7); XCTAssertEqual(try XCTUnwrap(t.clip(second)).gain(at: 0.8), before, accuracy: 1e-9, "a trim leaves the fade where it was")
        // What is pulled out beyond the old end is heard.
        let last = try XCTUnwrap(t.splitClip(second, at: 1.5))
        t.trimEnd(last, to: 3, recording: 9)
        XCTAssertEqual(try XCTUnwrap(t.clip(last)).gain(at: 2.5), 1); XCTAssertNil(t.clip(last)?.whole)
        t = song(Clip(file: "a", start: 1, from: 1, length: 2, fadeIn: 1))
        let first = t.trackList[0].clips[0].id
        t.splitClip(first, at: 1.5); t.trimStart(first, to: 0.2)
        XCTAssertGreaterThan(try XCTUnwrap(t.clip(first)).gain(at: 0.6), 0)
    }

    /// A file that is missing or not read yet has no length, and a clip must not become empty for that.
    func testATrimWithoutARecordingChangesNothing() {
        let clip = Clip(file: "a", start: 1, from: 0.5, length: 2)
        var t = song(clip)
        t.trimEnd(clip.id, to: 2, recording: 0); XCTAssertEqual(t.clip(clip.id), clip)
    }

    /// E09-REQ-12: the first recording is in the song exactly once, whoever leads and however it ends.
    func testTheFirstRecordingSoundsOnce() throws {
        let verse = Track(name: "Verse", clips: [Clip(file: "v", start: 0, length: 4)]), copy = Clip(file: "first.wav", start: 0, length: 8)
        func led() -> Take { var t = empty(); t.duration = 8; t.addTrack(verse); t.addTrack(Track(name: "First take", clips: [copy])); t.lead(with: verse.id); return t }
        var t = led()
        t.leadWithFirst(); XCTAssertNil(t.leadTrack); XCTAssertEqual(t.trackList.map(\.name), ["Verse"])
        t = led()
        t.removeTrack(verse.id); XCTAssertNil(t.leadTrack); XCTAssertNil(t.tracks, "the track that led is gone, and so is the copy")
        // Work on the copy is kept, but it does not sound beside the recording itself.
        t = led()
        XCTAssertNotNil(t.splitClip(copy.id, at: 3))
        t.leadWithFirst(); XCTAssertEqual(t.trackList.map(\.name), ["Verse", "First take"]); XCTAssertEqual(t.trackList.map(\.strip.isMuted), [false, true])
        t.lead(with: verse.id); XCTAssertFalse(t.trackList[1].strip.isMuted, "it is heard again when it is needed")
    }

    /// The beats of a song have the length of what leads, which is not always the first recording.
    func testBeatsHaveTheLengthOfTheLead() throws {
        let heard = Listener.listen(to: SyntheticVoice().sing(Array(Song.mary.sung().prefix(7))).audio)
        var t = empty()
        t.duration = 0.5; t.chosenBeat = BeatChoice(beatsPerMinute: 120)
        XCTAssertGreaterThan(heard.duration, 3); XCTAssertLessThan(try XCTUnwrap(t.beats(heard)?.beats.last), 2)
        t.leadTrack = UUID()
        XCTAssertGreaterThanOrEqual(try XCTUnwrap(t.beats(heard)?.beats.last), heard.duration)
        // A short lead does not end the song before the first recording does.
        t.duration = heard.duration + 6
        XCTAssertGreaterThanOrEqual(try XCTUnwrap(t.beats(heard)?.beats.last), heard.duration + 5)
    }

    /// E09-REQ-06.
    func testASplitCannotBeHeard() throws {
        let files = ["a": sound(sine(220, level: 0.5, count: 100_000))], clip = Clip(file: "a", start: 0.2, from: 0.1, length: 1.5, fadeIn: 0.3, fadeOut: 0.4)
        var t = song(clip)
        let before = play(t.trackList[0], files, frames: 80_000)
        for time in [0.9, 0.35, 1.6] { XCTAssertNotNil(t.splitClip(t.trackList[0].clips.first { $0.start < time && $0.end > time }!.id, at: time)) }
        XCTAssertEqual(t.trackList[0].clips.count, 4)
        let after = play(t.trackList[0], files, frames: 80_000)
        // A cut inside a long fade changes that fade. Here only the one in the middle is exact.
        XCTAssertLessThan(largestGap([Float](before[25_000..<55_000]), [Float](after[25_000..<55_000])), 2e-3)
        XCTAssertNil(t.splitClip(clip.id, at: 99)); XCTAssertNil(t.splitClip(clip.id, at: 0.21))
    }

    /// E09-REQ-09.
    func testTwentyEditsAndTwentyUndos() throws {
        var random = SeededRandom(seed: 11), history = History(), take = song(Clip(file: "a", start: 1, length: 3)), states = [take]
        while states.count < 21 {
            let before = take, clips = take.trackList.flatMap(\.clips)
            history.willChange(take, isDone: true)
            guard let id = clips.isEmpty ? nil : clips[random.int(0...(clips.count - 1))].id else { take.addTrack(Track(name: "new", clips: [Clip(file: "a", start: 0, length: 2)])); states.append(take); continue }
            switch random.int(0...6) {
            case 0: take.moveClip(id, to: random.double(0...20))
            case 1: take.splitClip(id, at: random.double(0...20))
            case 2: take.duplicateClip(id)
            case 3: take.removeClip(id)
            case 4: take.fadeClip(id, in: random.double(0...1))
            case 5: take.addTrack(Track(name: "\(states.count)"))
            default: take.edit(take.trackList[0].id) { $0.strip.level = random.unit() }
            }
            if take == before { history.didNothing(before) } else { states.append(take) }
        }
        let last = take
        for k in stride(from: 19, through: 0, by: -1) { take = try XCTUnwrap(history.undo(take)); XCTAssertEqual(take, states[k]) }
        XCTAssertNil(history.undo(take))
        while let next = history.redo(take) { take = next }
        XCTAssertEqual(take, last)
        // A moving slider is one change.
        history.willChange(take, isDone: false); history.willChange(empty(), isDone: false); history.willChange(empty(), isDone: true)
        XCTAssertEqual(history.undo(empty()), last)
        // One that was never let go ends when it rests, and what comes next has an undo of its own.
        var other = last; other.name = "after the slider"
        history = History()
        history.willChange(last, isDone: false); history.rest(); history.willChange(other, isDone: true)
        XCTAssertEqual(history.past, [last, other])
    }

    /// The song for the chords is a file. Undo must not bring back what belonged to one that is gone.
    func testUndoForgetsARemovedSong() throws {
        var a = empty(), choice = ChordChoice()
        choice.source = .song; choice.nudge = 0.4; choice.put(Chord(5), from: 0, to: 1, in: .song); choice.put(Chord(7), from: 0, to: 1, in: .melody)
        a.chordChoice = choice
        var b = a; b.chordChoice?.nudge = 0.5
        var c = b; c.name = "renamed"
        var history = History()
        for take in [a, b, c] { history.willChange(take, isDone: true) }
        var now = c; now.chordChoice?.nudge = 0.9; now.chordChoice?.forgetSong(isRemoved: true)
        history.rewrite(now) { $0.chordChoice?.forgetSong(isRemoved: true) }
        XCTAssertEqual(history.past.map(\.name), ["song"], "a step to a state that is the same now would seem to do nothing")
        let left = try XCTUnwrap(history.past[0].chordChoice)
        XCTAssertNil(left.source); XCTAssertEqual(left.nudge, 0); XCTAssertTrue(left.edits(.song).isEmpty); XCTAssertEqual(left.edits(.melody).count, 1)
    }

    func testTracksJoinTheMix() {
        let lead = sine(220, level: 0.1, count: 40_000), other = sine(330, level: 0.1, count: 50_000)
        let track = TrackSound(first: 10_000, left: other), mixer = Mixer(lead: sound(lead), voices: [lead], tracks: [track, TrackSound(first: 0, left: lead, right: other)])
        XCTAssertEqual(mixer.frameCount, 60_000)
        func strips(_ solo: Bool = false) -> MixControls {
            MixControls([Strip(level: 1), Strip(level: 0.5)], tracks: [Track(name: "a", strip: Strip(level: 0.8, isSoloed: solo)), Track(name: "b", strip: Strip(level: 0.6, isMuted: !solo))])
        }
        var out: [Float] = []
        mixer.render(strips()) { out += $0.channels[0] }
        XCTAssertEqual(out.count, 60_000)
        for i in [5_000, 20_000, 39_000] { XCTAssertEqual(out[i], 1.5 * lead[i] + (i >= 10_000 ? 0.8 * other[i - 10_000] : 0), accuracy: 1e-4) }
        XCTAssertEqual(out[55_000], 0.8 * other[45_000], accuracy: 1e-4)
        let stems = [mixer.stem(0, strips()), mixer.stem(1, strips()), mixer.trackStem(0, strips())]
        XCTAssertTrue(stems.allSatisfy { $0.frameCount == 60_000 })
        for i in [5_000, 20_000, 55_000] { XCTAssertEqual(stems.reduce(0) { $0 + $1.channels[0][i] }, out[i], accuracy: 1e-4) }
        XCTAssertFalse(strips(true).isAudible(0), "a solo counts for the whole song"); XCTAssertTrue(strips(true).isTrackAudible(0)); XCTAssertFalse(strips(true).isTrackAudible(1))
        XCTAssertEqual(mixer.with([]).frameCount, 40_000)
        // An effect on one track leaves the others alone.
        var hall = Track(name: "a", strip: Strip(level: 0.8)); hall.effect = EffectChoice(id: "great-hall")
        XCTAssertGreaterThan(mixer.end(MixControls([.lead], tracks: [hall])), 60_000)
    }

    /// E09-REQ-11.
    func testALoopHasNoGap() {
        // 100 whole turns of a tone fit in the loop, so that a perfect seam is no seam at all.
        let x = sine(441, level: 0.3, count: 60_000), mixer = Mixer(lead: sound(x)), controls = MixControls([Strip(level: 1)]).looping(LoopRange(start: 0.5, end: 0.7), sampleRate: rate)
        XCTAssertEqual(controls.loop, 22_050..<30_870)
        var wish = PlaybackWish(), head = PlaybackHead(), heard: [Float] = []
        wish.sound = mixer; wish.controls = controls; wish.isPlaying = true; wish.jump = 1; wish.jumpFrame = 22_050
        var l = [Float](repeating: 0, count: 470), r = l
        for _ in 0..<100 {
            l.withUnsafeMutableBufferPointer { l in r.withUnsafeMutableBufferPointer { r in head.render(wish, count: 470, left: l.baseAddress!, right: r.baseAddress!) } }
            heard += l
        }
        XCTAssertFalse(head.reachedEnd); XCTAssertTrue(controls.loop.contains(head.frame))
        for i in stride(from: 1_000, to: heard.count, by: 37) { XCTAssertEqual(heard[i], x[22_050 + i % 8_820], accuracy: 1e-5, "\(i)") }
        // Behind the loop the song goes on to its end, and an export knows no loop.
        wish.jump = 2; wish.jumpFrame = 40_000
        for _ in 0..<60 { l.withUnsafeMutableBufferPointer { l in r.withUnsafeMutableBufferPointer { r in head.render(wish, count: 470, left: l.baseAddress!, right: r.baseAddress!) } } }
        XCTAssertTrue(head.reachedEnd)
        var count = 0; mixer.render(controls) { count += $0.frameCount }; XCTAssertEqual(count, 60_000)
        let bars = LoopRange(bars: 2, at: 5.1, beats: BeatGrid(beatsPerMinute: 120, beatsPerBar: 4, downbeat: 0, duration: 30))
        XCTAssertEqual(bars.start, 4, accuracy: 1e-9); XCTAssertEqual(bars.end, 8, accuracy: 1e-9)
        let late = BeatGrid(beatsPerMinute: 120, beatsPerBar: 4, downbeat: 0.5, duration: 30)
        for count in [1, 2, 4, 8] {
            let first = LoopRange(bars: count, at: 0.7, beats: late), other = LoopRange(bars: 2, at: first.start, beats: late)
            XCTAssertEqual(first.barCount(late), count); XCTAssertEqual(other.start, first.start, accuracy: 1e-9, "another length begins at the same place")
        }
    }

    /// E09-REQ-11: a room rings on over the seam of a loop.
    func testARoomRingsOverTheSeam() {
        // Sound only in the last part of the loop. In its silent first part the room is heard from the second round on.
        var x = [Float](repeating: 0, count: 40_000)
        for i in 16_000..<20_000 { x[i] = 0.4 * Float(sin(2 * Double.pi * 330 * Double(i) / rate)) }
        let mixer = Mixer(lead: sound(x)), controls = MixControls([Strip(level: 1)], effects: [EffectChoice(id: "great-hall", amount: 1), nil]).looping(LoopRange(start: 0, end: 20_000 / rate), sampleRate: rate)
        var wish = PlaybackWish(), head = PlaybackHead(), heard: [Float] = []
        wish.sound = mixer; wish.controls = controls; wish.isPlaying = true
        var l = [Float](repeating: 0, count: 500), r = l
        for _ in 0..<80 {
            l.withUnsafeMutableBufferPointer { l in r.withUnsafeMutableBufferPointer { r in head.render(wish, count: 500, left: l.baseAddress!, right: r.baseAddress!) } }
            heard += l
        }
        func level(_ from: Int) -> Float { AudioSamples(sampleRate: rate, channels: [Array(heard[from..<from + 4_000])]).rms }
        XCTAssertLessThan(level(4_000), 1e-4); XCTAssertGreaterThan(level(24_000), 0.003)
    }

    /// E09-REQ-02: both sides of a stereo sound stay on their sides, also beside a clip with one channel.
    func testStereoSoundsKeepTheirSides() {
        let stereo = AudioSamples(sampleRate: rate, channels: [sine(200, level: 0.4, count: 22_050), [Float](repeating: 0, count: 22_050)]), mono = AudioSamples(sampleRate: rate, channels: [sine(300, level: 0.4, count: 22_050)])
        let track = Track(name: "a", clips: [Clip(file: "s", start: 0, length: 0.5), Clip(file: "m", start: 1, length: 0.5)])
        let made = TrackSound.make(track, recordings: ["s": stereo, "m": mono], sampleRate: rate), mix = Mixer(lead: sound([Float](repeating: 0, count: 100)), tracks: [made])
        let stem = mix.trackStem(0, MixControls([.lead], tracks: [Track(name: "a", strip: Strip(level: 1))]))
        func level(_ channel: Int, _ from: Int) -> Float { AudioSamples(sampleRate: rate, channels: [Array(stem.channels[channel][from..<from + 8_000])]).rms }
        XCTAssertGreaterThan(level(0, 4_000), 0.2); XCTAssertLessThan(level(1, 4_000), 1e-4)
        XCTAssertGreaterThan(level(0, 48_000), 0.2); XCTAssertEqual(level(0, 48_000), level(1, 48_000), accuracy: 1e-4)
    }

    /// E09-REQ-15 and 16.
    func testClicksLieOnTheBeats() {
        let grid = BeatGrid(beatsPerMinute: 120, beatsPerBar: 3, downbeat: 0, duration: 4), silence = Mixer(lead: sound([Float](repeating: 0, count: 176_400)))
        func render(_ s: StudioSound, _ n: Int) -> [Float] {
            var l = [Float](repeating: 0, count: n), r = l, at = 0
            while at < n { let k = min(333, n - at); l.withUnsafeMutableBufferPointer { l in r.withUnsafeMutableBufferPointer { r in s.render(from: at, count: k, controls: MixControls([.lead]), left: l.baseAddress! + at, right: r.baseAddress! + at) } }; at += k }
            return l
        }
        func onsets(_ x: [Float]) -> [Int] { var out: [Int] = []; for i in x.indices where abs(x[i]) > 0.01 && (out.last.map { i - $0 > 5_000 } ?? true) { out.append(i) }; return out }
        let clicks = onsets(render(StudioSound(silence, beats: grid, isClicking: true), 88_200))
        XCTAssertEqual(clicks.count, 4); for (k, at) in clicks.enumerated() { XCTAssertEqual(at, k * 22_050, accuracy: 20) }
        let counted = StudioSound(silence, beats: grid, isClicking: false, countIn: true, from: 1)
        XCTAssertEqual(counted.lead, 66_150); XCTAssertEqual(onsets(render(counted, 150_000)).count, 3, "one bar, and then the music")
        // The music starts right after it, at its place.
        let ramp = Mixer(lead: sound((0..<88_200).map { Float($0) * 1e-6 })), sung = StudioSound(ramp, beats: grid, isClicking: false, countIn: true, from: 1)
        XCTAssertEqual(render(sung, 80_000)[66_150 + 500], Float(44_100 + 500) * 1e-6 * Float(Strip.lead.level), accuracy: 1e-5)
    }

    /// E09-REQ-15: counted in from the middle of a beat, all clicks are one pulse.
    func testTheCountInKeepsThePulse() {
        let grid = BeatGrid(beatsPerMinute: 120, beatsPerBar: 3, downbeat: 0, duration: 10), silence = Mixer(lead: sound([Float](repeating: 0, count: 441_000)))
        let counted = StudioSound(silence, beats: grid, isClicking: true, countIn: true, from: 1.2), n = 150_000
        XCTAssertEqual(counted.start, 52_920); XCTAssertEqual(counted.lead, 52_920, "three clicks, and then the rest of the beat")
        var l = [Float](repeating: 0, count: n), r = l
        l.withUnsafeMutableBufferPointer { l in r.withUnsafeMutableBufferPointer { r in counted.render(from: 0, count: n, controls: MixControls([.lead]), left: l.baseAddress!, right: r.baseAddress!) } }
        var clicks: [Int] = []
        for i in l.indices where abs(l[i]) > 0.01 && (clicks.last.map { i - $0 > 5_000 } ?? true) { clicks.append(i) }
        XCTAssertEqual(clicks.count, 7)
        for (k, at) in clicks.enumerated() { XCTAssertEqual(at, k * 22_050, accuracy: 20) }
    }

    /// E09-REQ-14.
    func testARecordingFindsItsPlace() throws {
        // At 100.5 s the player took the frame at 8 s. It was heard 0.02 s later. The recorder began at 98 s.
        let timing = OverdubTiming(playedAt: 100.5, position: 8, recordedAt: 98, outputDelay: 0.02, inputDelay: 0.01)
        XCTAssertEqual(timing.firstSample, 5.47, accuracy: 1e-9)
        let clip = try XCTUnwrap(timing.clip(file: "x", length: 10, start: 7.5))
        XCTAssertEqual(clip.start, 7.25, accuracy: 1e-9); XCTAssertEqual(clip.start - clip.from, 5.47, accuracy: 1e-9); XCTAssertEqual(clip.end, 15.47, accuracy: 1e-9)
        XCTAssertNil(timing.clip(file: "x", length: 1, start: 7.5), "nothing was sung after the count-in")
        var late = timing; late.correction = 0.03
        XCTAssertEqual(late.firstSample, 5.44, accuracy: 1e-9, "a recording that comes too late moves to the front")
        var early = timing; early.position = 1
        XCTAssertEqual(try XCTUnwrap(early.clip(file: "x", length: 10, start: 0)).start, 0, "the song begins at zero")
    }
}
