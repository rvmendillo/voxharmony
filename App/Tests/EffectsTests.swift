import XCTest
import VoxCore
import VoxDemo
@testable import VoxHarmony

/// Tune and effects in the open take.
@MainActor
final class EffectsTests: XCTestCase {
    private var folder: URL!
    private var library: TakeLibrary!

    override func setUp() async throws {
        folder = FileManager.default.temporaryDirectory.appendingPathComponent("effects-\(UUID().uuidString)", isDirectory: true)
        library = TakeLibrary(store: try TakeStore(root: folder.appendingPathComponent("VoxHarmony", isDirectory: true)))
    }

    override func tearDown() async throws { try? FileManager.default.removeItem(at: folder) }

    /// Seven notes of the demo song, sung 40 cents too low.
    private static let flat: AudioSamples = {
        var voice = SyntheticVoice()
        voice.tuningCents = -40
        return voice.sing(Array(Song.mary.sung().prefix(7))).audio
    }()

    private func addTake() throws -> Take {
        var (take, audio) = try library.store.prepare(name: "Take", origin: .recorded, fileExtension: "wav")
        try WAVFile.write(EffectsTests.flat, to: audio)
        take.duration = EffectsTests.flat.duration
        try library.store.save(take)
        library.add(take)
        return take
    }

    private func open(_ take: Take) async throws -> StudioModel {
        let model = StudioModel()
        await model.open(take, in: library)
        try await waitForVoices(model)
        return model
    }

    private func waitForVoices(_ model: StudioModel) async throws {
        for _ in 0..<400 where model.isSinging { try await Task.sleep(for: .milliseconds(50)) }
        XCTAssertFalse(model.isSinging)
    }

    private func mix(_ model: StudioModel) throws -> [Float] {
        let mixer = try XCTUnwrap(model.mixer)
        var out: [Float] = []
        mixer.copy().render(model.controls) { out += $0.channels[0] }
        return out
    }

    func testARoomNeedsNoNewVoicesAndRingsOnInTheExport() async throws {
        var take = try addTake()
        let model = try await open(take), mixer = try XCTUnwrap(model.mixer), plain = try mix(model)
        take.setLeadEffect(EffectChoice(id: "great-hall"))
        take.harmonyEffect = EffectChoice(id: "studio-room", amount: 1)
        model.update(take)
        XCTAssertFalse(model.isSinging)
        XCTAssertTrue(model.mixer === mixer)
        let hall = try mix(model)
        XCTAssertEqual(Double(hall.count - plain.count) / mixer.sampleRate, 2.4, accuracy: 0.01)
        let url = try XCTUnwrap(Exporter.export(.wav, mixer, model.controls, names: ["You"], title: "Hall", to: folder).first)
        let file = try AudioImporter.read(url)
        XCTAssertEqual(file.frameCount, hall.count)
        XCTAssertLessThan(zip(file.channels[0], hall).map { abs($0 - $1) }.max()!, 1e-6)
    }

    /// E07-REQ-01 and 06: the lead reaches the notes of the key, and a voice type changes it again.
    func testTuneSingsTheLeadAgain() async throws {
        var take = try addTake()
        let model = try await open(take), before = try XCTUnwrap(model.mixer).stem(0, model.controls)
        take.tune = .hard
        model.update(take)
        XCTAssertTrue(model.isSinging)
        try await waitForVoices(model)
        let after = try XCTUnwrap(model.mixer).stem(0, model.controls)
        XCTAssertEqual(try distance(before, model), 40, accuracy: 8)
        XCTAssertLessThan(try distance(after, model), 8)
        take.setLeadEffect(EffectChoice(id: "deep-voice"))
        model.update(take)
        XCTAssertTrue(model.isSinging)
        try await waitForVoices(model)
        XCTAssertLessThan(try distance(try XCTUnwrap(model.mixer).stem(0, model.controls), model), 8, "a larger head, the same notes")
        // Tune off and no effect: the recording again.
        take.tune = nil
        take.setLeadEffect(nil)
        model.update(take)
        try await waitForVoices(model)
        XCTAssertEqual(try XCTUnwrap(model.mixer).stem(0, model.controls), before)
    }

    /// Cents between the held notes and the nearest semitone, at the median.
    private func distance(_ sound: AudioSamples, _ model: StudioModel) throws -> Double {
        let trace = PitchTracker.trace(Listener.analysisSound(sound)), notes = try XCTUnwrap(model.analysis).notes
        var all: [Double] = []
        for note in notes {
            for i in trace.index(at: note.start + 0.15)..<max(trace.index(at: note.start + 0.15), trace.index(at: note.end - 0.1)) where trace.isVoiced(i) {
                let midi = Double(trace.midi[i])
                all.append(abs(midi - midi.rounded()) * 100)
            }
        }
        all.sort()
        return try XCTUnwrap(all.isEmpty ? nil : all[all.count / 2])
    }

    /// E07-REQ-12.
    func testAReopenedTakeSoundsTheSame() async throws {
        let take = try addTake()
        library.change(take.id) {
            $0.setLeadEffect(EffectChoice(id: "tuned-pop", amount: 0.9, size: 0.2))
            $0.harmonyEffect = EffectChoice(id: "robot")
            $0.tune = Tune(strength: 0.8, speed: 0.03)
        }
        let first = try mix(try await open(try XCTUnwrap(library.takes.first)))
        let again = TakeLibrary(store: library.store), kept = try XCTUnwrap(again.takes.first)
        XCTAssertEqual(kept.tuneInUse, Tune(strength: 0.8, speed: 0.03))
        library = again
        let second = try mix(try await open(kept))
        XCTAssertEqual(first, second)
    }
}
