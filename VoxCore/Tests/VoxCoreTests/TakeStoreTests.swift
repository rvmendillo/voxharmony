import XCTest
@testable import VoxCore

final class TakeStoreTests: XCTestCase {
    private var root: URL!
    private var store: TakeStore!

    override func setUpWithError() throws {
        root = FileManager.default.temporaryDirectory.appendingPathComponent("takes-\(UUID().uuidString)", isDirectory: true)
        store = try TakeStore(root: root)
    }

    override func tearDown() { try? FileManager.default.removeItem(at: root) }

    private let sound = WAVFile.encode(AudioSamples(sampleRate: 8_000, channels: [[0.1, 0.2, 0.3]]))

    @discardableResult
    private func add(_ name: String, at seconds: Double) throws -> Take {
        var (take, audio) = try store.prepare(name: name, origin: .recorded, fileExtension: "wav", now: Date(timeIntervalSince1970: seconds))
        try sound.write(to: audio)
        take.duration = 3
        try store.save(take)
        return take
    }

    private func write(_ name: String) throws { try sound.write(to: root.appendingPathComponent(name)) }
    private func exists(_ path: String) -> Bool { FileManager.default.fileExists(atPath: root.appendingPathComponent(path).path) }

    func testTakesAreListedNewestFirstAndSurviveARestart() throws {
        try add("first", at: 100); try add("third", at: 300); try add("second", at: 200)
        let again = try TakeStore(root: root).load()
        XCTAssertEqual(again.map(\.name), ["third", "second", "first"])
        XCTAssertEqual(again.map(\.duration), [3, 3, 3])
    }

    func testANewNameIsKept() throws {
        var take = try add("Recording", at: 100)
        take.name = "Chorus, take 2"
        try store.save(take)
        XCTAssertEqual(try TakeStore(root: root).load().map(\.name), ["Chorus, take 2"])
    }

    func testDeletingRemovesOneTakeAndNothingElse() throws {
        let gone = try add("gone", at: 100), kept = try add("kept", at: 200)
        try Data("stem".utf8).write(to: store.folder(of: gone).appendingPathComponent("stem.wav"))
        try store.delete(gone)
        XCTAssertFalse(FileManager.default.fileExists(atPath: store.folder(of: gone).path))
        XCTAssertEqual(store.load(), [kept])
    }

    // MARK: Version 0.3.0

    func testEarlierRecordingsAppearWhereTheyAre() throws {
        try write("Vocal-20260904-025901.m4a")
        try write("Imported-\(UUID().uuidString).mp3")
        try write("VoxHarmony-pop-solfege-C-Major-20260904-030000.m4a")
        try Data().write(to: root.appendingPathComponent("Vocal-20260904-030500.m4a")) // an empty file holds no singing
        let takes = store.load()
        XCTAssertEqual(Set(takes.map(\.name)), ["Earlier recording", "Earlier import"])
        let recording = try XCTUnwrap(takes.first { $0.origin == .recorded })
        XCTAssertEqual(recording.audioPath, "Vocal-20260904-025901.m4a")
        let day = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute, .second], from: recording.createdAt)
        XCTAssertEqual([day.year, day.month, day.day, day.hour, day.minute, day.second], [2026, 9, 4, 2, 59, 1])
        for name in ["Vocal-20260904-025901.m4a", "VoxHarmony-pop-solfege-C-Major-20260904-030000.m4a"] { XCTAssertTrue(exists(name)) }
    }

    func testAnEarlierRecordingKeepsItsChangesAndIsListedOnce() throws {
        try write("Vocal-20260904-025901.m4a")
        var take = store.load()[0]
        take.name = "Bridge idea"
        try store.save(take)
        let again = try TakeStore(root: root).load()
        XCTAssertEqual(again.map(\.name), ["Bridge idea"])
        XCTAssertEqual(again[0].id, take.id)
        XCTAssertTrue(exists("Vocal-20260904-025901.m4a"))
        try store.delete(again[0])
        XCTAssertFalse(exists("Vocal-20260904-025901.m4a"))
        XCTAssertTrue(store.load().isEmpty)
    }

    // MARK: Nothing sung is lost

    func testARecordingWithoutADocumentIsRecovered() throws {
        let (take, audio) = try store.prepare(name: "Recording", origin: .recorded, fileExtension: "wav")
        var unfinished = sound
        unfinished.replaceSubrange(40..<44, with: [0, 0, 0, 0])
        try unfinished.write(to: audio)
        let found = store.load()
        XCTAssertEqual(found.map(\.id), [take.id])
        XCTAssertEqual(try WAVFile.read(url: store.audioURL(of: found[0])).frameCount, 3)
        XCTAssertFalse(try WAVFile.repair(url: audio), "loading has already repaired the header")
    }

    func testADamagedDocumentDoesNotHideTheRecording() throws {
        let take = try add("Verse", at: 100)
        try Data("{ not json".utf8).write(to: store.folder(of: take).appendingPathComponent("take.json"))
        XCTAssertEqual(store.load().map(\.id), [take.id])
    }

    func testAnEmptyFolderIsNoTake() throws {
        _ = try store.prepare(name: "Refused", origin: .recorded, fileExtension: "wav")
        XCTAssertTrue(store.load().isEmpty)
    }

    func testADocumentCannotPointOutsideTheLibrary() throws {
        for path in ["../secret.wav", "/etc/passwd", "Takes/../../x.wav", "", "Takes//x.wav"] {
            let take = Take(name: "x", createdAt: Date(), origin: .imported, audioPath: path)
            XCTAssertThrowsError(try store.audioURL(of: take), path)
            XCTAssertThrowsError(try store.delete(take), path)
        }
    }

    func testATakeWithoutARecordingIsNotSaved() throws {
        let (take, _) = try store.prepare(name: "x", origin: .imported, fileExtension: "m4a")
        XCTAssertThrowsError(try store.save(take)) { XCTAssertEqual($0 as? TakeStore.Failure, .missingRecording) }
    }
}
