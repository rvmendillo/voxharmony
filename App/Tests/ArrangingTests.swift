import AVFoundation
import XCTest
import VoxCore
import VoxDemo
@testable import VoxHarmony

/// Harmony voices in the open take, and what leaves the app.
@MainActor
final class ArrangingTests: XCTestCase {
    private var folder: URL!
    private var library: TakeLibrary!

    override func setUp() async throws {
        folder = FileManager.default.temporaryDirectory.appendingPathComponent("arranging-\(UUID().uuidString)", isDirectory: true)
        library = TakeLibrary(store: try TakeStore(root: folder.appendingPathComponent("VoxHarmony", isDirectory: true)))
    }

    override func tearDown() async throws { try? FileManager.default.removeItem(at: folder) }

    private func open(_ sound: AudioSamples = DemoTakes.solo()) async throws -> (StudioModel, Take) {
        var (take, audio) = try library.store.prepare(name: "Take", origin: .recorded, fileExtension: "wav")
        try WAVFile.write(sound, to: audio)
        take.duration = sound.duration
        try library.store.save(take)
        library.add(take)
        let model = StudioModel()
        await model.open(take, in: library)
        return (model, take)
    }

    private func waitForVoices(_ model: StudioModel) async throws {
        for _ in 0..<400 where model.isSinging { try await Task.sleep(for: .milliseconds(50)) }
        XCTAssertFalse(model.isSinging)
    }

    private func planned(_ take: Take, _ model: StudioModel) throws -> [[PlannedNote]] {
        let analysis = try XCTUnwrap(model.analysis)
        return Arrangement(take, analysis, chords: model.chords.chords(take.chordChoice), beats: model.beats(take))?.plan ?? []
    }

    func testAnOpenedTakeHasItsVoices() async throws {
        let (model, take) = try await open()
        XCTAssertTrue(model.isSinging, "the lead can be played while the voices are made")
        XCTAssertGreaterThan(model.player.duration, 18)
        try await waitForVoices(model)
        XCTAssertEqual(model.voices, try planned(take, model))
        XCTAssertEqual(model.voices.count, 2)
        let mixer = try XCTUnwrap(model.mixer)
        XCTAssertGreaterThan(mixer.stem(1, model.controls).rms, 0.01)
        XCTAssertGreaterThan(mixer.stem(2, model.controls).rms, 0.01)
    }

    /// Names, sound and balance belong together at every moment, so an export can never mix them up.
    func testAnExportWhileVoicesAreMadeIsWhatIsHeard() async throws {
        var (model, take) = try await open()
        XCTAssertTrue(model.isSinging)
        XCTAssertTrue(model.soundingStyle.voices.isEmpty)
        let names = ["You"] + take.style.voices.map(\.name)
        let files = try Exporter.export(.stems, try XCTUnwrap(model.mixer), model.controls, names: names, title: "Early", to: folder)
        XCTAssertEqual(files.map(\.lastPathComponent), ["Early - You.wav"])
        // Even with controls for voices that are not there yet.
        let more = try Exporter.export(.stems, try XCTUnwrap(model.mixer), take.controls, names: names, title: "Odd", to: folder)
        XCTAssertEqual(more.count, 1)
        try await waitForVoices(model)
        let first = model.soundingStyle
        XCTAssertEqual(first.id, take.style.id)
        take.styleID = "pop-solfege"
        model.update(take)
        XCTAssertTrue(model.isSinging)
        XCTAssertEqual(model.soundingStyle.id, first.id, "until the new voices are ready")
        // Back before they are ready: nothing has to be sung.
        take.styleID = first.id
        model.update(take)
        XCTAssertFalse(model.isSinging)
        XCTAssertEqual(model.voices, try planned(take, model))
    }

    /// E03-REQ-13: the balance is heard at once, also while new voices are on their way.
    func testAMuteCountsWhileVoicesAreMade() async throws {
        var (model, take) = try await open()
        try await waitForVoices(model)
        take.looseness = 1
        model.update(take)
        XCTAssertTrue(model.isSinging)
        take.strips[1].isMuted = true
        model.update(take)
        XCTAssertFalse(model.controls.isAudible(1)); XCTAssertTrue(model.controls.isAudible(2))
        model.close()
        XCTAssertFalse(model.isSinging)
        // The screen can come back, for example from under the recorder.
        await model.open(take, in: library)
        XCTAssertTrue(model.isSinging)
        try await waitForVoices(model)
        XCTAssertEqual(model.voices, try planned(take, model))
    }

