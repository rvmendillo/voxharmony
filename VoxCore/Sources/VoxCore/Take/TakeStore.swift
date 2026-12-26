import Foundation

/// Keeps takes on disk (AD-5, AD-10).
///
///     <root>/Takes/<id>/take.json      the document
///     <root>/Takes/<id>/audio.<ext>    the recording
///     <root>/Takes/<id>/analysis.json  what was heard in it; made again when missing
///     <root>/Takes/<id>/song.<ext>     a song that the singer picked for its chords
///     <root>/Takes/<id>/song.json      what was read in that song
///     <root>/Takes/<id>/clips/         recordings and films of added tracks, and the film of the first recording
///     <root>/Songs/                    songs for karaoke, see `SongBook`
///     <root>/Vocal-*.m4a, Imported-*   recordings that version 0.3.0 left; used where they are
///
/// Only `delete` ever removes a recording.
public struct TakeStore: Sendable {
    public enum Failure: Error, Equatable { case badPath(String), missingRecording }

    public let root: URL
    private var takesFolder: URL { root.appendingPathComponent("Takes", isDirectory: true) }

    public init(root: URL) throws {
        self.root = root
        try FileManager.default.createDirectory(at: root.appendingPathComponent("Takes", isDirectory: true),
                                                withIntermediateDirectories: true)
    }

    public func folder(of take: Take) -> URL {
        takesFolder.appendingPathComponent(take.id.uuidString, isDirectory: true)
    }

    public func audioURL(of take: Take) throws -> URL {
        let parts = take.audioPath.split(separator: "/", omittingEmptySubsequences: false)
        guard !parts.isEmpty, parts.allSatisfy({ !$0.isEmpty && $0 != "." && $0 != ".." }) else {
            throw Failure.badPath(take.audioPath)
        }
        return root.appendingPathComponent(take.audioPath)
    }

    /// The folder of a take that was deleted, until it is empty.
    private static let goneName = ".deleted-"

    // MARK: Recordings that nothing uses

    /// Recordings and films that the document names.
    private static func files(of take: Take) -> Set<String> {
        Set(take.trackList.flatMap(\.clips).flatMap { [$0.file, $0.footage?.file].compactMap { $0 } } + [take.footage?.file].compactMap { $0 })
    }

    private func removedList(_ take: Take) -> URL { folder(of: take).appendingPathComponent("removed.json") }
    private func removed(_ take: Take) -> Set<String> { (try? Data(contentsOf: removedList(take))).flatMap { try? Self.decoder.decode(Set<String>.self, from: $0) } ?? [] }

    /// The singer took a clip or a track away. Undo can still bring it back, so its file goes only when the app is opened again.
    private func rememberRemoved(from old: Take?, to new: Take) {
        guard let old else { return }
        let before = removed(new), now = Self.files(of: new), list = before.union(Self.files(of: old).subtracting(now)).subtracting(now)
        if list != before { try? Self.encoder.encode(list).write(to: removedList(new), options: .atomic) }
    }

    /// A part that is being recorded to a song. Written while it runs, so that it is found again when the app is closed by force.
    private func runningNote(_ take: Take) -> URL { folder(of: take).appendingPathComponent("part.json") }
    public func note(running clip: Clip, of take: Take) throws { try Self.encoder.encode(clip).write(to: runningNote(take), options: .atomic) }

    /// Call once when the app is opened, before the takes are read. Removes the files that the singer had taken out of a song,
    /// and gives a part that was cut off by the end of the app a track of its own. A file that nobody took out always stays.
    public func tidy() {
        let files = FileManager.default
        for name in (try? files.contentsOfDirectory(atPath: root.path)) ?? [] where name.hasPrefix(Self.goneName) { try? files.removeItem(at: root.appendingPathComponent(name)) }
        for folder in (try? files.contentsOfDirectory(at: takesFolder, includingPropertiesForKeys: nil)) ?? [] {
            guard var take = readDocument(in: folder) else { continue }
            let gone = removed(take).subtracting(Self.files(of: take))
            for file in gone { if let url = try? clipURL(file, of: take) { try? files.removeItem(at: url) } }
            try? files.removeItem(at: removedList(take))
            guard let data = try? Data(contentsOf: runningNote(take)) else { continue }
            defer { try? files.removeItem(at: runningNote(take)) }
            guard var clip = try? Self.decoder.decode(Clip.self, from: data), !gone.contains(clip.file), !Self.files(of: take).contains(clip.file),
                  let url = try? clipURL(clip.file, of: take), WAVFile.holdsSound(url) else { continue }
            _ = try? WAVFile.repair(url: url)
            guard let sound = try? WAVFile.read(url: url), sound.duration - clip.from > Clip.shortest else { continue }
            clip.length = sound.duration - clip.from
            if let film = clip.footage, (try? clipURL(film.file, of: take)).map({ size(of: $0) > 0 }) != true { clip.footage = nil }
            if take.addTrack(Track(name: "Recovered part", clips: [clip])) { try? save(take) }
        }
    }

