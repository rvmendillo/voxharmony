import AVFoundation
import Observation
import VoxCore

/// Something the singer should know, in the words of EXPERIENCE.md.
struct Problem: Equatable {
    var title: String
    var message: String

    static let noSound = Problem(title: "Nothing imported", message: "That file has no sound VoxHarmony can read.")
    static let tooLong = Problem(title: "Nothing imported", message: "VoxHarmony works with takes of up to 10 minutes. Import a shorter part.")
    static let songTooLong = Problem(title: "Song not read", message: "A song can be up to 10 minutes long.")
    static let notCopied = Problem(title: "Nothing imported", message: "The sound could not be copied. Check the space on this device.")
    static let notSaved = Problem(title: "Not saved", message: "The change could not be saved. Check the space on this device.")
    static let notDeleted = Problem(title: "Not deleted", message: "The take could not be deleted. Try again.")
    static let notExported = Problem(title: "Not exported", message: "The file could not be written. Try again.")
    static let noSpace = Problem(title: "Not exported", message: "Not enough space on this device.")
    static let interrupted = Problem(title: "Recording kept", message: "Recording stopped by a call or another app. The take so far is in your list.")
    static let fullLength = Problem(title: "Recording kept", message: "A take can be up to 10 minutes long, so recording stopped there.")
}

/// The singer's takes, as the screens see them.
@MainActor @Observable
final class TakeLibrary {
    /// The longest take, in seconds. Four voices of this length still fit in memory, because sound is read at 48 kHz at most.
    nonisolated static let longestTake = 600.0

    private(set) var takes: [Take] = []
    private var importing = 0
    var isImporting: Bool { importing > 0 }
    var selection: Take.ID?
    var problem: Problem?
    let store: TakeStore
    @ObservationIgnored private var listening: [Take.ID: Task<Listening.Result, Never>] = [:]
    @ObservationIgnored private var unsaved: [Take.ID: Task<Void, Never>] = [:]

    init(store: TakeStore) {
        self.store = store
        reload()
    }

    var selected: Take? { takes.first { $0.id == selection } }

    var isShowingProblem: Bool {
        get { problem != nil }
        set { if !newValue { problem = nil } }
    }

    func reload() {
        takes = store.load()
        for take in takes where take.duration == nil { measure(take) }
    }

    /// Adds a take that a recording or import has just written.
    func add(_ take: Take) {
        takes.removeAll { $0.id == take.id }
        takes.append(take)
        takes.sort { $0.createdAt > $1.createdAt }
        selection = take.id
    }

    func importFile(_ url: URL) async {
        importing += 1
        defer { importing -= 1 }
        do {
            let store = store
            add(try await Task.detached(priority: .userInitiated) { try await AudioImporter.importFile(url, into: store) }.value)
        } catch AudioImporter.Failure.tooLong {
            problem = .tooLong
        } catch AudioImporter.Failure.noSound {
            problem = .noSound
        } catch {
            problem = .notCopied
        }
    }

    func rename(_ take: Take, to name: String) {
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty, name != take.name else { return }
        change(take.id) { $0.name = name }
    }

    /// Call only after the singer has confirmed.
    func delete(_ take: Take) {
        do {
            unsaved.removeValue(forKey: take.id)?.cancel()
            // Exports can hold this take, and the singer was told that everything made from it goes.
            Exporter.removeAll()
            try store.delete(take)
            takes.removeAll { $0.id == take.id }
            if selection == take.id { selection = nil }
        } catch { problem = .notDeleted }
    }

    /// Changes a take and saves it at once. There is no Save button. While a finger moves a slider, `isDone` is false:
    /// the change is heard, and written down when the finger lifts, or when it rests for a second. VoiceOver never says that it
    /// has let go.
    func change(_ id: Take.ID, isDone: Bool = true, _ edit: (inout Take) -> Void) {
        guard let i = takes.firstIndex(where: { $0.id == id }) else { return }
        edit(&takes[i])
        unsaved.removeValue(forKey: id)?.cancel()
        if isDone { return save(id) }
        unsaved[id] = Task { [weak self] in
            try? await Task.sleep(for: .seconds(1))
            if !Task.isCancelled { self?.unsaved[id] = nil; self?.save(id) }
        }
    }

    /// Writes down what is still waiting, before the app may be closed.
    func saveChanges() {
        let waiting = unsaved
        unsaved = [:]
        for (id, task) in waiting { task.cancel(); save(id) }
    }

    private func save(_ id: Take.ID) {
        guard let take = takes.first(where: { $0.id == id }) else { return }
        do { try store.save(take) } catch { problem = .notSaved }
    }

    /// What is heard in a take: from the last time, or by listening now. When the singer leaves and comes back in the
    /// middle, the same listening goes on.
    func analysis(of take: Take, audio: AudioSamples) async -> Analysis {
        if let running = listening[take.id] { return await running.value.analysis }
        let store = store
        let task = Task.detached(priority: .userInitiated) {
            if let known = store.analysis(of: take) { return Listening.Result(analysis: known, isWorthKeeping: false) }
            return await Listening.listen(to: audio)
        }
        listening[take.id] = task
        let heard = await task.value
        listening[take.id] = nil
        // A take that was deleted meanwhile must not come back. A failed save only means listening again next time.
        if heard.isWorthKeeping, takes.contains(where: { $0.id == take.id }) {
            await Task.detached(priority: .utility) { try? store.save(heard.analysis, of: take) }.value
            // It may have been deleted while this was written.
            if !takes.contains(where: { $0.id == take.id }) { try? store.delete(take) }
        }
        return heard.analysis
    }

    /// Copies a song to a take, and reads its chords and where the take lies in it.
    func addSong(_ url: URL, to take: Take, audio: AudioSamples, notes: [SungNote]) async -> SongReading? {
        let store = store, name = url.deletingPathExtension().lastPathComponent
        do {
            return try await Task.detached(priority: .userInitiated) {
                let file = try await AudioImporter.importSong(url, to: take, in: store)
                let read = Listening.read(try AudioImporter.read(file), name: name, for: audio, notes: notes)
                try store.save(read, of: take)
                return read
            }.value
        } catch AudioImporter.Failure.tooLong {
            problem = .songTooLong
        } catch AudioImporter.Failure.noSound {
            problem = .noSound
        } catch {
            problem = .notCopied
        }
        return nil
    }

    /// Reads the length of a take that 0.3.0 left or that was recovered.
    private func measure(_ take: Take) {
        guard let url = try? store.audioURL(of: take) else { return }
        Task {
            let length = await Task.detached(priority: .utility) { AudioImporter.duration(of: url) }.value
            if let length { change(take.id) { $0.duration = length } }
        }
    }
}
