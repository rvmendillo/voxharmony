import AVFoundation
import VoxCore

/// Writes the music into files. It pulls the same mixer as the preview (INV-5).
enum Exporter {
    enum Kind: String, CaseIterable, Identifiable, Sendable {
        case m4a, wav, stems
        var id: Self { self }
    }

    struct Cancelled: Error {}

    private static var allExports: URL { FileManager.default.temporaryDirectory.appendingPathComponent("Exports", isDirectory: true) }

    /// Exports stay on the device only until they have been handed over.
    static func removeAll() { try? FileManager.default.removeItem(at: allExports) }

    /// A new folder for one export. Older exports are removed.
    static func freshFolder() throws -> URL {
        removeAll()
        let folder = allExports.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder
    }

    static func isFull(_ error: any Error) -> Bool {
        var next: NSError? = error as NSError
        while let now = next {
            if now.domain == NSCocoaErrorDomain && now.code == NSFileWriteOutOfSpaceError || now.domain == NSPOSIXErrorDomain && now.code == Int(ENOSPC) { return true }
            // AVAudioFile passes the number of the file system on as it is, or as "dsk full".
            if now.domain == NSOSStatusErrorDomain && (now.code == -34 || now.code == Int(ENOSPC)) { return true }
            next = now.userInfo[NSUnderlyingErrorKey] as? NSError
        }
        return false
    }

    /// `names` belong to the channels: the lead first, then the voices. When anything fails, or `stop` is
    /// raised, no file is left behind.
    static func export(_ kind: Kind, _ mixer: Mixer, _ controls: MixControls, names: [String], tracks: [String] = [], title: String, to folder: URL, stop: StopSign? = nil) throws -> [URL] {
        let title = FileName.safe(title)
        var written: [URL] = []
        do {
            switch kind {
            case .m4a, .wav:
                let url = folder.appendingPathComponent("\(title).\(kind.rawValue)")
                written.append(url)
                try writeMix(mixer.copy(), controls, to: url, asM4A: kind == .m4a, stop: stop)
            case .stems:
                let voices = names.indices.filter { $0 < mixer.channelCount && controls.isAudible($0) }.map { i in (names[i], { mixer.stem(i, controls) }) }
                let added = tracks.indices.filter { $0 < mixer.trackCount && controls.isTrackAudible($0) }.map { i in (tracks[i], { mixer.trackStem(i, controls) }) }
                var used: Set<String> = []
                for (name, make) in voices + added {
                    if stop?.isUp == true { throw Cancelled() }
                    // Two tracks can have the same name.
                    var unique = FileName.safe(name), k = 2
                    while !used.insert(unique.lowercased()).inserted { unique = "\(FileName.safe(name)) \(k)"; k += 1 }
                    let url = folder.appendingPathComponent("\(title) - \(unique).wav")
                    written.append(url)
                    let stem = make()
                    let file = try makeFile(url, sampleRate: stem.sampleRate, asM4A: false, isFloat: true)
                    try append(stem, to: file)
                }
            }
            return written
        } catch {
            written.forEach { try? FileManager.default.removeItem(at: $0) }
            throw error
        }
    }

    /// The importer sees to it that the rate is 44.1 or 48 kHz, which AAC knows.
    private static func writeMix(_ mixer: Mixer, _ controls: MixControls, to url: URL, asM4A: Bool, stop: StopSign?) throws {
        let file = try makeFile(url, sampleRate: mixer.sampleRate, asM4A: asM4A)
        try mixer.render(controls, blockSize: 32_768) { block in
            if stop?.isUp == true { throw Cancelled() }
            try append(block, to: file)
        }
    }

    private static func makeFile(_ url: URL, sampleRate: Double, asM4A: Bool, isFloat: Bool = false) throws -> AVAudioFile {
        // Stems have no limiter. Whole numbers would cut off what is louder than full scale.
        let settings: [String: Any] = asM4A
            ? [AVFormatIDKey: kAudioFormatMPEG4AAC, AVSampleRateKey: sampleRate, AVNumberOfChannelsKey: 2, AVEncoderBitRateKey: 256_000]
            : [AVFormatIDKey: kAudioFormatLinearPCM, AVSampleRateKey: sampleRate, AVNumberOfChannelsKey: 2, AVLinearPCMBitDepthKey: isFloat ? 32 : 24,
               AVLinearPCMIsFloatKey: isFloat, AVLinearPCMIsBigEndianKey: false]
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
