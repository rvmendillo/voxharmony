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
    /// Why an import failed, with the reason that the system gives.
    static func notImported(_ error: Error) -> Problem {
        if case AudioImporter.Failure.notOpened(let reason) = error {
            return Problem(title: "Nothing imported", message: "The file could not be opened. \(reason)")
        }
        return Problem(title: "Nothing imported", message: "\(notCopied.message) \(error.localizedDescription)")
    }
    static let notSaved = Problem(title: "Not saved", message: "The change could not be saved. Check the space on this device.")
    static let notDeleted = Problem(title: "Not deleted", message: "The take could not be deleted. Try again.")
    static let notExported = Problem(title: "Not exported", message: "The file could not be written. Try again.")
    static let noMIDI = Problem(title: "Nothing imported", message: "That file has no notes VoxHarmony can read.")
    static let tooManyTracks = Problem(title: "Nothing added", message: "A song can have up to \(Track.most) added tracks. Remove one first.")
    static let noMelody = Problem(title: "No guide", message: "No steady melody was found in that take.")
    static let noPicture = Problem(title: "No video", message: "The films of this take are missing or damaged.")
    static let noWords = Problem(title: "No lyrics", message: "That file has no words VoxHarmony can read.")
    static let noSpace = Problem(title: "Not exported", message: "Not enough space on this device.")
    static let interrupted = Problem(title: "Recording kept", message: "Recording stopped by a call or another app. The take so far is in your list.")
    static let deviceFull = Problem(title: "Recording kept", message: "The device is full, so recording stopped. What you sang until then is kept.")
    static let partKept = Problem(title: "Recording kept", message: "The music or the microphone was interrupted. What you sang until then is kept.")
    static let filmStopped = Problem(title: "The film is not complete", message: "The camera stopped before you did. Your whole recording is kept, with the part of the film that there is.")
    static let songMissing = Problem(title: "The song is not in the take", message: "Your voice is kept, but the song could not be copied. Check the space on this device.")
    static let filmInterrupted = Problem(title: "The video was interrupted", message: "Keep VoxHarmony open until the video is ready.")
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
    /// A sheet that lies over the first screen shows the problem itself.
    var isProblemShownInSheet = false
    let store: TakeStore
    @ObservationIgnored private var listening: [Take.ID: Task<Listening.Result, Never>] = [:]
    /// What Undo and Redo go back to, for every take that was changed since the app was opened.
    private var histories: [Take.ID: History] = [:]
    @ObservationIgnored private var unsaved: [Take.ID: Task<Void, Never>] = [:]

    init(store: TakeStore) {
        self.store = store
        store.tidy()
        reload()
    }

    var selected: Take? { takes.first { $0.id == selection } }

    var isShowingProblem: Bool {
        get { problem != nil && !isProblemShownInSheet }
        set { if !newValue { problem = nil } }
    }

    func reload() {
        takes = store.load()
        for take in takes where take.duration == nil { measure(take) }
    }

    /// Adds a take that a recording or import has just written, and opens it.
    func add(_ take: Take) {
        keep(take)
        selection = take.id
    }

    /// Adds a take to the list without opening it.
    func keep(_ take: Take) {
        takes.removeAll { $0.id == take.id }
        takes.append(take)
        takes.sort { $0.createdAt > $1.createdAt }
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
            problem = .notImported(error)
        }
    }

    func rename(_ take: Take, to name: String) {
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty, name != take.name else { return }
        change(take.id) { $0.name = name }
    }

    /// Call only after the singer has confirmed.
    func delete(_ take: Take) {
        let waiting = unsaved.removeValue(forKey: take.id)
        waiting?.cancel()
        do {
            // Exports can hold this take, and the singer was told that everything made from it goes.
            Exporter.removeAll()
            try store.delete(take)
            takes.removeAll { $0.id == take.id }
            histories[take.id] = nil
            if selection == take.id { selection = nil }
        } catch {
            // The take stays, and so does its last change.
            if waiting != nil { save(take.id) }
            problem = .notDeleted
        }
    }

    /// Changes a take and saves it at once. There is no Save button. While a finger moves a slider, `isDone` is false:
    /// the change is heard, and written down when the finger lifts, or when it rests for a second. VoiceOver never says that it
    /// has let go.
    func change(_ id: Take.ID, isDone: Bool = true, isUndoable: Bool = true, _ edit: (inout Take) -> Void) {
        guard let i = takes.firstIndex(where: { $0.id == id }) else { return }
        let before = takes[i]
        var after = before, history = histories[id] ?? History()
        edit(&after)
        if isUndoable, after != before || history.isMoving {
            history.willChange(before, isDone: isDone)
            histories[id] = history
        }
        if after != before { takes[i] = after }
        unsaved.removeValue(forKey: id)?.cancel()
        if isDone { return save(id) }
        unsaved[id] = Task { [weak self] in
            try? await Task.sleep(for: .seconds(1))
            if !Task.isCancelled { self?.settle(id) }
        }
    }

    /// A slider has rested for a second. The next change is one of its own for Undo.
    private func settle(_ id: Take.ID) {
        unsaved[id] = nil
        histories[id]?.rest()
        save(id)
    }

    func canUndo(_ id: Take.ID) -> Bool { histories[id]?.past.isEmpty == false }
    func canRedo(_ id: Take.ID) -> Bool { histories[id]?.future.isEmpty == false }

    /// Brings back the take as it was before the last change (E09-REQ-09).
    func undo(_ id: Take.ID) { step(id) { $0.undo($1) } }
    func redo(_ id: Take.ID) { step(id) { $0.redo($1) } }

    private func step(_ id: Take.ID, _ go: (inout History, Take) -> Take?) {
        guard let i = takes.firstIndex(where: { $0.id == id }), var history = histories[id], var other = go(&history, takes[i]) else { return }
        histories[id] = history
        // Measured by the app and not chosen, so it never goes back.
        other.duration = other.duration ?? takes[i].duration
        takes[i] = other
        unsaved.removeValue(forKey: id)?.cancel()
        save(id)
    }

    /// The song for the chords is a file, which Undo cannot bring back. So what belongs to it changes now and in every state
    /// that Undo and Redo know.
    func forgetSong(_ id: Take.ID, isRemoved: Bool) {
        let forget: (inout Take) -> Void = { $0.chordChoice?.forgetSong(isRemoved: isRemoved) }
        change(id, isUndoable: false, forget)
        if let now = takes.first(where: { $0.id == id }) { histories[id]?.rewrite(now, forget) }
    }

    /// False when the take was deleted while something was copied into it. Then the copy goes too, as the singer was told.
    private func isStillThere(_ take: Take) -> Bool {
        if takes.contains(where: { $0.id == take.id }) { return true }
        try? store.delete(take)
        return false
    }

    // MARK: Added tracks

    /// Copies the sound of a file into the take and adds a track with it.
    func addTrack(from url: URL, to id: Take.ID, at start: Double) async {
        guard let take = takes.first(where: { $0.id == id }) else { return }
        guard take.trackList.count < Track.most else { problem = .tooManyTracks; return }
        importing += 1
        defer { importing -= 1 }
        do {
            let store = store
            let clip = try await Task.detached(priority: .userInitiated) { try await AudioImporter.importClip(url, to: take, in: store, at: start) }.value
            let name = url.deletingPathExtension().lastPathComponent
            guard isStillThere(take) else { return }
            var isAdded = false
            change(id) { isAdded = $0.addTrack(Track(name: name.isEmpty ? "Sound" : name, clips: [clip])) }
            // Another import may have taken the last place.
            if !isAdded { problem = .tooManyTracks }
        } catch AudioImporter.Failure.tooLong {
            problem = .songTooLong
        } catch AudioImporter.Failure.noSound {
            problem = .noSound
        } catch {
            if isStillThere(take) { problem = .notImported(error) }
        }
    }

    /// Adds an instrument track for each part of a MIDI file (E10-REQ-11).
    func addMIDI(from url: URL, to id: Take.ID) {
        guard let take = takes.first(where: { $0.id == id }) else { return }
        let read: Data?
        do { read = try LocalCopy.data(of: url) } catch { problem = .notImported(error); return }
        guard let data = read, let file = try? MIDIFile(data), !file.parts.isEmpty else { problem = .noMIDI; return }
        let room = Track.most - take.trackList.count
        change(id) { take in
            for part in file.parts.prefix(max(0, room)) {
                take.addTrack(Track(name: part.name, strip: Strip(level: 0.7), part: InstrumentPart(program: part.program, isDrums: part.isDrums, notes: part.notes)))
            }
        }
        if file.parts.count > room { problem = .tooManyTracks }
    }

    /// Makes the harmonies from an added track. The first recording becomes a track, so that nothing is lost from the song.
    func lead(with track: UUID?, of id: Take.ID) {
        guard let take = takes.first(where: { $0.id == id }) else { return }
        guard let track else {
            change(id) { $0.leadWithFirst() }
            return
        }
        do {
            let source = try store.audioURL(of: take), file = Take.firstCopy + source.pathExtension.lowercased(), copy = try store.clipURL(file, of: take)
            let isThere = take.trackList.contains { $0.clips.contains { $0.file == file } }
            guard isThere || take.trackList.count < Track.most else { problem = .tooManyTracks; return }
            if !FileManager.default.fileExists(atPath: copy.path) {
                try FileManager.default.createDirectory(at: copy.deletingLastPathComponent(), withIntermediateDirectories: true)
                try FileManager.default.copyItem(at: source, to: copy)
            }
            guard let length = take.duration ?? AudioImporter.duration(of: copy) else { return }
            change(id) { take in
                if !isThere { take.addTrack(Track(name: "First take", clips: [Clip(file: file, start: 0, length: length, footage: take.footage)], strip: take.leadStrip ?? .lead)) }
                take.lead(with: track)
            }
        } catch { problem = .notCopied }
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
    ///
    /// `lead` is the added track that leads, when it is not the first recording.
    func analysis(of take: Take, audio: AudioSamples, lead: Track? = nil) async -> Analysis {
        if let lead {
            let store = store
            return await Task.detached(priority: .userInitiated) {
                if let known = store.analysis(of: take, lead: lead) { return known }
                let heard = await Listening.listen(to: audio)
                if heard.isWorthKeeping { try? store.save(heard.analysis, of: take, lead: lead) }
                return heard.analysis
            }.value
        }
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
            let read = try await Task.detached(priority: .userInitiated) { () async throws -> SongReading in
                let file = try await AudioImporter.importSong(url, to: take, in: store)
                do {
                    let read = Listening.read(try AudioImporter.read(file), name: name, for: audio, notes: notes)
                    try store.useSong(file, read, of: take)
                    return read
                } catch {
                    store.dropStagedSong(of: take)
                    throw error
                }
            }.value
            return isStillThere(take) ? read : nil
        } catch AudioImporter.Failure.tooLong {
            problem = .songTooLong
        } catch AudioImporter.Failure.noSound {
            problem = .noSound
        } catch {
            if isStillThere(take) { problem = .notImported(error) }
        }
        return nil
    }

    /// Reads the length of a take that 0.3.0 left or that was recovered.
    private func measure(_ take: Take) {
        guard let url = try? store.audioURL(of: take) else { return }
        Task {
            let length = await Task.detached(priority: .utility) { AudioImporter.duration(of: url) }.value
            if let length { change(take.id, isUndoable: false) { $0.duration = length } }
        }
    }
}