    func testGoingBackToAStyleNeedsNoNewVoices() async throws {
        var (model, take) = try await open()
        try await waitForVoices(model)
        let mixer = try XCTUnwrap(model.mixer), first = take.style.id
        take.styleID = "pop-solfege"
        model.update(take)
        try await waitForVoices(model)
        take.styleID = first
        model.update(take)
        XCTAssertFalse(model.isSinging)
        XCTAssertTrue(model.mixer === mixer)
    }

    /// E05-REQ-11 and 15.
    func testAnAcapellaGroupWithBeatboxAndAdLib() async throws {
        var (model, take) = try await open()
        take.styleID = "full-acapella"; take.beatbox = "easy-pop"; take.rollAdLib()
        model.update(take)
        XCTAssertFalse(model.controls.isAudible(1), "nothing of it sounds yet")
        try await waitForVoices(model)
        XCTAssertEqual(model.soundingStyle.voices.map(\.name), ["High", "Middle", "Low", "Bass", "Ad-lib", "Beatbox"])
        let mixer = try XCTUnwrap(model.mixer)
        XCTAssertEqual(mixer.channelCount, 7)
        for channel in 1...6 { XCTAssertGreaterThan(mixer.stem(channel, model.controls).rms, 0.002, "\(channel)") }
        let line = model.voices[4]
        take.rollAdLib()
        model.update(take)
        try await waitForVoices(model)
        XCTAssertNotEqual(model.voices[4], line)
        // Without the ad-lib the beatbox keeps its own balance, also while the old voices still sound.
        take.strips[6].isMuted = true
        take.adLibSeed = nil
        model.update(take)
        XCTAssertTrue(model.isSinging)
        XCTAssertFalse(model.controls.isAudible(6)); XCTAssertTrue(model.controls.isAudible(5))
        try await waitForVoices(model)
        XCTAssertFalse(model.controls.isAudible(5)); XCTAssertTrue(model.controls.isAudible(4))
    }

    func testAStereoTakeKeepsItsSides() async throws {
        let sound = DemoTakes.solo(), one = sound.channels[0]
        let (model, _) = try await open(AudioSamples(sampleRate: sound.sampleRate, channels: [one, one.map { $0 * 0.5 }]))
        try await waitForVoices(model)
        let lead = try XCTUnwrap(model.mixer).stem(0, model.controls)
        XCTAssertGreaterThan(AudioSamples(sampleRate: 1, channels: [lead.channels[0]]).rms, 1.8 * AudioSamples(sampleRate: 1, channels: [lead.channels[1]]).rms)
        XCTAssertGreaterThan(try XCTUnwrap(model.mixer).stem(1, model.controls).rms, 0.01)
    }

    func testTheLastChoiceWins() async throws {
        var (model, take) = try await open()
        for id in ["pentatonic", "pop-solfege", "pentatonic", "pop-solfege"] {
            take.styleID = id
            model.update(take)
        }
        take.chosenKey = Key(tonic: 7, mode: .major)
        model.update(take)
        try await waitForVoices(model)
        XCTAssertEqual(model.voices, try planned(take, model))
        take.styleID = Style.solo.id
        model.update(take)
        XCTAssertTrue(model.voices.isEmpty)
        XCTAssertFalse(model.isSinging)
        XCTAssertFalse(model.controls.isAudible(1))
    }

    func testTheBalanceNeedsNoNewVoices() async throws {
        var (model, take) = try await open()
        try await waitForVoices(model)
        let mixer = try XCTUnwrap(model.mixer)
        take.strips[1].isMuted = true
        model.update(take)
        XCTAssertFalse(model.isSinging)
        XCTAssertTrue(model.mixer === mixer)
        XCTAssertFalse(model.controls.isAudible(1)); XCTAssertTrue(model.controls.isAudible(2))
        take.looseness = 1
        model.update(take)
        XCTAssertTrue(model.isSinging, "looser voices have to be sung again")
        try await waitForVoices(model)
        XCTAssertFalse(model.mixer === mixer)
    }

