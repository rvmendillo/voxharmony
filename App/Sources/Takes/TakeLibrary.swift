import AVFoundation
import Observation
import VoxCore

/// Something the singer should know, in the words of EXPERIENCE.md.
struct Problem: Equatable {
    var title: String
    var message: String

    static let noSound = Problem(title: "Nothing imported", message: "That file has no sound VoxHarmony can read.")
    static let tooLong = Problem(title: "Nothing imported", message: "VoxHarmony works with takes of up to 10 minutes. Import a shorter part.")
    static let notCopied = Problem(title: "Nothing imported", message: "The sound could not be copied. Check the space on this device.")
    static let notSaved = Problem(title: "Not saved", message: "The change could not be saved. Check the space on this device.")
    static let notDeleted = Problem(title: "Not deleted", message: "The take could not be deleted. Try again.")
    static let notExported = Problem(title: "Not exported", message: "The file could not be written. There may be not enough space on this device.")
    static let interrupted = Problem(title: "Recording kept", message: "Recording stopped by a call or another app. The take so far is in your list.")
    static let fullLength = Problem(title: "Recording kept", message: "A take can be up to 10 minutes long, so recording stopped there.")
}

/// The singer's takes, as the screens see them.
@MainActor @Observable
final class TakeLibrary {
    /// The longest take, in seconds. Four voices of this length still fit in memory.
    nonisolated static let longestTake = 600.0

    private(set) var takes: [Take] = []
    private var importing = 0
    var isImporting: Bool { importing > 0 }
    var selection: Take.ID?
    var problem: Problem?
    let store: TakeStore
    @ObservationIgnored private var listening: [Take.ID: Task<Analysis, Never>] = [:]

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
            try store.delete(take)
            takes.removeAll { $0.id == take.id }
            if selection == take.id { selection = nil }
        } catch { problem = .notDeleted }
    }

    /// Changes a take and saves it at once. There is no Save button. While a finger moves a slider, `isDone` is false:
    /// the change is heard, and written down when the finger lifts.
    func change(_ id: Take.ID, isDone: Bool = true, _ edit: (inout Take) -> Void) {
        guard let i = takes.firstIndex(where: { $0.id == id }) else { return }
        edit(&takes[i])
        guard isDone else { return }
        do { try store.save(takes[i]) } catch { problem = .notSaved }
    }

    /// What is heard in a take: from the last time, or by listening now. When the singer leaves and comes back in the
    /// middle, the same listening goes on.
    func analysis(of take: Take, audio: AudioSamples) async -> Analysis {
        if let running = listening[take.id] { return await running.value }
        let store = store
        let task = Task.detached(priority: .userInitiated) {
            if let known = store.analysis(of: take) { return known }
            return await Listening.listen(to: audio)
        }
        listening[take.id] = task
        let heard = await task.value
        listening[take.id] = nil
        // A take that was deleted meanwhile must not come back. A failed save only means listening again next time.
        if takes.contains(where: { $0.id == take.id }), store.analysis(of: take) == nil { try? store.save(heard, of: take) }
        return heard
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
