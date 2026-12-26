import SwiftUI
import UniformTypeIdentifiers
import VoxCore

/// The songs to sing to.
struct KaraokeView: View {
    @Environment(TakeLibrary.self) private var library
    @Environment(\.dismiss) private var dismiss
    @State private var songs: SongLibrary
    @State private var path: [KaraokeSong.ID] = []
    @State private var isChoosing = false
    @State private var deleting: KaraokeSong?

    init(root: URL) { _songs = State(initialValue: SongLibrary(root: root)) }

    var body: some View {
        NavigationStack(path: $path) {
            List {
                Section {
                    Button { isChoosing = true } label: {
                        if songs.isImporting { HStack { ProgressView(); Text("Importing") } } else { Label("Add a song", systemImage: "plus") }
                    }
                    .buttonStyle(MainButtonStyle())
                    .disabled(songs.isImporting)
                    .accessibilityIdentifier("add-song")
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets())
                } footer: { Quiet("Any sound file or video on this device. Songs from a streaming service are locked and cannot be used.") }
                if songs.songs.isEmpty {
                    ContentUnavailableView("No songs yet", systemImage: "music.mic", description: Text("Add an instrumental, or a song whose singer you want to turn down."))
                        .listRowBackground(Color.clear)
                } else {
                    Section(titled: "Your songs") {
                        ForEach(songs.songs) { song in
                            NavigationLink(value: song.id) { row(song) }
                                .accessibilityIdentifier("song")
                                .swipeActions { Button("Delete", systemImage: "trash") { deleting = song }.tint(Theme.stopButton) }
                                .contextMenu { Button("Delete", systemImage: "trash", role: .destructive) { deleting = song } }
                        }
                    }
                    .listRowBackground(Theme.raised)
                }
            }
            .scrollContentBackground(.hidden)
            .background(Theme.surface)
            .navigationTitle("Karaoke")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("Done") { dismiss() } }
            .navigationDestination(for: KaraokeSong.ID.self) { id in
                SongPage(id: id, songs: songs) { take in
                    library.add(take)
                    dismiss()
                }
            }
        }
        .fileImporter(isPresented: $isChoosing, allowedContentTypes: [.audio, .movie]) { result in
            guard case .success(let url) = result else { return }
            Task { if let song = await songs.add(url) { path = [song.id] } }
        }
        .confirmationDialog("Delete this song?", isPresented: Binding { deleting != nil } set: { if !$0 { deleting = nil } }, titleVisibility: .visible, presenting: deleting) { song in
            Button("Delete “\(song.title)”", role: .destructive) { songs.delete(song) }
            Button("Cancel", role: .cancel) {}
        } message: { _ in Text("Its lyrics and its guide go too. Takes that you sang to it stay as they are.") }
        .alert(songs.problem?.title ?? "", isPresented: Binding { songs.problem != nil } set: { if !$0 { songs.problem = nil } }, presenting: songs.problem) { _ in
            Button("OK", role: .cancel) {}
        } message: { Text($0.message) }
    }

    private func row(_ song: KaraokeSong) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(song.title).foregroundStyle(Theme.ink)
            Text(([Format.clock(song.duration)] + (song.lyrics == nil ? [] : ["Lyrics"]) + (song.guide == nil ? [] : ["Guide"]) + (song.best.map { ["Best: \($0) points"] } ?? [])).joined(separator: " · "))
                .font(.caption).foregroundStyle(Theme.secondary)
        }
        .padding(.vertical, 4)
    }
}

/// Everything about one song, and the button to sing it.
struct SongPage: View {
    let id: KaraokeSong.ID
    let songs: SongLibrary
    /// Opens a finished take in the Studio.
    let open: (Take) -> Void
    @Environment(TakeLibrary.self) private var library
    @State private var isFilming = false
    @AppStorage("karaokeMonitor") private var monitor = VoiceMonitor.off
    @State private var stage: Stage?
    @State private var isPreparing = false
    @State private var isEditingWords = false
    @State private var isReadingWords = false
    @State private var isReadingGuide = false
    @State private var isRefused = false
    @State private var microphone = AppMicrophone.make(forSongs: true)
    @State private var camera = AppCamera.make()
    /// A take that is heard for the guide.
    @State private var isListening = false

