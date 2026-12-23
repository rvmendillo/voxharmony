import XCTest
@testable import VoxCore

final class FourierTests: XCTestCase {
    private func noise(_ count: Int, seed: UInt64 = 1) -> [Float] {
        var random = SeededRandom(seed: seed)
        return (0..<count).map { _ in Float(random.unit() * 2 - 1) }
    }

    /// Against the definition of the transform.
    func testTheTransformIsRight() {
        for size in [4, 8, 64, 512] {
            let x = noise(size), (re, im) = RealFFT(size: size).forward(x)
            for k in 0...(size / 2) {
                var a = 0.0, b = 0.0
                for n in 0..<size {
                    let angle = -2 * Double.pi * Double(k * n % size) / Double(size)
                    a += Double(x[n]) * cos(angle); b += Double(x[n]) * sin(angle)
                }
                XCTAssertEqual(Double(re[k]), a, accuracy: 1e-3); XCTAssertEqual(Double(im[k]), b, accuracy: 1e-3)
            }
        }
    }

    func testCorrelationFindsADelay() {
        let x = noise(5_000), late = [Float](repeating: 0, count: 137) + x
        let r = ComplexFFT.crossCorrelation(late, x, maxLag: 400)
        XCTAssertEqual(r.indices.max { r[$0] < r[$1] }! - 400, 137)
        XCTAssertEqual(r[400 + 137], x.reduce(0.0) { $0 + Double($1 * $1) }, accuracy: 0.01)
    }

    func testBandsCoverTheirRange() {
        let bands = DSP.melFilterbank(sampleRate: 22_050, nFFT: 512, nMels: 20, fMin: 100, fMax: 6_000)
        XCTAssertEqual(bands.count, 20)
        XCTAssertGreaterThanOrEqual(Double(bands[0].start) * 22_050 / 512, 80)
        XCTAssertLessThanOrEqual(Double(bands[19].start + bands[19].weights.count - 1) * 22_050 / 512, 6_050)
        let tone = (0..<4_096).map { Float(sin(2 * .pi * 1_000 * Double($0) / 22_050)) }
        let levels = DSP.applyFilterbank(DSP.stft(tone, sampleRate: 22_050, nFFT: 512, hop: 128, power: true), bands)[16]
        let loudest = levels.indices.max { levels[$0] < levels[$1] }!
        let centre = (Double(bands[loudest].start) + Double(bands[loudest].weights.count - 1) / 2) * 22_050 / 512
        XCTAssertEqual(centre, 1_000, accuracy: 120)
    }

    func testSmallHelpers() {
        XCTAssertEqual(DSP.percentile([5, 1, 3, 2, 4], 0.5), 3)
        XCTAssertEqual(DSP.percentile([], 0.5), 0)
        XCTAssertEqual(DSP.parabolicOffset(1, 3, 2), 1.0 / 6, accuracy: 1e-9)
        XCTAssertEqual(DSP.parabolicOffset(1, 1, 1), 0)
        XCTAssertEqual(DSP.resample([], from: 44_100, to: 22_050), [])
    }
}
