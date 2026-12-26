import AVFoundation
import XCTest
import VoxCore
import VoxDemo
@testable import VoxHarmony

/// Recording, importing, playing and keeping takes, with real system files and decoders.
@MainActor
final class TakeFlowTests: XCTestCase {
    private var folder: URL!
    private var store: TakeStore!

    override func setUp() async throws {
        folder = FileManager.default.temporaryDirectory.appendingPathComponent("flow-\(UUID().uuidString)", isDirectory: true)
        store = try TakeStore(root: folder.appendingPathComponent("VoxHarmony", isDirectory: true))
    }

    override func tearDown() async throws { try? FileManager.default.removeItem(at: folder) }

    // MARK: Record

    func testARecordingBecomesATake() async throws {
        let microphone = DemoMicrophone()
        microphone.speed = 10
        let session = RecordingSession(store: store, microphone: microphone)
        await session.start(now: Date(timeIntervalSince1970: 1_000_000))
        XCTAssertEqual(session.phase, .recording)
        try await Task.sleep(for: .milliseconds(400))
        XCTAssertGreaterThan(session.time, 1)
        XCTAssertGreaterThan(session.levels.count, 2)
        let sungFor = microphone.time
        session.stop()
        guard case .finished(let take, nil) = session.phase else { return XCTFail("\(session.phase)") }
        XCTAssertEqual(store.load(), [take])
        XCTAssertEqual(try XCTUnwrap(take.duration), sungFor, accuracy: 0.5, "as long as the singing, at ten times the speed")
        let audio = try AudioImporter.read(store.audioURL(of: take))
        XCTAssertEqual(audio.duration, try XCTUnwrap(take.duration), accuracy: 0.01)
        for (heard, sung) in zip(audio.channels[0], microphone.voice.channels[0]) { XCTAssertEqual(heard, sung, accuracy: 1e-5) }
    }

    /// The system can end a recorder by force. Its file then says that it holds nothing, which is not true.
    func testARecorderThatBreaksOffLosesNothing() async throws {
        let microphone = DemoMicrophone()
        microphone.speed = 10
        microphone.breaksAfter = 2
        let session = RecordingSession(store: store, microphone: microphone)
        await session.start()
        for _ in 0..<40 where session.phase == .recording { try await Task.sleep(for: .milliseconds(25)) }
        guard case .finished(let take, let reason) = session.phase else { return XCTFail("\(session.phase)") }
        XCTAssertEqual(reason, .interrupted)
        XCTAssertEqual(try XCTUnwrap(take.duration), 2, accuracy: 0.01)
        XCTAssertEqual(try AudioImporter.read(store.audioURL(of: take)).duration, 2, accuracy: 0.01)
    }

    func testRecordingPausesThePlayer() async throws {
        let player = TakePlayer(engine: try offlineEngine())
        player.load(Mixer(lead: tone), MixControls([.lead]))
        player.play()
        XCTAssertTrue(player.isPlaying)
        let session = RecordingSession(store: store, microphone: DemoMicrophone())
        await session.start()
        XCTAssertFalse(player.isPlaying, "or it would sing into the new take")
        session.stop()
    }

    private func offlineEngine(_ rate: Double = 44_100) throws -> AVAudioEngine {
        let engine = AVAudioEngine()
        let format = try XCTUnwrap(AVAudioFormat(standardFormatWithSampleRate: rate, channels: 2))
        try engine.enableManualRenderingMode(.offline, format: format, maximumFrameCount: 4_096)
        return engine
    }

    /// A take opens, and can be edited and read, without the audio service of the system.
    func testOnlyPlayingAsksForTheAudioService() throws {
        let player = TakePlayer(engine: try offlineEngine())
        for rate in [44_100.0, 48_000] {
            player.load(Mixer(lead: AudioSamples(sampleRate: rate, channels: [[Float](repeating: 0.1, count: 9_000)])), MixControls([.lead]))
            player.seek(to: 0.1)
        }
        XCTAssertFalse(player.isConnected)
        XCTAssertEqual(player.position, 0.1, accuracy: 1e-9)
        XCTAssertEqual(player.duration, 9_000 / 48_000, accuracy: 1e-9)
        player.play()
        XCTAssertTrue(player.isConnected); XCTAssertTrue(player.isPlaying)
        player.pause()
    }