    /// OKR-7 and E03-REQ-12: from the end of a take to its first harmony.
    func testTheFirstHarmonyComesSoon() async throws {
        let song = DemoTakes.solo().channels[0]
        let minute = AudioSamples(sampleRate: 44_100, channels: [Array((song + song + song + song).prefix(60 * 44_100))])
        // 16 paces for listening and 18 for two voices. A phone needs less than 0.1 s for a pace.
        let paces = try await Machine.paces("OKR-7: the first harmony of a 60 s take") {
            let (model, _) = try await open(minute)
            try await waitForVoices(model)
            XCTAssertEqual(model.voices.count, 2)
        }
        XCTAssertLessThan(paces, 100)
    }

    // MARK: Export (E03-REQ-14 to 18)

    private func tone(_ hz: Double, _ level: Float) -> [Float] {
        let turn = 2 * Double.pi * hz / 44_100
        return (0..<88_200).map { (n: Int) -> Float in level * Float(sin(turn * Double(n))) }
    }

    private var mixer: Mixer { Mixer(lead: AudioSamples(sampleRate: 44_100, channels: [tone(220, 0.4)]), voices: [tone(330, 0.4), tone(440, 0.4)]) }

    func testAnExportedWAVIsWhatThePreviewPlays() throws {
        let controls = MixControls([.lead, Strip(level: 1.2, pan: 0.5), Strip(level: 1.3, pan: -0.5)])
        let url = try XCTUnwrap(Exporter.export(.wav, mixer, controls, names: ["You", "High", "Low"], title: "My / take?", to: folder).first)
        XCTAssertEqual(url.lastPathComponent, "My-take.wav")
        let file = try AudioImporter.read(url)
        var left: [Float] = [], right: [Float] = []
        mixer.render(controls, blockSize: 512) { left += $0.channels[0]; right += $0.channels[1] }
        XCTAssertEqual(file.frameCount, 88_200)
        XCTAssertLessThan(zip(file.channels[0], left).map { abs($0 - $1) }.max()!, 1e-6)
        XCTAssertLessThan(zip(file.channels[1], right).map { abs($0 - $1) }.max()!, 1e-6)
        XCTAssertLessThanOrEqual(file.peak, 0.891_26)
    }

    func testAnExportedM4AOpensAgain() throws {
        let url = try XCTUnwrap(Exporter.export(.m4a, mixer, MixControls([.lead, Strip(level: 0), Strip(level: 0)]), names: ["You"], title: "Take", to: folder).first)
        let file = try AudioImporter.read(url)
        XCTAssertEqual(file.duration, 2, accuracy: 0.05)
        let middle = file.channels[0][20_000..<60_000]
        let crossings = zip(middle, middle.dropFirst()).filter { $0 < 0 && $1 >= 0 }.count
        XCTAssertEqual(Double(crossings) * 44_100 / 40_000, 220, accuracy: 2)
        let high = Mixer(lead: AudioSamples(sampleRate: 48_000, channels: [tone(220, 0.4)]))
        let other = try XCTUnwrap(Exporter.export(.m4a, high, MixControls([.lead]), names: ["You"], title: "Other rate", to: folder).first)
        XCTAssertEqual(try AudioImporter.read(other).duration, 88_200 / 48_000, accuracy: 0.05)
    }

    func testStemsAreOneFileForEachVoiceThatSounds() throws {
        let strips = [Strip.lead, Strip(level: 0.5, pan: 0.3), Strip(level: 0.5, isMuted: true)], controls = MixControls(strips)
        let urls = try Exporter.export(.stems, mixer, controls, names: ["You", "High", "Low"], title: "Take", to: folder)
        XCTAssertEqual(urls.map(\.lastPathComponent), ["Take - You.wav", "Take - High.wav"])
        let files = try urls.map { try AudioImporter.read($0) }
        XCTAssertTrue(files.allSatisfy { $0.frameCount == 88_200 && $0.channelCount == 2 })
        let high = mixer.stem(1, controls)
        XCTAssertLessThan(zip(files[1].channels[1], high.channels[1]).map { abs($0 - $1) }.max()!, 1e-6)
    }

    /// E03-REQ-16: louder than full scale is not cut off, so the stems still add up.
    func testALoudStemIsNotCutOff() throws {
        let loud = Mixer(lead: AudioSamples(sampleRate: 44_100, channels: [tone(220, 0.9)])), controls = MixControls([Strip(level: 1.5)])
        let url = try XCTUnwrap(Exporter.export(.stems, loud, controls, names: ["You"], title: "Loud", to: folder).first)
        XCTAssertEqual(try AudioImporter.read(url).peak, 1.35, accuracy: 0.001)
    }

