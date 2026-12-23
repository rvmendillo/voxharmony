import XCTest
@testable import VoxCore

final class AudioTests: XCTestCase {
    private func tone(_ rate: Double = 44_100, seconds: Double = 0.5, channels: Int = 2) -> AudioSamples {
        AudioSamples(sampleRate: rate, channels: (0..<channels).map { c in
            (0..<Int(rate * seconds)).map { Float(0.6 * sin(2 * .pi * Double(220 * (c + 1)) * Double($0) / rate)) }
        })
    }

    func testWAVKeepsSamplesInEveryFormat() throws {
        let audio = tone()
        for (format, tolerance) in [(WAVFile.SampleFormat.int16, Float(7e-5)), (.int24, 3e-7), (.float32, 0)] {
            let back = try WAVFile.read(data: WAVFile.encode(audio, format: format))
            XCTAssertEqual(back.sampleRate, audio.sampleRate)
            XCTAssertEqual(back.channelCount, 2)
            XCTAssertEqual(back.frameCount, audio.frameCount)
            for c in 0..<2 { for (a, b) in zip(audio.channels[c], back.channels[c]) { XCTAssertEqual(a, b, accuracy: tolerance) } }
        }
    }

    func testWAVLimitsValuesOutsideTheRange() throws {
        let loud = AudioSamples(sampleRate: 8_000, channels: [[2, -2, .nan, 0.5]])
        let back = try WAVFile.read(data: WAVFile.encode(loud, format: .int16, dither: false)).channels[0]
        XCTAssertEqual(back[0], 1, accuracy: 1e-4)
        XCTAssertEqual(back[1], -1, accuracy: 1e-4)
        XCTAssertEqual(back[2], 0)
        XCTAssertEqual(back[3], 0.5, accuracy: 1e-4)
    }

    func testWAVRefusesOtherData() {
        XCTAssertThrowsError(try WAVFile.read(data: Data("not a sound".utf8))) { XCTAssertEqual($0 as? WAVError, .notRIFF) }
        XCTAssertThrowsError(try WAVFile.read(data: Data()))
        let cut = WAVFile.encode(tone(channels: 1)).prefix(30)
        XCTAssertThrowsError(try WAVFile.read(data: Data(cut)))
    }

    /// A recorder that was killed never wrote the final length.
    func testUnfinishedRecordingIsReadAndRepaired() throws {
        let audio = tone(channels: 1)
        var data = WAVFile.encode(audio, format: .int24)
        data.replaceSubrange(4..<8, with: [0, 0, 0, 0])
        data.replaceSubrange(40..<44, with: [0, 0, 0, 0])
        data.append(contentsOf: [1, 2]) // half a sample
        XCTAssertEqual(try WAVFile.read(data: data).frameCount, audio.frameCount)

        let url = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString).wav")
        defer { try? FileManager.default.removeItem(at: url) }
        try data.write(to: url)
        XCTAssertTrue(WAVFile.holdsSound(url), "a header without a length does not mean an empty recording")
        XCTAssertTrue(try WAVFile.repair(url: url))
        XCTAssertFalse(try WAVFile.repair(url: url), "a repaired file needs no second repair")
        let fixed = try Data(contentsOf: url)
        let length = fixed[40..<44].enumerated().reduce(0) { $0 | Int($1.element) << (8 * $1.offset) }
        XCTAssertEqual(length, audio.frameCount * 3)
        XCTAssertEqual(try WAVFile.read(url: url).frameCount, audio.frameCount)
        try WAVFile.encode(AudioSamples(sampleRate: 48_000, channels: [[]])).write(to: url)
        XCTAssertFalse(WAVFile.holdsSound(url))
        XCTAssertFalse(WAVFile.holdsSound(url.appendingPathExtension("missing")))
    }

    func testWaveformFollowsTheLoudness() {
        let quietThenLoud = [Float](repeating: 0.1, count: 1_000) + [Float](repeating: -0.8, count: 1_000)
        let w = Waveform(quietThenLoud, sampleRate: 10_000, step: 0.01)
        XCTAssertEqual(w.levels.count, 20)
        XCTAssertEqual(w.levels[0], 0.1, accuracy: 1e-6)
        XCTAssertEqual(w.levels[19], 0.8, accuracy: 1e-6)
        XCTAssertEqual(w.level(from: 0.05, to: 0.15), 0.8, accuracy: 1e-6)
        XCTAssertEqual(w.level(from: 5, to: 6), 0)
        XCTAssertEqual(Waveform([], sampleRate: 44_100).levels.count, 0)
    }

    func testResamplingKeepsPitchAndLevel() {
        let x = tone(channels: 1).channels[0]
        let y = DSP.resample(x, from: 44_100, to: 22_050)
        XCTAssertEqual(Double(y.count), Double(x.count) / 2, accuracy: 1)
        let middle = y[2_000..<8_000]
        XCTAssertEqual(middle.map(abs).max()!, 0.6, accuracy: 0.01)
        let crossings = zip(middle, middle.dropFirst()).filter { $0 < 0 && $1 >= 0 }.count
        XCTAssertEqual(Double(crossings) * 22_050 / 6_000, 220, accuracy: 4)
    }
}