    private struct Stage: Identifiable { let id = UUID(); let session: KaraokeSession }

    var body: some View {
        if let song = songs.song(id) {
            page(song)
        }
    }

    private func page(_ song: KaraokeSong) -> some View {
        List {
            Section {
                Button { sing(song) } label: {
                    if isPreparing { HStack { ProgressView().tint(.white); Text("Getting the song ready") } } else { Label("Sing", systemImage: "music.mic") }
                }
                .buttonStyle(MainButtonStyle())
                .disabled(isPreparing)
                .accessibilityIdentifier("sing")
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets())
            }
            Section {
                Toggle(isOn: $isFilming) { Label("Film yourself", systemImage: "video") }.accessibilityIdentifier("film-yourself")
                Toggle(isOn: Binding { song.isVoiceDown } set: { isOn in songs.change(id) { $0.isVoiceDown = isOn } }) { Label("Turn the singer down", systemImage: "person.wave.2") }
                    .disabled(!song.canLowerVoice)
                    .accessibilityIdentifier("voice-down")
                Picker(selection: $monitor) { ForEach(VoiceMonitor.allCases) { Text($0.rawValue).tag($0) } } label: { Label("Your voice in the headphones", systemImage: "headphones") }
                    .accessibilityIdentifier("monitor")
            } footer: {
                Quiet((song.canLowerVoice ? "Turning the singer down works on songs that have the singer in the middle. It can leave a trace, and take other sounds with it."
                      : "This song is the same on both sides, so its singer cannot be turned down.")
                     + " You hear your own voice only with wired headphones. Leave it off when a speaker is plugged in, because it would howl. The effect stays with the take and can be changed there.")
            }
            .listRowBackground(Theme.raised)
            words(song)
            guide(song)
        }
        .scrollContentBackground(.hidden)
        .background(Theme.surface)
        .navigationTitle(song.title)
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $isEditingWords) { LyricsEditor(song: song, songs: songs) }
        .fullScreenCover(item: $stage) { stage in
            KaraokeStage(session: stage.session, best: song.best) { take, score in
                songs.change(id) { $0.keep(score) }
                // It is in the list whether the singer opens it now or sings again.
                library.keep(take)
            } open: { take in
                self.stage = nil
                open(take)
            }
        }
        .alert("VoxHarmony cannot use the microphone.", isPresented: $isRefused) { Button("OK", role: .cancel) {} } message: { Text("Allow it in Settings to record.") }
    }

    private func words(_ song: KaraokeSong) -> some View {
        Section {
            Button { isEditingWords = true } label: {
                Label(song.lyrics == nil ? "Write or paste the lyrics" : song.lyrics?.isTimed == true ? "Lyrics, \(song.lyrics?.lines.count ?? 0) lines" : "Lyrics without times", systemImage: "text.quote")
            }
            .accessibilityIdentifier("lyrics")
            Button { isReadingWords = true } label: { Label("Import an .lrc or text file", systemImage: "square.and.arrow.down") }
                .fileImporter(isPresented: $isReadingWords, allowedContentTypes: [.text, UTType(filenameExtension: "lrc") ?? .text, .data]) { result in
                    if case .success(let url) = result { songs.readWords(url, for: id) }
                }
        } header: { Quiet("Lyrics") } footer: { Quiet("Lines light up when each of them has a time.") }
        .listRowBackground(Theme.raised)
    }

    private func guide(_ song: KaraokeSong) -> some View {
        Section {
            Menu {
                Button("From a MIDI file", systemImage: "music.note.list") { isReadingGuide = true }
                Menu("From one of your takes", systemImage: "waveform") {
                    ForEach(library.takes.prefix(40)) { take in
                        Button(take.name) { Task { await useTake(take) } }
                    }
                }
                if song.guide != nil { Button("Remove the guide", systemImage: "trash", role: .destructive) { songs.setGuide(nil, for: id) } }
            } label: { Label(isListening ? "Listening to the take" : song.guide.map { "Guide, \($0.notes.count) notes" } ?? "Add the melody", systemImage: "chart.xyaxis.line") }
                .disabled(isListening)
                .accessibilityIdentifier("guide")
                .fileImporter(isPresented: $isReadingGuide, allowedContentTypes: [.midi]) { result in
                    if case .success(let url) = result { songs.readGuide(url, for: id) }
                }
            if song.guide != nil {
                Stepper(value: Binding { song.guideNudge } set: { v in songs.change(id) { $0.guideNudge = (v * 20).rounded() / 20 } }, in: -max(60, song.duration)...max(60, song.duration), step: 0.05) {
                    Text("Starts \(song.guideNudge.formatted(.number.precision(.fractionLength(2)).sign(strategy: .always()))) s later")
                }
                .accessibilityIdentifier("guide-nudge")
                Button("First note at…") { isPlacing = true }
                    .popover(isPresented: $isPlacing) { PlaceGuide(song: song, songs: songs).presentationCompactAdaptation(.sheet) }
            }
        } header: { Quiet("Pitch guide and points") } footer: {
            Quiet("The guide shows the notes to sing and counts points. An octave higher or lower counts as right.")
        }
        .listRowBackground(Theme.raised)
    }

    @State private var isPlacing = false

    /// A take that was sung to this song knows where the song lies under it. Any other one starts at zero.
    private func useTake(_ take: Take) async {
        isListening = true
        defer { isListening = false }
        let store = library.store
        guard let audio = await Task.detached(priority: .userInitiated, operation: { try? AudioImporter.read(store.audioURL(of: take)) }).value else { songs.problem = .noSound; return }
        let analysis = await library.analysis(of: take, audio: audio)
        guard analysis.hasMelody else { songs.problem = .noMelody; return }
        // A karaoke take has the clip of its song. Any other one starts at zero.
        let title = songs.song(id)?.title, clips = take.trackList.flatMap(\.clips), own = take.lyricsSong.flatMap { mark in clips.first { $0.id == mark.clip } }
        songs.setGuide(PitchGuide(analysis.notes, under: own ?? take.trackList.first { $0.name == title }?.clips.first), for: id)
    }

    private func sing(_ song: KaraokeSong) {
        isPreparing = true
        Task {
            defer { isPreparing = false }
            guard await microphone.askForAccess() else { isRefused = true; return }
            guard let sound = await songs.sound(of: song), let url = try? songs.book.url(of: song) else { songs.problem = .noSound; return }
            stage = Stage(session: KaraokeSession(song, audio: sound, original: url, store: library.store, microphone: microphone, camera: isFilming ? camera : nil, monitor: monitor))
        }
    }
}

/// Puts the first note of the guide where the singer hears it.
private struct PlaceGuide: View {
    let song: KaraokeSong
    let songs: SongLibrary
    @Environment(\.dismiss) private var dismiss
    @State private var player = TakePlayer()
    @State private var isSilent = false

    var body: some View {
        VStack(spacing: 16) {
            if isSilent { Notice(symbol: "speaker.slash", text: "The song cannot be played.") }
            Text("Play the song. Tap the moment the melody begins.").font(.headline).multilineTextAlignment(.center).foregroundStyle(Theme.ink)
            TransportBar(player: player, notes: [], key: nil)
            Button("The melody begins now") {
                let now = player.heardPosition
                songs.change(song.id) { $0.beginGuide(at: now) }
                dismiss()
            }
            .buttonStyle(MainButtonStyle())
            .disabled(!player.isPlaying)
        }
        .padding(16)
        .frame(maxWidth: 560)
        .task { if let sound = await songs.sound(of: song) { player.load(SongSound(sound), MixControls([.lead])) } else { isSilent = true } }
        .onDisappear { player.pause() }
    }
}
