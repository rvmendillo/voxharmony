import Foundation

/// A song to sing to, with everything that belongs to it (E11-REQ-01).
public struct KaraokeSong: Codable, Hashable, Identifiable, Sendable {
    public let id: UUID
    public var title: String
    public var createdAt: Date
    /// Name of the sound file in the folder of the song.
    public var file: String
    public var duration: Double
    /// The voice in the middle is turned down.
    public var isVoiceDown: Bool
    /// False for a song that is the same on both sides.
    public var canLowerVoice: Bool
    public var lyrics: Lyrics?
    public var guide: PitchGuide?
    /// Seconds by which the singer moved the guide, so that it fits the song.
    public var guideNudge: Double
    /// Most points so far, with the guide in use.
    public var best: Int?

    public init(id: UUID = UUID(), title: String, createdAt: Date = Date(), file: String, duration: Double, lyrics: Lyrics? = nil, guide: PitchGuide? = nil) {
        self.id = id; self.title = title; self.createdAt = createdAt; self.file = file; self.duration = duration
        self.lyrics = lyrics; self.guide = guide; isVoiceDown = false; canLowerVoice = false; guideNudge = 0
    }

    /// Something that a later build wrote must not hide the song.
    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        func maybe<T: Decodable>(_ key: CodingKeys) -> T? { try? c.decodeIfPresent(T.self, forKey: key) }
        id = try c.decode(UUID.self, forKey: .id); title = try c.decode(String.self, forKey: .title); file = try c.decode(String.self, forKey: .file)
        createdAt = maybe(.createdAt) ?? Date(timeIntervalSince1970: 0); duration = maybe(.duration) ?? 0
        isVoiceDown = maybe(.isVoiceDown) ?? false; canLowerVoice = maybe(.canLowerVoice) ?? true; lyrics = maybe(.lyrics); guide = maybe(.guide); guideNudge = maybe(.guideNudge) ?? 0; best = maybe(.best)
    }

    /// Puts the first note of the guide where the singer heard the melody begin.
    public mutating func beginGuide(at time: Double) { if let first = guide?.notes.first { guideNudge = time - first.start } }

    /// Keeps the points of a whole song when they are the best.
    public mutating func keep(_ score: KaraokeScore?) { if let score, score.isWhole, score.points > best ?? -1 { best = score.points } }

    /// The guide where the singer put it.
    public var guideInUse: PitchGuide? { guide?.moved(by: guideNudge) }
}

/// Keeps the songs on disk: `<root>/Songs/<id>/song.json` beside the sound. Only `delete` ever removes one.
public struct SongBook: Sendable {
    private let folder: URL
    public init(root: URL) { folder = root.appendingPathComponent("Songs", isDirectory: true) }

    public func folder(of id: UUID) -> URL { folder.appendingPathComponent(id.uuidString, isDirectory: true) }

    public func url(of song: KaraokeSong) throws -> URL {
        guard !song.file.isEmpty, song.file != ".", song.file != "..", !song.file.contains("/") else { throw TakeStore.Failure.badPath(song.file) }
        return folder(of: song.id).appendingPathComponent(song.file)
    }

    /// By title.
    public func load() -> [KaraokeSong] {
        let folders = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
        return folders.compactMap { folder in
            guard let data = try? Data(contentsOf: folder.appendingPathComponent("song.json")),
                  let song = try? TakeStore.decoder.decode(KaraokeSong.self, from: data), song.id.uuidString == folder.lastPathComponent,
                  let url = try? url(of: song), FileManager.default.fileExists(atPath: url.path) else { return nil }
            return song
        }.sorted { ($0.title.lowercased(), $0.id.uuidString) < ($1.title.lowercased(), $1.id.uuidString) }
    }

    /// Copies a sound into a new folder and writes its document. Nothing stays behind when that fails.
    public func add(_ sound: URL, title: String, duration: Double) throws -> KaraokeSong {
        let ending = sound.pathExtension.lowercased(), song = KaraokeSong(title: title, file: "song." + (ending.isEmpty ? "wav" : ending), duration: duration)
        do {
            try FileManager.default.createDirectory(at: folder(of: song.id), withIntermediateDirectories: true)
            try FileManager.default.copyItem(at: sound, to: try url(of: song))
            try save(song)
            return song
        } catch {
            try? delete(song)
            throw error
        }
    }

    public func save(_ song: KaraokeSong) throws {
        try TakeStore.encoder.encode(song).write(to: folder(of: song.id).appendingPathComponent("song.json"), options: .atomic)
    }

    /// Takes that were sung to it have a copy of their own.
    public func delete(_ song: KaraokeSong) throws {
        let folder = folder(of: song.id)
        if FileManager.default.fileExists(atPath: folder.path) { try FileManager.default.removeItem(at: folder) }
    }
}
