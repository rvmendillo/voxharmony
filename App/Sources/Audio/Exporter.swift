import AVFoundation
import VoxCore

/// Writes the music into files. It pulls the same mixer as the preview (INV-5).
enum Exporter {
    enum Kind: String, CaseIterable, Identifiable, Sendable {
        case m4a, wav, stems
        var id: Self { self }
    }

    /// A new folder for one export. Older exports are removed: the share sheet has handed them over long ago.
    static func freshFolder() throws -> URL {
        let all = FileManager.default.temporaryDirectory.appendingPathComponent("Exports", isDirectory: true)
        try? FileManager.default.removeItem(at: all)
        let folder = all.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder
    }

    /// `names` belong to the channels: the lead first, then the voices. When anything fails, no file is left behind.
    static func export(_ kind: Kind, _ mixer: Mixer, _ controls: MixControls, names: [String], title: String, to folder: URL) throws -> [URL] {
        let title = FileName.safe(title)
        var written: [URL] = []
        do {
            switch kind {
            case .m4a, .wav:
                let url = folder.appendingPathComponent("\(title).\(kind.rawValue)")
                written.append(url)
                try writeMix(mixer.copy(), controls, to: url, asM4A: kind == .m4a)
            case .stems:
                for (channel, name) in names.enumerated() where controls.isAudible(channel) {
                    let url = folder.appendingPathComponent("\(title) - \(FileName.safe(name)).wav")
                    written.append(url)
                    let stem = mixer.stem(channel, controls)
                    let file = try makeFile(url, sampleRate: stem.sampleRate, asM4A: false)
                    try append(stem, to: file)
                }
            }
            return written
        } catch {
            written.forEach { try? FileManager.default.removeItem(at: $0) }
            throw error
        }
    }

    private static func writeMix(_ mixer: Mixer, _ controls: MixControls, to url: URL, asM4A: Bool) throws {
        // AAC ends at 48 kHz. A recording above that is rare enough to be converted in one piece.
        if asM4A, mixer.sampleRate > 48_000 {
            var whole = AudioSamples(sampleRate: mixer.sampleRate, channelCount: 2, frames: 0)
            mixer.render(controls) { block in for c in 0..<2 { whole.channels[c] += block.channels[c] } }
            let low = AudioSamples(sampleRate: 48_000, channels: whole.channels.map { DSP.resample($0, from: mixer.sampleRate, to: 48_000) })
            return try append(low, to: makeFile(url, sampleRate: 48_000, asM4A: true))
        }
        let file = try makeFile(url, sampleRate: mixer.sampleRate, asM4A: asM4A)
        try mixer.render(controls, blockSize: 32_768) { try append($0, to: file) }
    }

    private static func makeFile(_ url: URL, sampleRate: Double, asM4A: Bool) throws -> AVAudioFile {
        let settings: [String: Any] = asM4A
            ? [AVFormatIDKey: kAudioFormatMPEG4AAC, AVSampleRateKey: sampleRate, AVNumberOfChannelsKey: 2, AVEncoderBitRateKey: 256_000]
            : [AVFormatIDKey: kAudioFormatLinearPCM, AVSampleRateKey: sampleRate, AVNumberOfChannelsKey: 2, AVLinearPCMBitDepthKey: 24,
               AVLinearPCMIsFloatKey: false, AVLinearPCMIsBigEndianKey: false]
        return try AVAudioFile(forWriting: url, settings: settings, commonFormat: .pcmFormatFloat32, interleaved: false)
    }

    private static func append(_ audio: AudioSamples, to file: AVAudioFile) throws {
        let size = 65_536
        guard let block = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(min(size, max(1, audio.frameCount)))),
              let data = block.floatChannelData else { throw CocoaError(.fileWriteUnknown) }
        for from in stride(from: 0, to: audio.frameCount, by: size) {
            let n = min(size, audio.frameCount - from)
            for c in 0..<2 { audio.channels[c].withUnsafeBufferPointer { data[c].update(from: $0.baseAddress! + from, count: n) } }
            block.frameLength = AVAudioFrameCount(n)
            try file.write(from: block)
        }
    }
}
