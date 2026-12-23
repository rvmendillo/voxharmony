import AVFoundation
import UniformTypeIdentifiers
import VoxCore

/// Brings a file's sound into the take library, and reads recordings back.
enum AudioImporter {
    enum Failure: Error { case noSound, tooLong }

    /// Copies the sound of an audio or video file into a new take. The original is left alone.
    static func importFile(_ url: URL, into store: TakeStore, longest: Double = TakeLibrary.longestTake) async throws -> Take {
        let isScoped = url.startAccessingSecurityScopedResource()
        defer { if isScoped { url.stopAccessingSecurityScopedResource() } }

        let name = url.deletingPathExtension().lastPathComponent
        let type = UTType(filenameExtension: url.pathExtension)
        let isMovie = type?.conforms(to: .movie) ?? false
        // An audio file is copied as it is. From a video only the sound is taken.
        if !isMovie, let length = duration(of: url), opens(url) {
            guard length <= longest else { throw Failure.tooLong }
            let new = try store.prepare(name: name, origin: .imported, fileExtension: url.pathExtension.lowercased())
            return try finish(new.take, in: store) {
                try FileManager.default.copyItem(at: url, to: new.audio)
                return length
            }
        }
        let asset = AVURLAsset(url: url)
        guard let track = try? await asset.loadTracks(withMediaType: .audio).first,
              let source = try? await track.load(.formatDescriptions).first?.audioStreamBasicDescription,
              let length = try? await asset.load(.duration).seconds, length > 0 else { throw Failure.noSound }
        guard length <= longest else { throw Failure.tooLong }
        let new = try store.prepare(name: name, origin: .imported, fileExtension: "wav")
        return try finish(new.take, in: store) { try extract(track, of: asset, like: source, to: new.audio) }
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
    static func read(_ url: URL, longest: Double = TakeLibrary.longestTake) throws -> AudioSamples {
        let file = try AVAudioFile(forReading: url)
        let format = file.processingFormat
        guard let block = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 65_536) else { throw Failure.noSound }
        let most = Int(min(Double(file.length), longest * format.sampleRate))
        var channels = [[Float]](repeating: [], count: Int(min(2, format.channelCount)))
        for c in channels.indices { channels[c].reserveCapacity(most) }
        while channels[0].count < most {
            do { try file.read(into: block, frameCount: AVAudioFrameCount(min(65_536, most - channels[0].count))) } catch {
                if channels[0].isEmpty { throw error }
                break // the end of a damaged file: what came before still counts
            }
            guard block.frameLength > 0, let data = block.floatChannelData else { break }
            for c in channels.indices { channels[c].append(contentsOf: UnsafeBufferPointer(start: data[c], count: Int(block.frameLength))) }
        }
        guard !channels[0].isEmpty else { throw Failure.noSound }
        return AudioSamples(sampleRate: format.sampleRate, channels: channels)
    }
}
