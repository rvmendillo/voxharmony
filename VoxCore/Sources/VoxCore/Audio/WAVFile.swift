import Foundation

public enum WAVError: Error, Equatable, LocalizedError {
    case notRIFF, unsupportedFormat(String), truncated

    public var errorDescription: String? {
        switch self {
        case .notRIFF: return "Not a RIFF/WAVE file."
        case .unsupportedFormat(let s): return "Unsupported WAV format: \(s)"
        case .truncated: return "The WAV file is truncated."
        }
    }
}

/// PCM and float WAV reader and writer (8/16/24/32-bit integer, 32/64-bit float, WAVE_FORMAT_EXTENSIBLE).
public enum WAVFile {
    /// Where the pieces of a WAV file are.
    struct Layout: Equatable {
        var format = 0, channels = 0, rate = 0, bits = 0
        /// Offset of the first sample byte.
        var dataStart = 0
        /// Length of the sample data as the header states it.
        var statedLength = 0
        /// Length of the sample data that is really there.
        var realLength = 0
        var bytesPerFrame: Int { bits / 8 * channels }
    }

    static func layout(_ b: UnsafeBufferPointer<UInt8>, fileSize: Int? = nil) throws -> Layout {
        let size = fileSize ?? b.count
        func tag(_ p: Int) -> String { String(decoding: b[p..<p + 4], as: UTF8.self) }
        func u16(_ p: Int) -> Int { Int(b[p]) | Int(b[p + 1]) << 8 }
        func u32(_ p: Int) -> Int { u16(p) | u16(p + 2) << 16 }
        guard b.count >= 12, tag(0) == "RIFF", tag(8) == "WAVE" else { throw WAVError.notRIFF }
        var l = Layout()
        var pos = 12
        while pos + 8 <= b.count {
            let id = tag(pos), length = u32(pos + 4), body = pos + 8
            if id == "fmt " {
                guard body + 16 <= b.count else { throw WAVError.truncated }
                l.format = u16(body); l.channels = u16(body + 2); l.rate = u32(body + 4); l.bits = u16(body + 14)
                if l.format == 0xFFFE, length >= 26, body + 26 <= b.count {
                    l.format = u16(body + 24) // the sub-format GUID starts with the format code
                }
            } else if id == "data" {
                guard l.channels > 0, l.rate > 0 else { throw WAVError.truncated }
                guard (l.format == 1 && [8, 16, 24, 32].contains(l.bits)) || (l.format == 3 && [32, 64].contains(l.bits)) else {
                    throw WAVError.unsupportedFormat("format \(l.format), \(l.bits) bits")
                }
                l.dataStart = body
                l.statedLength = length
                // A recorder that was killed leaves 0 or a placeholder here. The samples run to the end of the file.
                let available = max(0, size - body)
                l.realLength = length == 0 || length > available ? available : length
                l.realLength -= l.realLength % l.bytesPerFrame
                return l
            }
            pos = body + length + (length & 1)
        }
        throw WAVError.truncated
    }

    public static func read(data: Data) throws -> AudioSamples {
        try data.withUnsafeBytes { raw in
            let b = raw.bindMemory(to: UInt8.self)
            let l = try layout(b)
            let frames = l.realLength / l.bytesPerFrame
            let bytes = l.bits / 8
            var out = AudioSamples(sampleRate: Double(l.rate), channelCount: l.channels, frames: frames)
            guard frames > 0 else { return out }
            for c in 0..<l.channels {
                out.channels[c].withUnsafeMutableBufferPointer { dst in
                    var p = l.dataStart + c * bytes
                    for f in 0..<frames {
                        func u32() -> UInt32 { UInt32(b[p]) | UInt32(b[p + 1]) << 8 | UInt32(b[p + 2]) << 16 | UInt32(b[p + 3]) << 24 }
                        switch (l.format, l.bits) {
                        case (1, 8): dst[f] = (Float(b[p]) - 128) / 128
                        case (1, 16): dst[f] = Float(Int16(bitPattern: UInt16(b[p]) | UInt16(b[p + 1]) << 8)) / 32_768
                        case (1, 24):
                            let u = UInt32(b[p]) << 8 | UInt32(b[p + 1]) << 16 | UInt32(b[p + 2]) << 24
                            dst[f] = Float(Int32(bitPattern: u) >> 8) / 8_388_608
                        case (1, _): dst[f] = Float(Double(Int32(bitPattern: u32())) / 2_147_483_648)
                        case (3, 32): dst[f] = Float(bitPattern: u32())
                        default:
                            var u: UInt64 = 0
                            for k in 0..<8 { u |= UInt64(b[p + k]) << (8 * UInt64(k)) }
                            dst[f] = Float(Double(bitPattern: u))
                        }
                        p += l.bytesPerFrame
                    }
                }
            }
            return out
        }
    }