    // MARK: The film of a recording that is being made

    private func filmNote(_ folder: URL) -> URL { folder.appendingPathComponent("film.json") }

    /// Writes down which film belongs to the first recording while both are still running. When the app is closed by force, the
    /// film is found again with it.
    public func note(_ footage: Footage, of take: Take) throws { try Self.encoder.encode(footage).write(to: filmNote(folder(of: take)), options: .atomic) }

    private func withFilm(_ take: Take, in folder: URL) -> Take {
        guard take.footage == nil, let data = try? Data(contentsOf: filmNote(folder)), let footage = try? Self.decoder.decode(Footage.self, from: data),
              let film = try? clipURL(footage.file, of: take), size(of: film) > 0 else { return take }
        var take = take
        take.footage = footage
        return take
    }

    // MARK: Reading

    /// Every take, newest first. Finds recordings without a document too, so nothing sung is ever hidden.
    public func load() -> [Take] {
        let files = FileManager.default
        var takes: [Take] = []
        for folder in (try? files.contentsOfDirectory(at: takesFolder, includingPropertiesForKeys: nil)) ?? [] {
            if let take = readDocument(in: folder) ?? recover(from: folder) { takes.append(withFilm(take, in: folder)) }
        }
        let known = Set(takes.map(\.audioPath))
        for name in ((try? files.contentsOfDirectory(atPath: root.path)) ?? []).sorted() where !known.contains(name) {
            if let take = adopt(name) { takes.append(take) }
        }
        return takes.sorted { ($0.createdAt, $0.id.uuidString) > ($1.createdAt, $1.id.uuidString) }
    }

    private func readDocument(in folder: URL) -> Take? {
        guard let data = try? Data(contentsOf: folder.appendingPathComponent("take.json")),
              let take = try? Self.decoder.decode(Take.self, from: data),
              take.id.uuidString == folder.lastPathComponent,
              let audio = try? audioURL(of: take), FileManager.default.fileExists(atPath: audio.path) else { return nil }
        return take
    }

