import SwiftUI
import VoxCore

/// One take, open for listening and arranging.
struct StudioView: View {
    private enum Sheet: Hashable, Identifiable {
        case key, tempo, chords, effects, export, record, film, video, notes
        /// One chord, at the moment that was tapped.
        case chord(Double)
        var id: Self { self }
    }

    /// Three views of the same song.
    private enum Room: String, CaseIterable, Identifiable {
        case voice = "Voice", tracks = "Tracks", score = "Score"
        var id: Self { self }
    }

    let take: Take
    @Environment(TakeLibrary.self) private var library
    let model: StudioModel
    @State private var window = TimeWindow()
    @State private var sheet: Sheet?
    @State private var room = Room.voice
    @State private var microphone = AppMicrophone.make(forSongs: true)
    @State private var camera = AppCamera.make()

    private var key: Key? { take.key(model.analysis) }
    private var beats: BeatGrid? { model.beats(take) }
    private var chords: [ChordSpan] { model.chords.chords(take.chordChoice) }
    private var runs: [ChordRun] { chords.runs(chosen: take.chordChoice?.edits(model.chords.source(take.chordChoice)) ?? []) }

    var body: some View {
        @Bindable var player = model.player
        Group {
            switch model.phase {
            case .opening:
                ProgressView("Opening the take")
            case .unreadable:
                ContentUnavailableView("This take cannot be opened", systemImage: "waveform.slash",
                                       description: Text("Its sound file is damaged or missing."))
            case .ready:
                VStack(spacing: 0) {
                    Picker("View", selection: $room) { ForEach(Room.allCases) { Text($0.rawValue).tag($0) } }
                        .pickerStyle(.segmented)
                        .padding(.horizontal, 16)
                        .padding(.top, 8)
                    GeometryReader { area in
                        switch room {
                        case .voice: studio(area.size)
                        case .tracks: tracks
                        case .score: paper
                        }
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Theme.surface)
        .navigationTitle(take.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            Button("Undo", systemImage: "arrow.uturn.backward") { library.undo(take.id) }.disabled(!library.canUndo(take.id)).accessibilityIdentifier("undo")
            Button("Redo", systemImage: "arrow.uturn.forward") { library.redo(take.id) }.disabled(!library.canRedo(take.id)).accessibilityIdentifier("redo")
            Menu {
                Button("Export", systemImage: "square.and.arrow.up") { sheet = .export }
                    .disabled(model.phase != .ready || model.analysis == nil || model.isSinging || model.tracks.isWorking)
                Button("Video", systemImage: "film") { model.player.pause(); sheet = .video }
                    .disabled(FilmPlan(take).tiles.isEmpty || model.phase != .ready || model.mixer == nil || model.isSinging || model.tracks.isWorking)
                if let url = try? library.store.audioURL(of: take) {
                    ShareLink(item: url) { Label("Share original", systemImage: "waveform") }
                }
            } label: { Label("Share", systemImage: "square.and.arrow.up") }
                .accessibilityIdentifier("share")
        }
        .alert("Sound could not start", isPresented: $player.hasFailed) {
            Button("OK", role: .cancel) {}
        } message: { Text("Another app or a call may be using it. Try again in a moment.") }
        .sheet(item: $sheet, content: open)
        // The desk in `RootView` opens and closes the take. Here SwiftUI may say goodbye to a view that stays.
        .onDisappear {
            model.player.pause()
            library.saveChanges()
        }
        .onChange(of: take) { _, take in model.update(take) }
    }

    /// Notes and transport stay in view while the rest scrolls: below them, or beside them where there is room.
    private func studio(_ size: CGSize) -> some View {
        let isWide = size.width >= 640
        let layout = isWide ? AnyLayout(HStackLayout(alignment: .top, spacing: 16)) : AnyLayout(VStackLayout(spacing: 16))
        return layout {
            VStack(spacing: 12) {
                NoteView(player: model.player, waveform: model.waveform, analysis: model.analysis, key: key, beats: beats,
                         style: model.soundingStyle, voices: model.voices, leadLine: model.leadLine, chords: runs, chooseChord: { sheet = .chord($0) }, window: $window)
                    .frame(minHeight: 120, maxHeight: isWide ? 460 : max(150, size.height * 0.4))
                TransportBar(player: model.player, notes: model.analysis?.notes ?? [], key: key)
            }
            ScrollView { controls }
                .frame(maxWidth: isWide ? max(280, size.width * 0.36) : .infinity)
        }
        .padding(16)
    }

    private var paper: some View {
        VStack(spacing: 12) {
            if let score = model.score(take), !score.parts.isEmpty {
                if !score.hasBeat { Notice(symbol: "metronome", text: "You sing freely, so the note values are rough. Set a tempo for a clearer score.") }
                ScoreView(score: score, song: model.frame(take), player: model.player)
            } else {
                ContentUnavailableView(model.analysis == nil ? "Listening to your melody" : "No notes to write down", systemImage: "music.note.list")
            }
            TransportBar(player: model.player, notes: [], key: key)
        }
        .padding(16)
    }

    private var tracks: some View {
        VStack(spacing: 12) {
            TracksView(take: take, model: model, beats: beats, window: $window, record: { sheet = .record }, film: { sheet = .film })
            TransportBar(player: model.player, notes: [], key: key)
        }
        .padding(16)
    }

    private var controls: some View {
        VStack(alignment: .leading, spacing: 12) {
            if (take.duration ?? 0) > TakeLibrary.longestTake + 5 {
                Notice(symbol: "scissors", text: "This take is longer than 10 minutes. The first 10 minutes are used.")
            }
            if let analysis = model.analysis {
                if !analysis.hasMelody {
                    Notice(symbol: "ear.trianglebadge.exclamationmark",
                           text: "No steady melody found. Try a take with one voice and little background sound.")
                } else {
                    if analysis.hasSeveralVoices {
                        Notice(symbol: "person.2.wave.2", text: "This take already has several voices. Harmonies work best with one.")
                    }
                }
                chips(analysis)
                if analysis.hasMelody {
                    Text("Style").font(.headline).foregroundStyle(Theme.ink).accessibilityAddTraits(.isHeader)
                    StyleGrid(selected: take.style, isSinging: model.isSinging) { style in
                        library.change(take.id) { $0.styleID = style.id }
                        // The music starts at once, and the voices join it when they are ready.
                        model.player.play()
                    }
                    ExtrasControl(take: take, hasBeat: beats != nil, player: model.player) { sheet = .tempo }
                }
                Text("Voices").font(.headline).foregroundStyle(Theme.ink).accessibilityAddTraits(.isHeader)
                VoiceStrips(style: take.style, strips: analysis.hasMelody ? take.strips : [take.strips[0]]) { i, isDone, edit in
                    library.change(take.id, isDone: isDone) { take in
                        guard take.strips.indices.contains(i) else { return }
                        edit(&take.strips[i])
                    }
                }
                if analysis.hasMelody, !take.style.voices.isEmpty { LoosenessControl(take: take) }
            } else {
                HStack(spacing: 12) {
                    ProgressView()
                    Text("Listening to your melody").foregroundStyle(Theme.secondary)
                }
                .accessibilityElement(children: .combine)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func changeChords(_ edit: (inout ChordChoice) -> Void) {
        library.change(take.id) { take in
            var choice = take.chordChoice ?? ChordChoice()
            edit(&choice)
            take.chordChoice = choice
        }
    }

    private func chips(_ analysis: Analysis) -> some View {
        let best = analysis.keys.first
        return FlowLayout(spacing: 8) {
            if analysis.hasMelody {
                Chip(label: "Key", symbol: "music.note", title: take.chosenKey?.name ?? best.map(Wording.key) ?? "Key",
                     detail: take.chosenKey == nil ? best.map { Wording.percent($0.confidence) } ?? "" : "",
                     isChosen: take.chosenKey != nil, isUnsure: take.chosenKey == nil && (best?.confidence ?? 0) < 0.5) { sheet = .key }
                    .accessibilityIdentifier("key")
                Chip(label: "Tempo", symbol: "metronome", title: Wording.beat(beats), isChosen: take.chosenBeat != nil) { sheet = .tempo }
                    .accessibilityIdentifier("tempo")
            }
            if analysis.hasMelody {
                Chip(label: "Chords", symbol: "pianokeys", title: "Chords", detail: Wording.name(model.chords.source(take.chordChoice))) { sheet = .chords }
                    .accessibilityIdentifier("chords")
            }
            // Always in its place, or the chips after it would jump away under a finger when the voices are ready.
            if analysis.hasMelody {
                Chip(label: "Harmony notes", symbol: "pianokeys", title: "Notes") { sheet = .notes }
                    .disabled(model.voices.isEmpty)
                    .opacity(model.voices.isEmpty ? 0.5 : 1)
                    .accessibilityIdentifier("harmony-notes")
            }
            Chip(label: "Effects", symbol: "wand.and.rays", title: "Effects", detail: Wording.effects(take)) { sheet = .effects }
                .accessibilityIdentifier("effects")
        }
    }

    @ViewBuilder
    private func overdub(_ camera: (any Camera)?) -> some View {
        if let mixer = model.mixer {
            OverdubView(session: OverdubSession(take, store: library.store, sound: StudioSound(mixer.copy(), beats: beats, isClicking: model.isClicking, countIn: true, from: model.player.position),
                                                controls: model.controls, microphone: microphone, camera: camera), camera: camera) { clip in
                library.change(take.id) { $0.addTrack(Track(name: "Part \(take.trackList.count + 1)", clips: [clip])) }
            }
        }
    }

    @ViewBuilder
    private func open(_ sheet: Sheet) -> some View {
        switch sheet {
        case .key:
            KeySheet(candidates: model.analysis?.keys ?? [], inUse: key, isChosen: take.chosenKey != nil) { key in
                library.change(take.id) { $0.chosenKey = key }
            }
        case .chords:
            ChordsSheet(take: take, key: key, model: model, change: changeChords)
        case .chord(let time):
            ChordEditor(time: time, chords: chords, runs: runs, options: model.chords.options(at: time, take.chordChoice, key: key), key: key) { chord, start, end in
                let source = model.chords.source(take.chordChoice)
                changeChords { $0.put(chord, from: start, to: end, in: source) }
                // The new chord is heard at once, from just before it.
                model.player.seek(to: max(0, start - 0.4))
                model.player.play()
            }
        case .effects:
            EffectsSheet(take: take, key: key, hasMelody: model.analysis?.hasMelody == true, isSinging: model.isSinging, player: model.player) { isDone, edit in
                library.change(take.id, isDone: isDone, edit)
            }
        case .notes:
            HarmonyRoll(take: take, model: model)
        case .record: overdub(nil)
        case .film: overdub(camera)
        case .video:
            if let mixer = model.mixer { VideoSheet(take: take, store: library.store, mixer: mixer, controls: model.controls, firstNote: model.analysis?.notes.first?.start) }
        case .export:
            if let mixer = model.mixer {
                ExportSheet(title: model.soundingStyle.voices.isEmpty ? take.name : "\(take.name) (\(model.soundingStyle.name))",
                            names: ["You"] + model.soundingStyle.voices.map(\.name), tracks: model.soundingTracks(take).map(\.name),
                            notes: model.score(take).map { score in
                                var voices = take
                                voices.styleID = model.soundingStyle.id
                                return Exporter.Notes(score: score, song: model.frame(take), tracks: model.soundingTracks(take), strips: voices.strips)
                            }, mixer: mixer, controls: model.controls)
            }
        case .tempo:
            TempoSheet(player: model.player, heard: take.heardBeats(model.analysis, song: model.song), inUse: beats, choice: take.chosenBeat, hasPlayers: model.song?.evidence != nil || model.analysis?.chordEvidence != nil) { choice in
                library.change(take.id) { $0.chosenBeat = choice }
            }
        }
    }
}

/// How closely the voices sing together.
struct LoosenessControl: View {
    let take: Take
    @Environment(TakeLibrary.self) private var library

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Together").font(.subheadline.weight(.semibold)).foregroundStyle(Theme.ink)
            HStack(spacing: 12) {
                Text("Tight").font(.caption).foregroundStyle(Theme.secondary).accessibilityHidden(true)
                CalmSlider(title: "Looseness", value: take.loosenessInUse, range: 0...1) { value in library.change(take.id) { $0.looseness = value } }
                Text("Loose").font(.caption).foregroundStyle(Theme.secondary).accessibilityHidden(true)
            }
        }
        .padding(12)
        .background(Theme.raised, in: RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous))
    }
}

/// A short explanation with a symbol.
struct Notice: View {
    let symbol: String
    let text: String

    var body: some View {
        Label { Text(text).foregroundStyle(Theme.ink) } icon: { Image(systemName: symbol).foregroundStyle(Theme.indigo) }
            .font(.callout)
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.raised, in: RoundedRectangle(cornerRadius: Theme.controlRadius, style: .continuous))
    }
}

/// Play, pause, back to the start, the time and the note that sounds.
struct TransportBar: View {
    let player: TakePlayer
    let notes: [SungNote]
    let key: Key?

    var body: some View {
        HStack(spacing: 16) {
            Button { player.seek(to: 0) } label: { Image(systemName: "backward.end.fill").frame(width: 44, height: 44) }
                .accessibilityLabel("Back to the start")
            Button { player.isPlaying ? player.pause() : player.play() } label: {
                Image(systemName: player.isPlaying ? "pause.fill" : "play.fill")
                    .font(.title2)
                    .foregroundStyle(.white)
                    .frame(width: 60, height: 60)
                    .background(Theme.button, in: Circle())
            }
            .accessibilityLabel(player.isPlaying ? "Pause" : "Play")
            .accessibilityIdentifier("play")
            Spacer(minLength: 0)
            VStack(alignment: .trailing, spacing: 4) {
                Text("\(Format.clock(player.position)) / \(Format.clock(player.duration))")
                    .font(.body.monospacedDigit())
                    .lineLimit(1)
                    .minimumScaleFactor(0.4)
                    .foregroundStyle(Theme.secondary)
                    .accessibilityLabel("Position")
                    .accessibilityValue("\(Format.spoken(player.position)) of \(Format.spoken(player.duration))")
                    .accessibilityIdentifier("time")
                if !notes.isEmpty {
                    // The note view speaks the note, so this line is only for the eyes.
                    Text(note).font(.headline).foregroundStyle(Theme.ink).accessibilityHidden(true)
                }
            }
        }
        .foregroundStyle(Theme.indigo)
        .padding(12)
        .background(.bar, in: RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous))
    }

    /// "mi · E4", or a dash between notes.
    private var note: String {
        guard let i = notes.index(at: player.position) else { return "–" }
        let name = PitchClass.fullName(notes[i].midi, in: key)
        guard let key else { return name }
        let next = i + 1 < notes.count ? notes[i + 1].midi : nil
        return "\(Solfege.syllable(notes[i].midi, in: key, next: next)) · \(name)"
    }
}
