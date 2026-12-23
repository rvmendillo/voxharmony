import Foundation

/// The sung pitch over time.
public struct PitchTrace: Equatable, Sendable {
    /// Seconds between frames. Frame `i` is centred on `i * step`.
    public let step: Double
    /// Pitch as a MIDI number with fractions, or `unvoiced` where there is no clear pitch.
    public var midi: [Float]
    /// How periodic the sound is, 0 to 1.
    public var clarity: [Float]
    /// Loudness over 20 ms, in dB relative to full scale.
    public var level: [Float]

    public static let unvoiced: Float = -1

    public init(step: Double, midi: [Float], clarity: [Float], level: [Float]) {
        self.step = step; self.midi = midi; self.clarity = clarity; self.level = level
    }

    public var count: Int { midi.count }
    public func isVoiced(_ i: Int) -> Bool { midi[i] > 0 }
    public func index(at time: Double) -> Int { min(max(0, count - 1), max(0, Int((time / step).rounded()))) }
}

/// Stored as small whole numbers: half a megabyte for a long take instead of ten.
extension PitchTrace: Codable {
    private enum Key: String, CodingKey { case step, midi, clarity, level }

    /// Whole numbers for each part: half a cent, a ten-thousandth and a hundredth of a dB.
    private static let scales: (midi: Float, clarity: Float, level: Float) = (200, 10_000, 100)

    private static func whole(_ v: Float, _ scale: Float) -> Int16 { Int16(max(-32_768, min(32_767, (v * scale).rounded()))) }

    /// What is left after storing and reading it. A take is heard with these values from the start, so that it sounds the
    /// same when it is opened again (AD-8).
    var asStored: PitchTrace {
        func through(_ x: [Float], _ scale: Float) -> [Float] { x.map { Float(PitchTrace.whole($0, scale)) / scale } }
        let scales = PitchTrace.scales
        return PitchTrace(step: step, midi: through(midi, scales.midi), clarity: through(clarity, scales.clarity), level: through(level, scales.level))
    }

    private static func pack(_ x: [Float], _ scale: Float) -> Data {
        var bytes = Data(capacity: 2 * x.count)
        for v in x {
            let n = UInt16(bitPattern: whole(v, scale))
            bytes.append(UInt8(n & 0xFF)); bytes.append(UInt8(n >> 8))
        }
        return bytes
    }

    private static func unpack(_ data: Data, _ scale: Float) -> [Float] {
        let b = [UInt8](data)
        return stride(from: 0, to: b.count - 1, by: 2).map { Float(Int16(bitPattern: UInt16(b[$0]) | UInt16(b[$0 + 1]) << 8)) / scale }
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: Key.self)
        try c.encode(step, forKey: .step)
        try c.encode(Self.pack(midi, Self.scales.midi), forKey: .midi)
        try c.encode(Self.pack(clarity, Self.scales.clarity), forKey: .clarity)
        try c.encode(Self.pack(level, Self.scales.level), forKey: .level)
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: Key.self)
        step = try c.decode(Double.self, forKey: .step)
        midi = Self.unpack(try c.decode(Data.self, forKey: .midi), Self.scales.midi)
        clarity = Self.unpack(try c.decode(Data.self, forKey: .clarity), Self.scales.clarity)
        level = Self.unpack(try c.decode(Data.self, forKey: .level), Self.scales.level)
        guard step > 0, clarity.count == midi.count, level.count == midi.count else {
            throw DecodingError.dataCorruptedError(forKey: .midi, in: c, debugDescription: "The parts of the pitch trace differ in length.")
        }
    }
}