    /// A folder with a recording but no readable document: the app was closed while recording, or the document is damaged.
    private func recover(from folder: URL) -> Take? {
        guard let id = UUID(uuidString: folder.lastPathComponent),
              let audio = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil))?
                .first(where: { $0.deletingPathExtension().lastPathComponent == "audio" }),
              size(of: audio) > 0 else { return nil }
        if audio.pathExtension.lowercased() == "wav" { _ = try? WAVFile.repair(url: audio) }
        return Take(id: id, name: "Recovered take", createdAt: created(audio), origin: .recorded,
                    audioPath: "Takes/\(folder.lastPathComponent)/\(audio.lastPathComponent)")
    }

    /// A recording that 0.3.0 made. Its exports (`VoxHarmony-…`) are results, not takes.
    private func adopt(_ name: String) -> Take? {
        let url = root.appendingPathComponent(name)
        let isRecording = name.hasPrefix("Vocal-")
        guard isRecording || name.hasPrefix("Imported-"), size(of: url) > 0 else { return nil }
        let stamp = isRecording ? Self.stamp(in: name) : nil
        return Take(id: Self.stableID(for: name), name: isRecording ? "Earlier recording" : "Earlier import",
                    createdAt: stamp ?? created(url), origin: isRecording ? .recorded : .imported, audioPath: name)
    }

    // MARK: Writing

    /// Makes a folder for a new take. The caller puts the recording at the returned URL, then calls `save`.
    public func prepare(name: String, origin: Take.Origin, fileExtension: String, now: Date = Date()) throws -> (take: Take, audio: URL) {
        let id = UUID()
        let take = Take(id: id, name: name, createdAt: now, origin: origin,
                        audioPath: "Takes/\(id.uuidString)/audio.\(fileExtension)")
        try FileManager.default.createDirectory(at: folder(of: take), withIntermediateDirectories: true)
        return (take, try audioURL(of: take))
    }

    public func save(_ take: Take) throws {
        guard FileManager.default.fileExists(atPath: try audioURL(of: take).path) else { throw Failure.missingRecording }
        let document = folder(of: take).appendingPathComponent("take.json")
        try FileManager.default.createDirectory(at: folder(of: take), withIntermediateDirectories: true)
        if let old = try? Data(contentsOf: document) {
            // Written by a newer build, or damaged in any part: keep a copy, because saving would drop what this build cannot read.
            let known = try? Self.decoder.decode(Take.self, from: old)
            let copy = folder(of: take).appendingPathComponent("take-before-\(Take.currentVersion).json")
            let isRead = known.map { $0.version <= Take.currentVersion && $0.trackList.count == Self.trackCount(in: old) } ?? false
            if !isRead, !FileManager.default.fileExists(atPath: copy.path) { try old.write(to: copy) }
        }
        rememberRemoved(from: (try? Data(contentsOf: document)).flatMap { try? Self.decoder.decode(Take.self, from: $0) }, to: take)
        var take = take
        take.version = Take.currentVersion
        try Self.encoder.encode(take).write(to: document, options: .atomic)
    }

    private static func trackCount(in document: Data) -> Int {
        let fields = (try? JSONSerialization.jsonObject(with: document)) as? [String: Any]
        return (fields?["tracks"] as? [Any])?.count ?? 0
    }

    /// What was heard in a take, unless an older build heard it.
    public func analysis(of take: Take) -> Analysis? {
        guard let data = try? Data(contentsOf: folder(of: take).appendingPathComponent("analysis.json")),
              let analysis = try? Self.decoder.decode(Analysis.self, from: data), analysis.version == Analysis.currentVersion else { return nil }
        return analysis
    }

    public func save(_ analysis: Analysis, of take: Take) throws {
        try FileManager.default.createDirectory(at: folder(of: take), withIntermediateDirectories: true)
        try Self.encoder.encode(analysis).write(to: folder(of: take).appendingPathComponent("analysis.json"), options: .atomic)
    }

    // MARK: The song for the chords

    /// The file of the song, when there is one.
    public func songURL(of take: Take) -> URL? {
        (try? FileManager.default.contentsOfDirectory(at: folder(of: take), includingPropertiesForKeys: nil))?
            .first { $0.deletingPathExtension().lastPathComponent == "song" && $0.pathExtension != "json" }
    }

    /// What was read in the song, unless an older build read it.
    public func song(of take: Take) -> SongReading? {
        guard let data = try? Data(contentsOf: folder(of: take).appendingPathComponent("song.json")),
              let song = try? Self.decoder.decode(SongReading.self, from: data), song.version == SongReading.currentVersion else { return nil }
        return song
    }

    public func save(_ song: SongReading, of take: Take) throws {
        try FileManager.default.createDirectory(at: folder(of: take), withIntermediateDirectories: true)
        try Self.encoder.encode(song).write(to: folder(of: take).appendingPathComponent("song.json"), options: .atomic)
    }

    /// Copies a song into the folder of the take, beside the one that is in use. `useSong` puts it in its place.
    public func stageSong(_ url: URL, for take: Take) throws -> URL {
        try FileManager.default.createDirectory(at: folder(of: take), withIntermediateDirectories: true)
        dropStagedSong(of: take)
        let new = folder(of: take).appendingPathComponent("song-new.\(url.pathExtension.lowercased())")
        try FileManager.default.copyItem(at: url, to: new)
        return new
    }

    /// The new song replaces the one before it, together with what was read in it. Until here, the old one is whole.
    @discardableResult
    public func useSong(_ staged: URL, _ reading: SongReading, of take: Take) throws -> URL {
        let words = folder(of: take).appendingPathComponent("song-new.json")
        try Self.encoder.encode(reading).write(to: words, options: .atomic)
        try removeSong(of: take)
        let place = folder(of: take).appendingPathComponent("song.\(staged.pathExtension)")
        try FileManager.default.moveItem(at: staged, to: place)
        try FileManager.default.moveItem(at: words, to: folder(of: take).appendingPathComponent("song.json"))
        return place
    }

    /// Removes a copy that did not become the song.
    public func dropStagedSong(of take: Take) {
        let files = (try? FileManager.default.contentsOfDirectory(at: folder(of: take), includingPropertiesForKeys: nil)) ?? []
        for file in files where file.deletingPathExtension().lastPathComponent == "song-new" { try? FileManager.default.removeItem(at: file) }
    }

    public func removeSong(of take: Take) throws {
        if let old = songURL(of: take) { try FileManager.default.removeItem(at: old) }
        let reading = folder(of: take).appendingPathComponent("song.json")
        if FileManager.default.fileExists(atPath: reading.path) { try FileManager.default.removeItem(at: reading) }
    }

    // MARK: Recordings on added tracks

    /// Where a new recording for this take goes. Its name belongs into a `Clip`.
    public func newClip(of take: Take, fileExtension: String = "wav") throws -> (file: String, url: URL) {
        let folder = folder(of: take).appendingPathComponent("clips", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let file = UUID().uuidString + "." + fileExtension
        return (file, folder.appendingPathComponent(file))
    }

    /// What was heard in an added track that leads the harmonies. It counts only as long as the track has the same clips.
    private struct LeadAnalysis: Codable { var clips: [Clip]; var analysis: Analysis }

    public func analysis(of take: Take, lead: Track) -> Analysis? {
        guard let data = try? Data(contentsOf: folder(of: take).appendingPathComponent("analysis-lead.json")),
              let known = try? Self.decoder.decode(LeadAnalysis.self, from: data), known.clips == lead.clips, known.analysis.version == Analysis.currentVersion else { return nil }
        return known.analysis
    }

    public func save(_ analysis: Analysis, of take: Take, lead: Track) throws {
        try Self.encoder.encode(LeadAnalysis(clips: lead.clips, analysis: analysis)).write(to: folder(of: take).appendingPathComponent("analysis-lead.json"), options: .atomic)
    }

    public func clipURL(_ file: String, of take: Take) throws -> URL {
        guard !file.isEmpty, file != ".", file != "..", !file.contains("/") else { throw Failure.badPath(file) }
        return folder(of: take).appendingPathComponent("clips", isDirectory: true).appendingPathComponent(file)
    }

    /// True for a recording that version 0.3.0 left.
    public func isFromEarlierVersion(_ take: Take) -> Bool { !take.audioPath.hasPrefix("Takes/") }

    /// Removes the recording with every file made from it. Call only after the singer has confirmed.
    public func delete(_ take: Take) throws {
        let files = FileManager.default
        let audio = try audioURL(of: take)
        // A recording of version 0.3.0 lies outside the folder.
        if isFromEarlierVersion(take), files.fileExists(atPath: audio.path) { try files.removeItem(at: audio) }
        guard files.fileExists(atPath: folder(of: take).path) else { return }
        // In one step out of the way. A sound that is copied into the folder right now would keep it from being emptied.
        let gone = root.appendingPathComponent(Self.goneName + UUID().uuidString, isDirectory: true)
        try files.moveItem(at: folder(of: take), to: gone)
        // What does not go now goes with the next start.
        try? files.removeItem(at: gone)
    }

    // MARK: Helpers

    private func size(of url: URL) -> Int {
        ((try? FileManager.default.attributesOfItem(atPath: url.path))?[.size] as? NSNumber)?.intValue ?? 0
    }

    private func created(_ url: URL) -> Date {
        let a = try? FileManager.default.attributesOfItem(atPath: url.path)
        return (a?[.creationDate] as? Date) ?? (a?[.modificationDate] as? Date) ?? Date(timeIntervalSince1970: 0)
    }

    /// The time in `Vocal-20260904-025901.m4a`, in the device's time zone, as 0.3.0 wrote it.
    static func stamp(in name: String) -> Date? {
        let format = DateFormatter()
        format.locale = Locale(identifier: "en_US_POSIX")
        format.dateFormat = "yyyyMMdd-HHmmss"
        return format.date(from: String(name.dropFirst("Vocal-".count).prefix(15)))
    }

    /// The same file always gets the same id, so an adopted take keeps its document.
    static func stableID(for name: String) -> UUID {
        var random = SeededRandom(string: name, salt: 0x0300)
        let a = random.next(), b = random.next()
        func byte(_ v: UInt64, _ i: Int) -> UInt8 { UInt8(truncatingIfNeeded: v >> (8 * UInt64(i))) }
        return UUID(uuid: (byte(a, 0), byte(a, 1), byte(a, 2), byte(a, 3), byte(a, 4), byte(a, 5), byte(a, 6) & 0x0F | 0x80, byte(a, 7),
                           byte(b, 0) & 0x3F | 0x80, byte(b, 1), byte(b, 2), byte(b, 3), byte(b, 4), byte(b, 5), byte(b, 6), byte(b, 7)))
    }

    static let encoder: JSONEncoder = {
        let e = JSONEncoder()
        e.dateEncodingStrategy = .iso8601
        e.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        return e
    }()

    static let decoder: JSONDecoder = {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        return d
    }()
}