    func testACallKeepsWhatWasSung() async throws {
        let microphone = DemoMicrophone()
        microphone.speed = 10
        let session = RecordingSession(store: store, microphone: microphone)
        await session.start()
        try await Task.sleep(for: .milliseconds(300))
        NotificationCenter.default.post(name: AVAudioSession.interruptionNotification, object: nil,
                                        userInfo: [AVAudioSessionInterruptionTypeKey: AVAudioSession.InterruptionType.began.rawValue])
        try await Task.sleep(for: .milliseconds(100))
        guard case .finished(let take, let reason) = session.phase else { return XCTFail("\(session.phase)") }
        XCTAssertEqual(reason, .interrupted)
        XCTAssertGreaterThan(try XCTUnwrap(take.duration), 1)
        XCTAssertEqual(store.load().count, 1)
    }

    func testRecordingStopsAtTheLongestTake() async throws {
        let microphone = DemoMicrophone()
        microphone.speed = 20
        let session = RecordingSession(store: store, microphone: microphone, longest: 2)
        await session.start()
        try await Task.sleep(for: .milliseconds(500))
        guard case .finished(_, let reason) = session.phase else { return XCTFail("\(session.phase)") }
        XCTAssertEqual(reason, .fullLength)
    }

    func testARefusedMicrophoneAddsNothing() async {
        let microphone = DemoMicrophone()
        microphone.allowsAccess = false
        let session = RecordingSession(store: store, microphone: microphone)
        await session.start()
        XCTAssertEqual(session.phase, .refused)
        XCTAssertTrue(store.load().isEmpty)
    }

    // MARK: Import

    /// Two seconds of 440 Hz.
    private var tone: AudioSamples {
        let turn = 2 * Double.pi * 440 / 44_100
        let samples = (0..<88_200).map { (n: Int) -> Float in 0.5 * Float(sin(turn * Double(n))) }
        return AudioSamples(sampleRate: 44_100, channels: [samples])
    }

