import AVFoundation
import UniformTypeIdentifiers
import VoxCore

/// Brings a file's sound into the take library, and reads recordings back.
enum AudioImporter {
    enum Failure: Error, Equatable {
        case noSound, tooLong
        /// With the reason that the system gives.
        case notOpened(String)
    }

    /// Copies the sound of an audio or video file into a new take. The original is left alone.
    static func importFile(_ url: URL, into store: TakeStore, longest: Double = TakeLibrary.longestTake) async throws -> Take {
        let name = url.deletingPathExtension().lastPathComponent
        return try await withSound(of: url, longest: longest) { sound, length in
            let new = try store.prepare(name: name, origin: .imported, fileExtension: sound.pathExtension.lowercased())
            return try finish(new.take, in: store) {
                try FileManager.default.copyItem(at: sound, to: new.audio)
                return length
            }
        }
    }

    /// Copies the sound of a song to a take. The song before it stays until the new one has been read.
    static func importSong(_ url: URL, to take: Take, in store: TakeStore, longest: Double = TakeLibrary.longestTake) async throws -> URL {
        try await withSound(of: url, longest: longest) { sound, _ in try store.stageSong(sound, for: take) }
    }

    /// Copies a sound for an added track.
    static func importClip(_ url: URL, to take: Take, in store: TakeStore, at start: Double, longest: Double = TakeLibrary.longestTake) async throws -> Clip {
        try await withSound(of: url, longest: longest) { sound, length in
            let new = try store.newClip(of: take, fileExtension: sound.pathExtension.lowercased())
            try FileManager.default.copyItem(at: sound, to: new.url)
            return Clip(file: new.file, start: start, length: length)
        }
    }

