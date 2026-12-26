import SwiftUI
import VoxCore

/// Where the chords come from: one of three progressions for the melody, the recording itself, or a song.
struct ChordsSheet: View {
    let take: Take
    let key: Key?
    let model: StudioModel
    let change: ((inout ChordChoice) -> Void) -> Void
    @Environment(TakeLibrary.self) private var library
    @Environment(\.dismiss) private var dismiss
    /// The source that is shown. A song can be shown before there is one, to pick it.
    @State private var shown: ChordSource?
    @State private var isPicking = false

    private var choice: ChordChoice { take.chordChoice ?? ChordChoice() }
    private var source: ChordSource { shown ?? model.chords.source(take.chordChoice) }

    var body: some View {
        NavigationStack {
            List {
                Group {
                    Section {
                        Picker("Chords from", selection: Binding { source } set: { choose($0) }) {
                            ForEach(ChordSource.allCases.filter { $0 != .recording || model.chords.has(.recording) }, id: \.self) { Text(Wording.name($0)).tag($0) }
                        }
                        .pickerStyle(.segmented)
                        .listRowInsets(EdgeInsets())
                        .listRowBackground(Color.clear)
                    }
                    switch source {
                    case .melody: melody
                    case .recording: recording
                    case .song: song
                    }
                    Section {
                        Toggle("Harmonies follow the chords", isOn: Binding { choice.isFollowed } set: { isOn in change { $0.isFollowed = isOn } })
                        if !choice.edits(source).isEmpty {
                            let source = source
                            Button("Remove my changes") { change { $0.removeEdits(in: source) } }
                        }
                    } footer: {
                        Quiet("Where a harmony would clash with the chord under a long note, it moves to the next note of the chord.")
                    }
                }
                .listRowBackground(Theme.raised)
            }
            .scrollContentBackground(.hidden)
            .background(Theme.surface)
            .navigationTitle("Chords")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("Done") { dismiss() } }
        }
        .presentationDetents([.medium, .large])
        .filePicker(isPresented: $isPicking, types: [.audio, .movie]) { await model.pickSong($0, in: library) }
        .onAppear { library.isProblemShownInSheet = true }
        .onDisappear { library.isProblemShownInSheet = false }
        .alert(library.problem?.title ?? "", isPresented: Binding { library.problem != nil } set: { if !$0 { library.problem = nil } }, presenting: library.problem) { _ in
            Button("OK", role: .cancel) {}
        } message: { Text($0.message) }
        .onDisappear { Task { await model.playSong(false, in: library) } }
    }

    private func choose(_ new: ChordSource) {
        shown = new
        if model.chords.has(new) { change { $0.source = new } }
    }

    // MARK: Melody and recording

    private var melody: some View {
        Section {
            ForEach(Array(model.chords.melody.progressions.enumerated()), id: \.offset) { i, progression in
                let isInUse = i == min(choice.progression, model.chords.melody.progressions.count - 1)
                Button {
                    change { $0.source = .melody; $0.progression = i }
                    model.player.play()
                } label: { row(progression.chords, confidence: progression.confidence, isInUse: isInUse) }
                    .accessibilityAddTraits(isInUse ? .isSelected : [])
                    .accessibilityIdentifier("progression-\(i)")
            }
        } footer: {
            Quiet("The numbers say how sure the app is. A melody alone allows several chords, so choose by ear. Tap a chord above the notes to change only that one.")
        }
    }

    private var recording: some View {
        Section {
            row(model.chords.recording ?? [], confidence: nil, isInUse: true)
        } footer: { Quiet("Heard in your recording.") }
    }

    /// The first chords, as a songbook would write them.
    private func row(_ chords: [ChordSpan], confidence: Double?, isInUse: Bool) -> some View {
        var changes: [Chord] = []
        for case let chord? in chords.map(\.chord) where chord != changes.last { changes.append(chord) }
        let names = changes.prefix(8).map { $0.name(in: key) }.joined(separator: "  "), spoken = changes.prefix(8).map { $0.spokenName(in: key) }.joined(separator: ", ")
        return HStack(spacing: 12) {
            Text(changes.count > 8 ? names + " …" : names)
                .foregroundStyle(Theme.ink)
                .accessibilityLabel(spoken)
            Spacer(minLength: 0)
            if let confidence { Text(Wording.percent(confidence)).foregroundStyle(Theme.secondary).monospacedDigit() }
            Image(systemName: "checkmark").foregroundStyle(Theme.indigo).opacity(isInUse ? 1 : 0).accessibilityHidden(true)
        }
        .frame(minHeight: 36)
    }

    // MARK: Song

    @ViewBuilder
    private var song: some View {
        if model.isReadingSong {
            Section {
                HStack(spacing: 12) {
                    ProgressView()
                    Text("Listening to the song").foregroundStyle(Theme.secondary)
                }
                .accessibilityElement(children: .combine)
            }
        } else if let song = model.song {
            let start = song.place.offset + choice.nudge, isSure = song.place.confidence >= SongAligner.Place.sure
            Section {
                row(model.chords.song ?? [], confidence: nil, isInUse: true)
                Toggle("Play the song too", isOn: Binding { model.isSongPlaying } set: { isOn in Task { await model.playSong(isOn, in: library); if isOn { model.player.play() } } })
                Stepper("Move by 0.1 s", onIncrement: { change { $0.nudge += 0.1 } }, onDecrement: { change { $0.nudge -= 0.1 } })
                Stepper("Move by 0.01 s", onIncrement: { change { $0.nudge += 0.01 } }, onDecrement: { change { $0.nudge -= 0.01 } })
                VStack(alignment: .leading, spacing: 4) {
                    Text("Your singing starts \(Wording.seconds(start)) into the song").foregroundStyle(Theme.ink)
                    CalmSlider(title: "Start of your singing", value: min(length(song), max(0, start)), range: 0...length(song), spoken: Wording.seconds) { new in
                        change { $0.nudge = new - song.place.offset }
                    }
                }
            } header: { Quiet(song.name) } footer: {
                Quiet(isSure ? "Your singing was found in this song." : "It is not clear where your singing belongs. Play the song too, and move it until both fit.")
            }
            Section {
                Button("Pick another song") { isPicking = true }
                Button("Remove the song", role: .destructive) { Task { shown = nil; await model.removeSong(in: library) } }
            }
        } else {
            Section {
                Button { isPicking = true } label: { Label("Pick a song", systemImage: "music.note.list") }
                    .accessibilityIdentifier("pick-song")
            } footer: {
                Quiet("The app reads the chords of the song and finds your singing in it. The song is never part of your mix or your exports.")
            }
        }
    }

    private func length(_ song: SongReading) -> Double { max(1, song.chords.last?.end ?? 1) }
}
