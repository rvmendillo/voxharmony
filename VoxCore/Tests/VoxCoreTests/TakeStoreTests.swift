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
        let imported = "Imported-\(UUID().uuidString).mp3"
        try write(imported)
        try write("VoxHarmony-pop-solfege-C-Major-20260904-030000.m4a")
        try Data().write(to: root.appendingPathComponent("Vocal-20260904-030500.m4a")) // an empty file holds no singing
        let takes = store.load()
        XCTAssertEqual(Set(takes.map(\.name)), ["Earlier recording", "Earlier import"])
        let recording = try XCTUnwrap(takes.first { $0.origin == .recorded })
        XCTAssertEqual(recording.audioPath, "Vocal-20260904-025901.m4a")
        let day = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute, .second], from: recording.createdAt)
        XCTAssertEqual([day.year, day.month, day.day, day.hour, day.minute, day.second], [2026, 9, 4, 2, 59, 1])
        for name in ["Vocal-20260904-025901.m4a", imported, "VoxHarmony-pop-solfege-C-Major-20260904-030000.m4a"] { XCTAssertTrue(exists(name)) }
    }

    func testAnEarlierRecordingKeepsItsChangesAndIsListedOnce() throws {
        try write("Vocal-20260904-025901.m4a")
        var take = store.load()[0]
        take.name = "Bridge idea"
        try store.save(take)
        let again = try TakeStore(root: root).load()
        XCTAssertEqual(again.map(\.name), ["Bridge idea"])
        XCTAssertEqual(again[0].id, take.id)
        XCTAssertTrue(store.isFromEarlierVersion(again[0]))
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
        let damaged = Data("{ \"name\": \"Verse".utf8)
        try damaged.write(to: store.folder(of: take).appendingPathComponent("take.json"))
        let found = store.load()
        XCTAssertEqual(found.map(\.id), [take.id])
        try store.save(found[0])
        XCTAssertEqual(try Data(contentsOf: store.folder(of: take).appendingPathComponent("take-before-\(Take.currentVersion).json")), damaged,
                       "what could not be read is kept")
    }

    /// Test builds of different ages replace each other on one phone.
    func testADocumentOfANewerBuildIsCopiedBeforeItIsReplaced() throws {
        let take = try add("Verse", at: 100)
        let document = store.folder(of: take).appendingPathComponent("take.json")
        var fields = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: document)) as? [String: Any])
        fields["version"] = Take.currentVersion + 1
        fields["somethingNew"] = 42
        let newer = try JSONSerialization.data(withJSONObject: fields)
        try newer.write(to: document)
        var opened = store.load()[0]
        opened.name = "Verse, renamed"
        try store.save(opened); try store.save(opened)
        XCTAssertEqual(try Data(contentsOf: store.folder(of: take).appendingPathComponent("take-before-\(Take.currentVersion).json")), newer)
        XCTAssertEqual(store.load().map(\.name), ["Verse, renamed"])
        XCTAssertFalse(store.isFromEarlierVersion(opened))
    }

    func testAnEmptyFolderIsNoTake() throws {
        _ = try store.prepare(name: "Refused", origin: .recorded, fileExtension: "wav")
        XCTAssertTrue(store.load().isEmpty)
    }

    /// What the singer took out of a song goes when the app is opened again. Until then Undo needs it. Nothing else ever goes.
    func testRemovedRecordingsGoWithTheNextStart() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let store = try TakeStore(root: root), sound = AudioSamples(sampleRate: 44_100, channels: [[Float](repeating: 0.1, count: 44_100)])
        var (take, audio) = try store.prepare(name: "a", origin: .recorded, fileExtension: "wav")
        try WAVFile.write(sound, to: audio)
        func add(_ name: String) throws -> String {
            let new = try store.newClip(of: take)
            try WAVFile.write(sound, to: new.url)
            take.addTrack(Track(name: name, clips: [Clip(file: new.file, start: 0, length: 1)]))
            return new.file
        }
        func exists(_ file: String) throws -> Bool { FileManager.default.fileExists(atPath: try store.clipURL(file, of: take).path) }
        let one = try add("One"), two = try add("Two"), stray = try store.newClip(of: take)
        try WAVFile.write(sound, to: stray.url)
        try store.save(take)
        let full = take
        take.removeTrack(take.trackList[0].id)
        try store.save(take)
        XCTAssertTrue(try exists(one), "Undo can still bring it back")
        try store.save(full); store.tidy()
        XCTAssertTrue(try exists(one), "and it did")
        try store.save(take); store.tidy()
        XCTAssertFalse(try exists(one)); XCTAssertTrue(try exists(two)); XCTAssertTrue(try exists(stray.file), "nobody asked for this one to go")
        XCTAssertEqual(store.load().first?.trackList.map(\.name), ["Two"])
        // The app was closed by force while a part was recorded.
        try store.note(running: Clip(file: stray.file, start: 2, from: 0.25, length: 0), of: take)
        store.tidy()
        let back = try XCTUnwrap(store.load().first?.trackList.last)
        XCTAssertEqual(back.name, "Recovered part"); XCTAssertEqual(back.clips[0].start, 2); XCTAssertEqual(back.clips[0].length, 0.75, accuracy: 1e-6)
        store.tidy()
        XCTAssertEqual(store.load().first?.trackList.count, 2, "once")
    }

    /// A take goes also while something is written into its folder, as an import does.
    func testATakeGoesWhileItIsWrittenTo() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let store = try TakeStore(root: root)
        for _ in 0..<20 {
            let new = try store.prepare(name: "a", origin: .recorded, fileExtension: "wav"), folder = store.folder(of: new.take)
            try Data([1]).write(to: new.audio)
            try store.save(new.take)
            let begun = DispatchSemaphore(value: 0), done = DispatchSemaphore(value: 0)
            DispatchQueue.global().async {
                for i in 0..<400 { try? Data(count: 2_000).write(to: folder.appendingPathComponent("\(i)")); if i == 5 { begun.signal() } }
                done.signal()
            }
            begun.wait()
            XCTAssertNoThrow(try store.delete(new.take))
            done.wait()
            XCTAssertFalse(FileManager.default.fileExists(atPath: folder.path))
        }
        store.tidy()
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: root.path), ["Takes"])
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

    /// One track that cannot be read is left out. The others stay, and a copy of the document keeps everything.
    func testAnUnreadableTrackLeavesTheOthers() throws {
        let store = try TakeStore(root: root)
        var (take, audio) = try store.prepare(name: "x", origin: .recorded, fileExtension: "wav")
        try Data([1]).write(to: audio)
        take.addTrack(Track(name: "One", clips: [Clip(file: "a.wav", start: 0, length: 1)])); take.addTrack(Track(name: "Two"))
        try store.save(take)
        let document = store.folder(of: take).appendingPathComponent("take.json"), copy = store.folder(of: take).appendingPathComponent("take-before-\(Take.currentVersion).json")
        try store.save(take); XCTAssertFalse(FileManager.default.fileExists(atPath: copy.path), "nothing was lost")
        var fields = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: document)) as? [String: Any]), tracks = try XCTUnwrap(fields["tracks"] as? [[String: Any]])
        tracks[1]["clips"] = "?"
        fields["tracks"] = tracks
        let strange = try JSONSerialization.data(withJSONObject: fields)
        try strange.write(to: document)
        let opened = try XCTUnwrap(store.load().first)
        XCTAssertEqual(opened.trackList.map(\.name), ["One"])
        try store.save(opened)
        XCTAssertEqual(try Data(contentsOf: copy), strange)
        for name in ["", ".", "..", "../audio.wav", "a/b.wav"] { XCTAssertThrowsError(try store.clipURL(name, of: take), name) }
    }

    /// The song for the chords lives and goes with its take.
    func testASongStaysWithItsTake() throws {
        let store = try TakeStore(root: root), (take, audio) = try store.prepare(name: "x", origin: .recorded, fileExtension: "wav")
        try Data([1]).write(to: audio)
        try store.save(take)
        let file = root.appendingPathComponent("Our Song.M4A")
        try Data([2, 3]).write(to: file)
        XCTAssertNil(store.songURL(of: take)); XCTAssertNil(store.song(of: take))
        var reading = SongReading(name: "Our Song", chords: [ChordSpan(start: 0, end: 2, chord: Chord(5), confidence: 0.5)], beats: nil, place: .init(offset: 1.5, confidence: 0.9))
        let copy = try store.useSong(try store.stageSong(file, for: take), reading, of: take)
        XCTAssertEqual(copy.lastPathComponent, "song.m4a"); XCTAssertEqual(store.songURL(of: take)?.lastPathComponent, "song.m4a")
        XCTAssertEqual(store.song(of: take), reading)
        XCTAssertEqual(store.load().map(\.id), [take.id], "the song is not taken for a recording")
        reading.version = 0
        try store.save(reading, of: take)
        XCTAssertNil(store.song(of: take), "read by an older build")
        let other = root.appendingPathComponent("other.wav")
        try Data([4]).write(to: other)
        func files() throws -> [String] { try FileManager.default.contentsOfDirectory(atPath: store.folder(of: take).path).filter { $0.hasPrefix("song") }.sorted() }
        _ = try store.stageSong(other, for: take)
        XCTAssertEqual(store.songURL(of: take)?.lastPathComponent, "song.m4a", "until the new one is read, the old one counts")
        store.dropStagedSong(of: take); XCTAssertEqual(try files(), ["song.json", "song.m4a"])
        try store.useSong(try store.stageSong(other, for: take), reading, of: take)
        XCTAssertEqual(try files(), ["song.json", "song.wav"])
        XCTAssertThrowsError(try store.stageSong(root.appendingPathComponent("gone.mp3"), for: take))
        XCTAssertEqual(store.songURL(of: take)?.lastPathComponent, "song.wav", "a failed copy leaves the old song")
        try store.removeSong(of: take); try store.removeSong(of: take)
        XCTAssertNil(store.songURL(of: take)); XCTAssertTrue(FileManager.default.fileExists(atPath: audio.path))
    }
}