    /// Gives `use` a file with the sound and its length: an audio file as it is, or the sound track of a video.
    ///
    /// A file from outside the app is copied first. The copy is removed at the end.
    static func withSound<Result: Sendable>(of original: URL, longest: Double, use: (URL, Double) throws -> Result) async throws -> Result {
        let file = try LocalCopy(of: original), url = file.url
        var isUsed = false
        defer { file.remove(isUsed: isUsed) }

        let isMovie = UTType(filenameExtension: url.pathExtension)?.conforms(to: .movie) ?? false
        if !isMovie, let length = duration(of: url), opens(url) {
            guard length <= longest else { throw Failure.tooLong }
            let result = try use(url, length)
            isUsed = true
            return result
        }
        let asset = AVURLAsset(url: url)
        guard let track = try? await asset.loadTracks(withMediaType: .audio).first,
              let source = try? await track.load(.formatDescriptions).first?.audioStreamBasicDescription,
              let length = try? await asset.load(.duration).seconds, length > 0 else { throw Failure.noSound }
        guard length <= longest else { throw Failure.tooLong }
        let copy = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".wav")
        defer { try? FileManager.default.removeItem(at: copy) }
        let result = try use(copy, extract(track, of: asset, like: source, to: copy))
        isUsed = true
        return result
    }

    /// Writes the recording, then the document. Leaves nothing behind when either fails.
    private static func finish(_ new: Take, in store: TakeStore, write: () throws -> Double) throws -> Take {
        var take = new
        do {
            take.duration = try write()
            try store.save(take)
            return take
        } catch {
            try? store.delete(take)
            throw error
        }
    }

    /// Length in seconds, or nil when the system cannot read the file.
    static func duration(of url: URL) -> Double? {
        guard let file = try? AVAudioFile(forReading: url), file.length > 0, file.processingFormat.sampleRate > 0 else { return nil }
        return Double(file.length) / file.processingFormat.sampleRate
    }

    /// A header can promise sound that is not there, so the first block is decoded too.
    private static func opens(_ url: URL) -> Bool {
        guard let file = try? AVAudioFile(forReading: url),
              let block = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: 4_096) else { return false }
        return (try? file.read(into: block)) != nil && block.frameLength > 0
    }

    private static func extract(_ track: AVAssetTrack, of asset: AVAsset, like source: AudioStreamBasicDescription, to url: URL) throws -> Double {
        guard let format = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: source.mSampleRate,
                                         channels: min(2, max(1, source.mChannelsPerFrame)), interleaved: true) else { throw Failure.noSound }
        let reader = try AVAssetReader(asset: asset)
        let output = AVAssetReaderTrackOutput(track: track, outputSettings: format.settings)
        guard reader.canAdd(output) else { throw Failure.noSound }
        reader.add(output)
        guard reader.startReading() else { throw Failure.noSound }
        let file = try AVAudioFile(forWriting: url, settings: [
            AVFormatIDKey: kAudioFormatLinearPCM, AVSampleRateKey: format.sampleRate, AVNumberOfChannelsKey: format.channelCount,
            AVLinearPCMBitDepthKey: 24, AVLinearPCMIsFloatKey: false, AVLinearPCMIsBigEndianKey: false,
        ], commonFormat: .pcmFormatFloat32, interleaved: true)
        while let sample = output.copyNextSampleBuffer() {
            let frames = CMSampleBufferGetNumSamples(sample)
            guard frames > 0, let block = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(frames)) else { continue }
            block.frameLength = AVAudioFrameCount(frames)
            guard CMSampleBufferCopyPCMDataIntoAudioBufferList(sample, at: 0, frameCount: Int32(frames), into: block.mutableAudioBufferList) == noErr else {
                throw Failure.noSound
            }
            try file.write(from: block)
        }
        guard reader.status == .completed, file.length > 0 else { throw Failure.noSound }
        return Double(file.length) / format.sampleRate
    }

    /// Decodes a recording for listening and analysis.
    ///
    /// Reads in blocks, so the sound is in memory only once, and stops after `longest` seconds. Version 0.3.0 set no limit.
    ///
    /// A song of ten minutes that was sung to began a few seconds after the recording, hence the five seconds more.
    ///
    /// The app works at 44.1 or 48 kHz. Everything else becomes 48 kHz here, which keeps long takes with high rates in memory.
    static func read(_ url: URL, longest: Double = TakeLibrary.longestTake + 5) throws -> AudioSamples {
        let file = try AVAudioFile(forReading: url)
        let format = file.processingFormat
        guard let block = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 65_536) else { throw Failure.noSound }
        let most = Int(min(Double(file.length), longest * format.sampleRate))
        var channels = [[Float]](repeating: [], count: Int(min(2, format.channelCount)))
        let isUsual = format.sampleRate == 44_100 || format.sampleRate == 48_000, rate = isUsual ? format.sampleRate : 48_000
        let converter = isUsual ? nil : try RateConverter(from: format, to: rate)
        for c in channels.indices { channels[c].reserveCapacity(Int(Double(most) * rate / format.sampleRate) + 1) }
        var done = 0
        while done < most {
            do { try file.read(into: block, frameCount: AVAudioFrameCount(min(65_536, most - done))) } catch {
                if done == 0 { throw error }
                break // the end of a damaged file: what came before still counts
            }
            guard block.frameLength > 0, let data = block.floatChannelData else { break }
            done += Int(block.frameLength)
            if let converter { try converter.convert(block, into: &channels); continue }
            for c in channels.indices { channels[c].append(contentsOf: UnsafeBufferPointer(start: data[c], count: Int(block.frameLength))) }
        }
        try converter?.convert(nil, into: &channels)
        guard !channels[0].isEmpty else { throw Failure.noSound }
        var audio = AudioSamples(sampleRate: rate, channels: channels)
        audio.removeBrokenSamples()
        return audio
    }
}

/// Changes the sample rate of a sound that comes in blocks.
private final class RateConverter {
    private let converter: AVAudioConverter
    private let out: AVAudioPCMBuffer

    init(from: AVAudioFormat, to rate: Double) throws {
        // More than two channels only work with their layout.
        let usual = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: rate, channels: min(2, from.channelCount), interleaved: false)
        let format = from.channelCount > 2 ? from.channelLayout.map { AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: rate, interleaved: false, channelLayout: $0) } : usual
        guard let format, let converter = AVAudioConverter(from: from, to: format),
              let out = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 65_536) else { throw AudioImporter.Failure.noSound }
        converter.sampleRateConverterQuality = AVAudioQuality.max.rawValue
        self.converter = converter
        self.out = out
    }

    /// Nil says that the sound is over.
    func convert(_ block: AVAudioPCMBuffer?, into channels: inout [[Float]]) throws {
        var waiting = block
        while true {
            var failure: NSError?
            let status = converter.convert(to: out, error: &failure) { _, state in
                if let next = waiting { waiting = nil; state.pointee = .haveData; return next }
                state.pointee = block == nil ? .endOfStream : .noDataNow
                return nil
            }
            if status == .error { throw failure ?? AudioImporter.Failure.noSound }
            if out.frameLength > 0, let data = out.floatChannelData {
                for c in channels.indices { channels[c].append(contentsOf: UnsafeBufferPointer(start: data[c], count: Int(out.frameLength))) }
            }
            if status != .haveData { return }
        }
    }
}
