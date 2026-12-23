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
        let beats = (0..<40).map { 0.4 + Double($0) * beat }, read = SoundChords.read(x, beats: beats)
        for span in read.dropFirst() { XCTAssertLessThan(beats.map { abs($0 - span.start) }.min()!, 1e-9) }
        XCTAssertGreaterThan(right(read, truth), 0.9)
        for (a, b) in zip(read, read.dropFirst()) { XCTAssertEqual(a.end, b.start); XCTAssertNotEqual(a.chord, b.chord) }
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
        let read = SoundChords.read(x, notes: notes, beats: (0...6).map { Double($0) * 0.997 })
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
}