    func testACancelledExportLeavesNothingBehind() {
        let stop = StopSign()
        stop.raise()
        for kind in [Exporter.Kind.m4a, .wav, .stems] {
            XCTAssertThrowsError(try Exporter.export(kind, mixer, MixControls([.lead, .lead]), names: ["You", "High"], title: "Take", to: folder, stop: stop)) { XCTAssertTrue($0 is Exporter.Cancelled) }
        }
        XCTAssertEqual((try? FileManager.default.contentsOfDirectory(atPath: folder.path))?.filter { $0.hasPrefix("Take") }, [])
        XCTAssertTrue(Exporter.isFull(CocoaError(.fileWriteOutOfSpace))); XCTAssertFalse(Exporter.isFull(CocoaError(.fileNoSuchFile)))
    }

    /// E08: every file with notes is written and can be read.
    func testNotesLeaveTheApp() async throws {
        let (model, take) = try await open()
        try await waitForVoices(model)
        XCTAssertNotNil(UIFont(name: "Bravura", size: 20), "the music font is in the app")
        let score = try XCTUnwrap(model.score(take)), mixer = try XCTUnwrap(model.mixer)
        XCTAssertEqual(score.parts.count, 3); XCTAssertEqual(score.parts[0].notes.count, Song.mary.notes.count)
        let notes = Exporter.Notes(score: score, song: model.frame(take), tracks: [], strips: take.strips), names = ["You", "High", "Low"]
        func export(_ kind: Exporter.Kind) throws -> URL { try XCTUnwrap(Exporter.export(kind, mixer, model.controls, names: names, notes: notes, title: "Song", to: folder).first) }
        let pdf = try export(.pdf)
        XCTAssertGreaterThanOrEqual(try XCTUnwrap(CGPDFDocument(pdf as CFURL)).numberOfPages, 1)
        let picture = XCTAttachment(image: try XCTUnwrap(drawn(pdf)))
        picture.name = "iphone-score-pdf"; picture.lifetime = .keepAlways
        add(picture)
        XCTAssertEqual(try MIDIFile(Data(contentsOf: export(.midi))).parts.count, 3)
        XCTAssertTrue(XMLParser(data: try Data(contentsOf: export(.musicxml))).parse())
        let project = try Data(contentsOf: export(.dawproject))
        XCTAssertEqual(Array(project.prefix(2)), Array("PK".utf8)); XCTAssertGreaterThan(project.count, 3 * 4 * mixer.frameCount)
        XCTAssertFalse(FileManager.default.fileExists(atPath: folder.appendingPathComponent("part.wav").path))
        // The stamped stems still open.
        for url in try Exporter.export(.stems, mixer, model.controls, names: names, title: "Song", to: folder) { XCTAssertEqual(try AudioImporter.read(url).frameCount, mixer.frameCount) }
    }

    private func drawn(_ pdf: URL) -> UIImage? {
        guard let page = CGPDFDocument(pdf as CFURL)?.page(at: 1) else { return nil }
        let box = page.getBoxRect(.mediaBox)
        return UIGraphicsImageRenderer(size: box.size).image { context in
            UIColor.white.setFill(); context.fill(box)
            context.cgContext.translateBy(x: 0, y: box.height); context.cgContext.scaleBy(x: 1, y: -1)
            context.cgContext.drawPDFPage(page)
        }
    }

    func testAFailedExportLeavesNothingBehind() throws {
        // A folder sits where the second file should go, so the first one is written and the second fails.
        try FileManager.default.createDirectory(at: folder.appendingPathComponent("Take - High.wav", isDirectory: true).appendingPathComponent("x"), withIntermediateDirectories: true)
        let controls = MixControls([.lead, .lead, .lead])
        XCTAssertThrowsError(try Exporter.export(.stems, mixer, controls, names: ["You", "High", "Low"], title: "Take", to: folder))
        XCTAssertFalse(FileManager.default.fileExists(atPath: folder.appendingPathComponent("Take - You.wav").path))
        let missing = folder.appendingPathComponent("no such folder", isDirectory: true)
        XCTAssertThrowsError(try Exporter.export(.wav, mixer, controls, names: ["You"], title: "Take", to: missing))
        XCTAssertFalse(FileManager.default.fileExists(atPath: missing.path))
    }
}