    public static func read(url: URL) throws -> AudioSamples {
        try read(data: Data(contentsOf: url, options: .mappedIfSafe))
    }

    public enum SampleFormat: Sendable { case int16, int24, float32 }

    /// Encodes the samples. 16-bit and 24-bit output uses TPDF dither so quiet passages stay clean.
    public static func encode(_ audio: AudioSamples, format: SampleFormat = .int24, dither: Bool = true) -> Data {
        let channels = audio.channelCount, frames = audio.frameCount
        let bytes: Int, code: Int
        switch format {
        case .int16: bytes = 2; code = 1
        case .int24: bytes = 3; code = 1
        case .float32: bytes = 4; code = 3
        }
        let length = frames * channels * bytes
        let rate = Int(audio.sampleRate)
        var out = [UInt8](repeating: 0, count: 44 + length + (length & 1))
        out.withUnsafeMutableBufferPointer { d in
            var p = 0
            func put(_ v: Int, _ n: Int) { for k in 0..<n { d[p] = UInt8(truncatingIfNeeded: v >> (8 * k)); p += 1 } }
            func put(_ s: String) { for u in s.utf8 { d[p] = u; p += 1 } }
            put("RIFF"); put(36 + length + (length & 1), 4); put("WAVE")
            put("fmt "); put(16, 4); put(code, 2); put(channels, 2); put(rate, 4)
            put(rate * channels * bytes, 4); put(channels * bytes, 2); put(bytes * 8, 2)
            put("data"); put(length, 4)
            for c in 0..<channels {
                var noise = SeededRandom(seed: 12_345 &+ UInt64(c))
                audio.channels[c].withUnsafeBufferPointer { src in
                    var q = 44 + c * bytes
                    for f in 0..<frames {
                        let v = src[f]
                        let bits: Int
                        switch format {
                        case .float32: bits = Int(v.bitPattern)
                        case .int16: bits = quantise(v, 32_767, dither, &noise)
                        case .int24: bits = quantise(v, 8_388_607, dither, &noise)
                        }
                        for k in 0..<bytes { d[q + k] = UInt8(truncatingIfNeeded: bits >> (8 * k)) }
                        q += bytes * channels
                    }
                }
            }
        }
        return Data(out)
    }

    @inline(__always)
    private static func quantise(_ v: Float, _ full: Double, _ dither: Bool, _ noise: inout SeededRandom) -> Int {
        var x = Double(v) * full
        if dither { x += noise.unit() - noise.unit() }
        return x.isFinite ? Int(max(-full - 1, min(full, x.rounded()))) : 0
    }

    public static func write(_ audio: AudioSamples, to url: URL, format: SampleFormat = .int24) throws {
        try encode(audio, format: format).write(to: url, options: .atomic)
    }

    /// True when the file holds sound, whatever its header says about the length.
    public static func holdsSound(_ url: URL) -> Bool {
        guard let handle = try? FileHandle(forReadingFrom: url), let size = try? handle.seekToEnd() else { return false }
        defer { try? handle.close() }
        guard (try? handle.seek(toOffset: 0)) != nil, let head = try? handle.read(upToCount: 65_536) else { return false }
        let found = try? head.withUnsafeBytes { try Self.layout($0.bindMemory(to: UInt8.self), fileSize: Int(size)) }
        return (found?.realLength ?? 0) > 0
    }

    /// Corrects the lengths in the header of a recording that was cut off. Returns true when the file was changed.
    @discardableResult
    public static func repair(url: URL) throws -> Bool {
        let handle = try FileHandle(forUpdating: url)
        defer { try? handle.close() }
        let size = Int(try handle.seekToEnd())
        try handle.seek(toOffset: 0)
        let head = try handle.read(upToCount: 65_536) ?? Data()
        let l = try head.withUnsafeBytes { try layout($0.bindMemory(to: UInt8.self), fileSize: size) }
        guard l.realLength != l.statedLength else { return false }
        func bytes(_ v: Int) -> Data { Data((0..<4).map { UInt8(truncatingIfNeeded: v >> (8 * $0)) }) }
        try handle.seek(toOffset: 4)
        try handle.write(contentsOf: bytes(l.dataStart - 8 + l.realLength))
        try handle.seek(toOffset: UInt64(l.dataStart - 4))
        try handle.write(contentsOf: bytes(l.realLength))
        return true
    }
}