    private func writeM4A(_ audio: AudioSamples, to url: URL) throws {
        let format = try XCTUnwrap(AVAudioFormat(standardFormatWithSampleRate: audio.sampleRate, channels: 1))
        let file = try AVAudioFile(forWriting: url, settings: [AVFormatIDKey: kAudioFormatMPEG4AAC, AVSampleRateKey: audio.sampleRate,
                                                               AVNumberOfChannelsKey: 1, AVEncoderBitRateKey: 128_000])
        let block = try XCTUnwrap(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(audio.frameCount)))
        block.frameLength = block.frameCapacity
        audio.channels[0].withUnsafeBufferPointer { block.floatChannelData![0].update(from: $0.baseAddress!, count: audio.frameCount) }
        try file.write(from: block)
    }

    /// A video of ten grey pictures with the sound of an M4A file.
    private func writeVideo(from m4a: URL, to url: URL) async throws {
        let silent = folder.appendingPathComponent("pictures.mp4")
        let writer = try AVAssetWriter(outputURL: silent, fileType: .mp4)
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: [AVVideoCodecKey: AVVideoCodecType.h264, AVVideoWidthKey: 64, AVVideoHeightKey: 64])
        let pictures = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: nil)
        writer.add(input)
        XCTAssertTrue(writer.startWriting())
        writer.startSession(atSourceTime: .zero)
        var picture: CVPixelBuffer?
        CVPixelBufferCreate(nil, 64, 64, kCVPixelFormatType_32BGRA, nil, &picture)
        for k in 0..<10 {
            while !input.isReadyForMoreMediaData { try await Task.sleep(for: .milliseconds(5)) }
            XCTAssertTrue(pictures.append(try XCTUnwrap(picture), withPresentationTime: CMTime(value: Int64(k), timescale: 5)))
        }
        input.markAsFinished()
        writer.endSession(atSourceTime: CMTime(value: 10, timescale: 5))
        await writer.finishWriting()

        let both = AVMutableComposition()
        for (file, type) in [(silent, AVMediaType.video), (m4a, .audio)] {
            let asset = AVURLAsset(url: file)
            let tracks = try await asset.loadTracks(withMediaType: type)
            let track = try XCTUnwrap(tracks.first)
            let range = try await track.load(.timeRange)
            try both.addMutableTrack(withMediaType: type, preferredTrackID: kCMPersistentTrackID_Invalid)?.insertTimeRange(range, of: track, at: .zero)
        }
        let export = try XCTUnwrap(AVAssetExportSession(asset: both, presetName: AVAssetExportPresetPassthrough))
        export.outputURL = url
        export.outputFileType = .mp4
        await export.export()
        XCTAssertEqual(export.status, .completed, "\(String(describing: export.error))")
    }

    private func pitch(_ audio: AudioSamples) -> Double {
        let x = audio.mono(), middle = x[(x.count / 4)..<(x.count * 3 / 4)]
        let crossings = zip(middle, middle.dropFirst()).filter { $0 < 0 && $1 >= 0 }.count
        return Double(crossings) / (Double(middle.count) / audio.sampleRate)
    }

    func testSoundIsImportedFromAudioAndVideo() async throws {
        let wav = folder.appendingPathComponent("My idea.wav"), m4a = folder.appendingPathComponent("My idea.m4a"),
            movie = folder.appendingPathComponent("My idea.mp4")
        try WAVFile.write(tone, to: wav)
        try writeM4A(tone, to: m4a)
        try await writeVideo(from: m4a, to: movie)
        for url in [wav, m4a, movie] {
            let take = try await AudioImporter.importFile(url, into: store)
            XCTAssertEqual(take.name, "My idea")
            XCTAssertEqual(take.origin, .imported)
            XCTAssertEqual(try XCTUnwrap(take.duration), 2, accuracy: 0.1, url.lastPathComponent)
            let audio = try AudioImporter.read(store.audioURL(of: take))
            XCTAssertEqual(pitch(audio), 440, accuracy: 3, url.lastPathComponent)
            XCTAssertTrue(FileManager.default.fileExists(atPath: url.path), "the original is left alone")
        }
        let takes = store.load()
        XCTAssertEqual(takes.count, 3)
        XCTAssertEqual(Set(takes.map { URL(fileURLWithPath: $0.audioPath).pathExtension }), ["wav", "m4a"], "no pictures are kept from a video")
    }

    func testTwoFilesOpenedTogetherAreBothImported() async throws {
        let a = folder.appendingPathComponent("a.wav"), b = folder.appendingPathComponent("b.wav")
        for url in [a, b] { try WAVFile.write(tone, to: url) }
        let library = TakeLibrary(store: store)
        async let first: Void = library.importFile(a)
        async let second: Void = library.importFile(b)
        _ = await (first, second)
        XCTAssertEqual(Set(library.takes.map(\.name)), ["a", "b"])
        XCTAssertFalse(library.isImporting)
    }

    func testAFileWithoutSoundAddsNothing() async throws {
        let fake = folder.appendingPathComponent("notes.m4a")
        try Data("These are only words.".utf8).write(to: fake)
        let library = TakeLibrary(store: store)
        await library.importFile(fake)
        XCTAssertEqual(library.problem, .noSound)
        XCTAssertTrue(library.takes.isEmpty)
        XCTAssertTrue(store.load().isEmpty)
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: store.root.appendingPathComponent("Takes").path), [])
    }

    func testAChosenFileIsMovedAndDiscardedAfterwards() async throws {
        let library = TakeLibrary(store: store), handed = folder.appendingPathComponent("My idea.wav")
        try WAVFile.write(tone, to: handed)
        let copy = LocalCopy.adopt(handed)
        XCTAssertFalse(FileManager.default.fileExists(atPath: handed.path), "the system's copy is moved, not doubled")
        await library.importFile(copy)
        XCTAssertEqual(library.takes.map(\.name), ["My idea"], "the take is named after the file")
        LocalCopy.discard(copy)
        XCTAssertFalse(FileManager.default.fileExists(atPath: copy.deletingLastPathComponent().path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: folder.path))
    }

    func testACopyThatAnotherAppSentDoesNotStay() async throws {
        let inbox = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("Inbox", isDirectory: true)
        try? FileManager.default.createDirectory(at: inbox, withIntermediateDirectories: true)
        let sent = inbox.appendingPathComponent("sent-\(UUID().uuidString).wav")
        try WAVFile.write(tone, to: sent)
        let library = TakeLibrary(store: store)
        await library.importFile(sent)
        XCTAssertEqual(library.takes.count, 1)
        XCTAssertFalse(FileManager.default.fileExists(atPath: sent.path))
        // What could not be used is all that the singer has here.
        try Data("These are only words.".utf8).write(to: sent)
        defer { try? FileManager.default.removeItem(at: sent) }
        await library.importFile(sent)
        XCTAssertEqual(library.problem, .noSound)
        XCTAssertTrue(FileManager.default.fileExists(atPath: sent.path))
    }

    func testACopyThatACutOffImportLeftIsCleared() throws {
        let handed = folder.appendingPathComponent("My idea.wav")
        try WAVFile.write(tone, to: handed)
        let copy = LocalCopy.adopt(handed)
        XCTAssertTrue(FileManager.default.fileExists(atPath: copy.path))
        LocalCopy.removeAll()
        XCTAssertFalse(FileManager.default.fileExists(atPath: copy.path))
    }

    func testAFullDeviceIsExplained() {
        let message = Problem.notImported(CocoaError(.fileWriteOutOfSpace)).message
        XCTAssertTrue(message.hasPrefix(Problem.notCopied.message), message)
        XCTAssertGreaterThan(message.count, Problem.notCopied.message.count + 1, "with the reason of the system")
    }

    /// The system may close the window before it hands over the file. Then the choice must not be lost.
    func testAChosenFileIsUsedOnceInEitherOrder() {
        let file = folder.appendingPathComponent("My idea.wav")
        var handover = Handover()
        handover.open()
        XCTAssertNil(handover.choose(file), "the window is still there")
        XCTAssertEqual(handover.close(), file)
        handover.open()
        XCTAssertNil(handover.close())
        XCTAssertEqual(handover.choose(file), file, "the file came after the end of the window")
        handover.open()
        XCTAssertNil(handover.close(), "nothing chosen, and nothing left from before")
    }

    func testLyricsAndMIDIThatCannotBeOpenedAreExplained() throws {
        let songs = SongLibrary(root: folder), gone = folder.appendingPathComponent("gone.lrc")
        songs.readWords(gone, for: UUID())
        XCTAssertTrue(try XCTUnwrap(songs.problem?.message).hasPrefix("The file could not be opened. "))
        let library = TakeLibrary(store: store), new = try store.prepare(name: "Song", origin: .recorded, fileExtension: "wav")
        try WAVFile.write(tone, to: new.audio)
        library.add(new.take)
        library.addMIDI(from: gone, to: new.take.id)
        XCTAssertTrue(try XCTUnwrap(library.problem?.message).hasPrefix("The file could not be opened. "))
    }

    /// The app's bundle lies outside the folders that belong to it, as the files of another app do.
    func testAFileOutsideTheAppIsCopiedAndLeftAlone() throws {
        let system = try XCTUnwrap(Bundle.main.url(forResource: "Info", withExtension: "plist"))
        let file = try LocalCopy(of: system)
        XCTAssertNotEqual(file.url, system)
        XCTAssertEqual(try Data(contentsOf: file.url), try Data(contentsOf: system))
        file.remove()
        XCTAssertFalse(FileManager.default.fileExists(atPath: file.url.path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: system.path))
    }

    func testAFileThatCannotBeOpenedIsExplained() async throws {
        let library = TakeLibrary(store: store)
        for gone in [folder.appendingPathComponent("gone.wav"), URL(fileURLWithPath: "/nowhere/gone.wav")] {
            library.problem = nil
            await library.importFile(gone)
            let message = try XCTUnwrap(library.problem?.message)
            XCTAssertTrue(message.hasPrefix("The file could not be opened. "), message)
            XCTAssertGreaterThan(message.count, "The file could not be opened. ".count, "the reason of the system is there")
        }
        XCTAssertTrue(library.takes.isEmpty)
    }

    func testATooLongFileIsRefused() async throws {
        let wav = folder.appendingPathComponent("long.wav")
        try WAVFile.write(tone, to: wav)
        do {
            _ = try await AudioImporter.importFile(wav, into: store, longest: 1)
            XCTFail("a two-second file must not pass a one-second limit")
        } catch { XCTAssertEqual(error as? AudioImporter.Failure, .tooLong) }
        XCTAssertTrue(store.load().isEmpty)
    }

    // MARK: Library

    func testTheLibraryRenamesDeletesAndMeasures() async throws {
        let wav = folder.appendingPathComponent("a.wav")
        try WAVFile.write(tone, to: wav)
        try FileManager.default.copyItem(at: wav, to: store.root.appendingPathComponent("Vocal-20260904-025901.wav"))
        let library = TakeLibrary(store: store)
        await library.importFile(wav)
        XCTAssertEqual(library.takes.count, 2)
        XCTAssertEqual(library.selected?.name, "a")
        for _ in 0..<50 where library.takes.contains(where: { $0.duration == nil }) { try await Task.sleep(for: .milliseconds(50)) }
        XCTAssertEqual(try XCTUnwrap(library.takes.last?.duration), 2, accuracy: 0.01, "the length of an earlier recording is read")

        let imported = try XCTUnwrap(library.selected)
        library.rename(imported, to: "  Chorus ")
        library.rename(imported, to: "   ")
        XCTAssertEqual(TakeLibrary(store: store).takes.map(\.name), ["Chorus", "Earlier recording"])
        library.delete(imported)
        XCTAssertNil(library.selection)
        XCTAssertEqual(TakeLibrary(store: store).takes.map(\.name), ["Earlier recording"])
    }

    // MARK: Play

    func testPlayingStartsAtThePlayheadAndStopsAtTheEnd() async throws {
        let rate = 44_100.0
        // The sample value tells its own time: 0 at the start, 0.8 at two seconds. Quiet enough for the limiter to rest.
        let samples = (0..<88_200).map { (n: Int) -> Float in 0.8 * Float(n) / 88_200 }
        let ramp = AudioSamples(sampleRate: rate, channels: [samples])
        let engine = try offlineEngine()
        let player = TakePlayer(engine: engine)
        player.load(Mixer(lead: ramp), MixControls([Strip(level: 1)]))
        XCTAssertEqual(player.duration, 2, accuracy: 1e-6)
        player.seek(to: 1)
        player.play()
        XCTAssertTrue(player.isPlaying)
        let block = try XCTUnwrap(AVAudioPCMBuffer(pcmFormat: engine.manualRenderingFormat, frameCapacity: 4_096))
        var heard: [Float] = []
        while heard.count < 60_000 {
            XCTAssertEqual(try engine.renderOffline(4_096, to: block), .success)
            heard += UnsafeBufferPointer(start: block.floatChannelData![0], count: Int(block.frameLength))
        }
        XCTAssertEqual(heard[1_000], 0.8 * Float(44_100 + 1_000) / 88_200, accuracy: 0.002, "one second in, plus a thousand samples")
        XCTAssertEqual(heard[44_100...].map(abs).max()!, 0, accuracy: 1e-6, "silent after the end")
        for _ in 0..<40 where player.isPlaying { try await Task.sleep(for: .milliseconds(25)) }
        XCTAssertFalse(player.isPlaying)
        XCTAssertEqual(player.position, 2, accuracy: 1e-6)
    }
}
