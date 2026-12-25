import AVFoundation
import Observation
import VoxCore

/// The songs that the singer sings to, as the screens see them.
@MainActor @Observable
final class SongLibrary {
    private(set) var songs: [KaraokeSong] = []
    private(set) var isImporting = false
    var problem: Problem?
    let book: SongBook

    init(root: URL) { book = SongBook(root: root); songs = book.load() }

    func song(_ id: KaraokeSong.ID) -> KaraokeSong? { songs.first { $0.id == id } }

    /// Returns the new song, so that the screen can open it.
    func add(_ url: URL) async -> KaraokeSong? {
        guard !isImporting else { return nil }
        isImporting = true
        defer { isImporting = false }
        let book = book, name = url.deletingPathExtension().lastPathComponent
        do {
            let song = try await Task.detached(priority: .userInitiated) { () async throws -> KaraokeSong in
                try await AudioImporter.withSound(of: url, longest: TakeLibrary.longestTake) { sound, length in
                    var song = try book.add(sound, title: name.isEmpty ? "Song" : name, duration: length)
                    do {
                        song.canLowerVoice = VoiceDown.isPossible(try AudioImporter.read(try book.url(of: song)))
                        try book.save(song)
                    } catch { try? book.delete(song); throw error }
                    return song
                }
            }.value
            songs = book.load()
            return song
        } catch AudioImporter.Failure.tooLong { problem = .songTooLong
        } catch AudioImporter.Failure.noSound { problem = .noSound
        } catch { problem = .notCopied }
        return nil
    }

    func change(_ id: KaraokeSong.ID, _ edit: (inout KaraokeSong) -> Void) {
        guard let i = songs.firstIndex(where: { $0.id == id }) else { return }
        edit(&songs[i])
        do { try book.save(songs[i]) } catch { problem = .notSaved }
    }

    /// Call only after the singer has confirmed. Takes that were sung to the song have their own copy.
    func delete(_ song: KaraokeSong) {
        do { try book.delete(song); songs.removeAll { $0.id == song.id } } catch { problem = .notDeleted }
    }

    /// Reads the words from a text file or an LRC file.
    func readWords(_ url: URL, for id: KaraokeSong.ID) {
        guard let data = data(url) else { problem = .noWords; return }
        let text = String(data: data, encoding: .utf8) ?? String(data: data, encoding: .utf16) ?? String(data: data, encoding: .isoLatin1) ?? ""
        let words = Lyrics(text)
        guard !words.isEmpty else { problem = .noWords; return }
        change(id) { $0.lyrics = words }
    }

    func readGuide(_ url: URL, for id: KaraokeSong.ID) {
        guard let data = data(url), let file = try? MIDIFile(data), let guide = PitchGuide(file) else { problem = .noMIDI; return }
        setGuide(guide, for: id)
    }

    /// Points that were won with another guide say nothing about this one.
    func setGuide(_ guide: PitchGuide?, for id: KaraokeSong.ID) { change(id) { $0.guide = guide; $0.guideNudge = 0; $0.best = nil } }

    private func data(_ url: URL) -> Data? {
        let isScoped = url.startAccessingSecurityScopedResource()
        defer { if isScoped { url.stopAccessingSecurityScopedResource() } }
        // A text or a MIDI file is small. Anything larger was picked by mistake.
        guard let size = try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize, size < 5_000_000 else { return nil }
        return try? Data(contentsOf: url)
    }

    /// The song as it is heard, with the voice down when the singer wants that. Nil when it cannot be read.
    func sound(of song: KaraokeSong) async -> AudioSamples? {
        guard let url = try? book.url(of: song) else { return nil }
        let isDown = song.isVoiceDown
        return await Task.detached(priority: .userInitiated) {
            guard let sound = try? AudioImporter.read(url) else { return nil }
            return isDown ? VoiceDown.process(sound) : sound
        }.value
    }
}
