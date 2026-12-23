import XCTest
import VoxCore
import VoxDemo

/// The tests below trust this voice, so it is checked first.
final class SyntheticVoiceTests: XCTestCase {
    func testItSingsTheWrittenPitch() {
        var voice = SyntheticVoice()
        voice.vibratoCents = 0
        let sung = voice.sing([.init(midi: 57, start: 0.1, duration: 1)])
        let x = sung.audio.channels[0], rate = sung.audio.sampleRate
        // Autocorrelation over the steady middle: the best lag is one period of 220 Hz.
        let from = Int(0.4 * rate), n = Int(0.3 * rate)
        let similarity = (0...300).map { lag -> Float in
            var sum: Float = 0
            for i in from..<(from + n) { sum += x[i] * x[i + lag] }
            return sum
        }
        let best = (150...300).max { similarity[$0] < similarity[$1] }!
        XCTAssertEqual(Double(best), rate / 220, accuracy: 1.5)
        XCTAssertEqual(sung.pitch[500], 220, accuracy: 3)
        XCTAssertEqual(sung.pitch[20], 0)
    }

    func testItIsTheSameEveryTime() {
        let notes = Song.mary.sung()
        XCTAssertEqual(SyntheticVoice().sing(Array(notes.prefix(3))).audio, SyntheticVoice().sing(Array(notes.prefix(3))).audio)
    }

    func testVowelsDiffer() {
        func brightness(_ v: SyntheticVoice.Vowel) -> Double {
            let audio = SyntheticVoice().sing([.init(midi: 50, start: 0, duration: 0.5, vowel: v)]).audio
            let s = DSP.stft(audio.channels[0], sampleRate: audio.sampleRate, nFFT: 2_048, hop: 512)
            var low = 0.0, high = 0.0
            for k in 0..<s.bins { if s.frequency(ofBin: k) < 1_500 { low += Double(s[20, k]) } else if s.frequency(ofBin: k) < 3_500 { high += Double(s[20, k]) } }
            return high / low
        }
        XCTAssertGreaterThan(brightness(.i), 2 * brightness(.u))
    }
}
