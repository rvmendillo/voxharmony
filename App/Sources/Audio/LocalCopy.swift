import Foundation

/// A file that is safe to read: one of the app's own, or a copy of one that belongs to somebody else.
struct LocalCopy {
    let url: URL
    /// What to remove after use. Nil for a file that stays where it is.
    private let leftover: URL?
    /// Another app sent it. When it could not be used, it stays in the Files app, so that nothing is lost.
    private let isSent: Bool

    /// Where the system puts a copy that another app sends.
    private static var inbox: URL { FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("Inbox", isDirectory: true) }
    private static var copies: URL { FileManager.default.temporaryDirectory.appendingPathComponent("Imports", isDirectory: true) }

    /// Copies a file from another app or from iCloud, and waits until it is there. The original is left alone.
    init(of original: URL) throws {
        if Self.isInside(original, Self.inbox) {
            url = original
            leftover = original
            isSent = true
        } else if Self.isInside(original, URL(fileURLWithPath: NSHomeDirectory(), isDirectory: true)) {
            url = original
            leftover = nil
            isSent = false
        } else {
            let isScoped = original.startAccessingSecurityScopedResource()
            defer { if isScoped { original.stopAccessingSecurityScopedResource() } }
            let copy = try Self.copy(original)
            url = copy
            leftover = copy.deletingLastPathComponent()
            isSent = false
        }
        do { _ = try FileHandle(forReadingFrom: url).close() } catch {
            remove(isUsed: false)
            throw AudioImporter.Failure.notOpened(error.localizedDescription)
        }
    }

    /// Call in the end. Only a copy is removed.
    func remove(isUsed: Bool = true) { if isUsed || !isSent, let leftover { try? FileManager.default.removeItem(at: leftover) } }

    /// Reads a small file, such as lyrics or MIDI. Nil when it is larger than `most` bytes.
    static func data(of original: URL, most: Int = .max) throws -> Data? {
        let file = try LocalCopy(of: original)
        defer { file.remove() }
        do {
            guard let size = try file.url.resourceValues(forKeys: [.fileSizeKey]).fileSize, size < most else { return nil }
            return try Data(contentsOf: file.url)
        } catch { throw AudioImporter.Failure.notOpened(error.localizedDescription) }
    }

    /// Takes over a copy that the system made for the app. Whoever adopts it calls `discard` in the end.
    static func adopt(_ copy: URL) -> URL {
        guard let place = try? newPlace(for: copy) else { return copy }
        do { try FileManager.default.moveItem(at: copy, to: place) } catch {
            try? FileManager.default.removeItem(at: place.deletingLastPathComponent())
            return copy
        }
        return place
    }

    static func discard(_ adopted: URL) {
        try? FileManager.default.removeItem(at: adopted)
        let folder = adopted.deletingLastPathComponent()
        if isInside(folder, copies) { try? FileManager.default.removeItem(at: folder) }
    }

    /// Clears what an import left that was cut off. Call before the first import.
    static func removeAll() { try? FileManager.default.removeItem(at: copies) }

    private static func newPlace(for file: URL) throws -> URL {
        let folder = copies.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder.appendingPathComponent(file.lastPathComponent)
    }

    private static func copy(_ original: URL) throws -> URL {
        let place = try newPlace(for: original)
        var refused: NSError?, failed: Error?
        // The coordinator downloads a file that is only in iCloud.
        NSFileCoordinator().coordinate(readingItemAt: original, options: .withoutChanges, error: &refused) { readable in
            do { try FileManager.default.copyItem(at: readable, to: place) } catch { failed = error }
        }
        if failed == nil, let refused { failed = refused }
        guard let error = failed else { return place }
        try? FileManager.default.removeItem(at: place.deletingLastPathComponent())
        if (error as? CocoaError)?.code == .fileWriteOutOfSpace { throw error }
        throw AudioImporter.Failure.notOpened(error.localizedDescription)
    }

    private static func isInside(_ file: URL, _ folder: URL) -> Bool {
        file.resolvingSymlinksInPath().path.hasPrefix(folder.resolvingSymlinksInPath().path + "/")
    }
}
