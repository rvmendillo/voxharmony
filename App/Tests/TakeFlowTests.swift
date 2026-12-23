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
        session.stop()
        guard case .finished(let take, nil) = session.phase else { return XCTFail("\(session.phase)") }
        XCTAssertEqual(store.load(), [take])
        let audio = try AudioImporter.read(store.audioURL(of: take))
        XCTAssertEqual(audio.duration, try XCTUnwrap(take.duration), accuracy: 0.01)
        XCTAssertGreaterThan(audio.rms, 0.05, "the take holds the sung sound")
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

    /// A movie file whose only track is the sound of an M4A file.
    private func writeMovie(from m4a: URL, to url: URL) async throws {
        let source = AVURLAsset(url: m4a)
        let export = try XCTUnwrap(AVAssetExportSession(asset: source, presetName: AVAssetExportPresetPassthrough))
        export.outputURL = url
        export.outputFileType = .mov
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
            movie = folder.appendingPathComponent("My idea.mov")
        try WAVFile.write(tone, to: wav)
        try writeM4A(tone, to: m4a)
        try await writeMovie(from: m4a, to: movie)
        for url in [wav, m4a, movie] {
            let take = try await AudioImporter.importFile(url, into: store)
            XCTAssertEqual(take.name, "My idea")
            XCTAssertEqual(take.origin, .imported)
            XCTAssertEqual(try XCTUnwrap(take.duration), 2, accuracy: 0.1, url.lastPathComponent)
            let audio = try AudioImporter.read(store.audioURL(of: take))
            XCTAssertEqual(pitch(audio), 440, accuracy: 3, url.lastPathComponent)
            XCTAssertTrue(FileManager.default.fileExists(atPath: url.path), "the original is left alone")
        }
        XCTAssertEqual(store.load().count, 3)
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
        // The sample value tells its own time: 0 at the start, 1 at two seconds.
        let samples = (0..<88_200).map { (n: Int) -> Float in Float(n) / 88_200 }
        let ramp = AudioSamples(sampleRate: rate, channels: [samples])
        let engine = AVAudioEngine()
        let format = try XCTUnwrap(AVAudioFormat(standardFormatWithSampleRate: rate, channels: 2))
        try engine.enableManualRenderingMode(.offline, format: format, maximumFrameCount: 4_096)
        let player = TakePlayer(engine: engine)
        player.load(RecordedSound(ramp))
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
        XCTAssertEqual(heard[1_000], Float(44_100 + 1_000) / 88_200, accuracy: 0.002, "one second in, plus a thousand samples")
        XCTAssertEqual(heard[44_100...].map(abs).max()!, 0, accuracy: 1e-6, "silent after the end")
        for _ in 0..<40 where player.isPlaying { try await Task.sleep(for: .milliseconds(25)) }
        XCTAssertFalse(player.isPlaying)
        XCTAssertEqual(player.position, 2, accuracy: 1e-6)
    }
}
