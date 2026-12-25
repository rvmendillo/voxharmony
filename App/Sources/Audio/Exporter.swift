import AVFoundation
import VoxCore

/// Writes the music into files. It pulls the same mixer as the preview (INV-5).
enum Exporter {
    enum Kind: String, CaseIterable, Identifiable, Sendable {
        case m4a, wav, stems, pdf, musicxml, midi, dawproject
        var id: Self { self }
        /// Notes on paper or in a file need a melody.
        var needsNotes: Bool { [.pdf, .musicxml, .midi, .dawproject].contains(self) }
        var fileExtension: String { self == .midi ? "mid" : self == .stems ? "wav" : rawValue }
    }

    /// What the files with notes are made from.
    struct Notes: Sendable {
        let score: Score
        let song: SongFrame
        let tracks: [Track]
        /// Lead and voices as they stand in the mixer.
        let strips: [Strip]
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
            if now.domain == "AVFoundationErrorDomain" && now.code == -11_807 { return true }
            next = now.userInfo[NSUnderlyingErrorKey] as? NSError
        }
        return false
    }

    /// `names` belong to the channels: the lead first, then the voices. When anything fails, or `stop` is
    /// raised, no file is left behind.
    static func export(_ kind: Kind, _ mixer: Mixer, _ controls: MixControls, names: [String], tracks: [String] = [], notes: Notes? = nil, title: String, to folder: URL, stop: StopSign? = nil) throws -> [URL] {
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
                    try write(make(), to: url)
                }
                // The time stamp goes in once the files are closed.
                for (url, name) in zip(written, (voices + added).map(\.0)) { try WAVFile.stamp(url, name: name) }
            case .pdf, .musicxml, .midi, .dawproject:
                guard let notes else { throw CocoaError(.fileWriteUnknown) }
                let url = folder.appendingPathComponent("\(title).\(kind.fileExtension)")
                written.append(url)
                switch kind {
                case .pdf: try ScorePen.pdf(notes.score, to: url)
                case .musicxml: try Data(notes.score.musicXML().utf8).write(to: url, options: .atomic)
                case .midi: try notes.score.midi(tracks: notes.tracks, song: notes.song).data().write(to: url, options: .atomic)
                default: try writeProject(mixer, names, notes, to: url, stop: stop)
                }
            }
            return written
        } catch {
            written.forEach { try? FileManager.default.removeItem(at: $0) }
            throw error
        }
    }

    /// Every channel at full level, with its level and place in the project, so that they can be changed there.
    private static func writeProject(_ mixer: Mixer, _ names: [String], _ notes: Notes, to url: URL, stop: StopSign?) throws {
        let plain = MixControls(names.map { _ in Strip(level: 1) }, tracks: notes.tracks.map { track in var t = track; t.strip = Strip(level: 1); t.effect = nil; return t })
        let zip = try ZipWriter(url), part = url.deletingLastPathComponent().appendingPathComponent("part.wav")
        defer { try? FileManager.default.removeItem(at: part) }
        var stems: [DAWProject.Stem] = []
        func add(_ name: String, _ strip: Strip, _ sound: AudioSamples) throws {
            if stop?.isUp == true { throw Cancelled() }
            try? FileManager.default.removeItem(at: part)
            try write(sound, to: part)
            let path = "audio/\(stems.count + 1) \(FileName.safe(name)).wav"
            try zip.add(path, file: part)
            stems.append(.init(name: name, path: path, duration: sound.duration, sampleRate: sound.sampleRate, strip: strip))
        }
        for (i, name) in names.enumerated() where i < mixer.channelCount { try add(name, i < notes.strips.count ? notes.strips[i] : .lead, mixer.stem(i, plain)) }
        for (i, track) in notes.tracks.enumerated() where i < mixer.trackCount { try add(track.name, track.strip, mixer.trackStem(i, plain)) }
        try zip.add("project.xml", Data(DAWProject.project(notes.score, midi: notes.score.midi(tracks: notes.tracks, song: notes.song), stems: stems).utf8))
        try zip.add("metadata.xml", Data(DAWProject.metadata(notes.score.title).utf8))
        try zip.close()
    }

    /// The file is closed when this returns.
    private static func write(_ sound: AudioSamples, to url: URL) throws {
        let file = try makeFile(url, sampleRate: sound.sampleRate, asM4A: false, isFloat: true)
        try append(sound, to: file)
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
