import SwiftUI
import VoxCore

/// Takes the music out of the app.
struct ExportSheet: View {
    let title: String
    let names: [String]
    var tracks: [String] = []
    var notes: Exporter.Notes?
    let mixer: Mixer
    let controls: MixControls
    @Environment(\.dismiss) private var dismiss
    @State private var running: Exporter.Kind?
    @State private var files: SharedFiles?
    @State private var problem: Problem?
    @State private var stop: StopSign?

    private struct SharedFiles: Identifiable {
        let id = UUID()
        let urls: [URL]
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    row(.m4a, "Mix as M4A", "Small and ready to send", "waveform")
                    row(.wav, "Mix as WAV", "Full quality", "waveform.badge.plus")
                    row(.stems, "Stems as WAV", "Every part in a file of its own, lined up and without effects", "square.stack.3d.up")
                } footer: {
                    Quiet(isSilent ? "Everything is muted, so there is nothing to export."
                         : "Muted voices are left out. A file leaves this device only when you share it.")
                }
                .listRowBackground(Theme.raised)
                if notes != nil {
                    Section(titled: "Notes") {
                        row(.pdf, "Score as PDF", "To print and sing from", "doc.richtext")
                        row(.musicxml, "Score as MusicXML", "For Sibelius, MuseScore and other notation programs", "music.quarternote.3")
                        row(.midi, "MIDI", "Notes, tempo and chords for any music program", "pianokeys")
                        row(.dawproject, "DAWproject", "Stems, notes, tempo and levels in one project", "slider.horizontal.below.square.filled.and.square")
                    }
                    .listRowBackground(Theme.raised)
                }
                Section(titled: "Go on in another program") {
                    ForEach(OtherProgram.all) { program in
                        DisclosureGroup(program.name) {
                            VStack(alignment: .leading, spacing: 8) {
                                ForEach(program.steps.indices, id: \.self) { i in Text("\(i + 1). \(program.steps[i])").font(.callout).foregroundStyle(Theme.ink) }
                                ForEach(program.kinds.filter { !$0.needsNotes || notes != nil }) { kind in
                                    Button("Export \(kind == .stems ? "stems" : kind == .musicxml ? "MusicXML" : kind == .dawproject ? "DAWproject" : "MIDI")") { export(kind) }
                                        .buttonStyle(SecondButtonStyle())
                                        .disabled(running != nil)
                                }
                            }
                            .padding(.vertical, 4)
                        }
                        .accessibilityIdentifier("program-\(program.id)")
                    }
                }
                .listRowBackground(Theme.raised)
            }
            .scrollContentBackground(.hidden)
            .background(Theme.surface)
            .navigationTitle("Export")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                Button(running == nil ? "Done" : "Cancel") { if let stop { stop.raise() } else { dismiss() } }
            }
        }
        .presentationDetents([.medium, .large])
        .interactiveDismissDisabled(running != nil)
        .sheet(item: $files, onDismiss: Exporter.removeAll) { ShareSheet(urls: $0.urls) }
        .alert(problem?.title ?? "", isPresented: Binding { problem != nil } set: { if !$0 { problem = nil } }, presenting: problem) { _ in
            Button("OK", role: .cancel) {}
        } message: { Text($0.message) }
    }

    private var isSilent: Bool { !names.indices.contains { controls.isAudible($0) } && !tracks.indices.contains { controls.isTrackAudible($0) } }

    private func row(_ kind: Exporter.Kind, _ name: String, _ detail: String, _ symbol: String) -> some View {
        Button { export(kind) } label: {
            HStack(spacing: 12) {
                Image(systemName: symbol).foregroundStyle(Theme.indigo).frame(width: 28)
                VStack(alignment: .leading, spacing: 4) {
                    Text(name).foregroundStyle(Theme.ink)
                    Text(detail).font(.caption).foregroundStyle(Theme.secondary)
                }
                Spacer()
                if running == kind { ProgressView() }
            }
            .frame(minHeight: 44)
        }
        .disabled(running != nil || (isSilent && !kind.needsNotes) || (isPaper(kind) && notes?.score.parts.isEmpty == true))
        .accessibilityIdentifier("export-\(kind.rawValue)")
    }

    /// Drums and backings have no staff.
    private func isPaper(_ kind: Exporter.Kind) -> Bool { kind == .pdf || kind == .musicxml }

    private func export(_ kind: Exporter.Kind) {
        running = kind
        let mixer = mixer, controls = controls, names = names, tracks = tracks, notes = notes, title = title, stop = StopSign()
        self.stop = stop
        Task {
            let result = await Task.detached(priority: .userInitiated) {
                Result { try Exporter.export(kind, mixer, controls, names: names, tracks: tracks, notes: notes, title: title, to: Exporter.freshFolder(), stop: stop) }
            }.value
            running = nil
            self.stop = nil
            switch result {
            case .success(let urls): files = SharedFiles(urls: urls)
            case .failure(is Exporter.Cancelled): break
            case .failure(let error): problem = Exporter.isFull(error) ? .noSpace : .notExported
            }
        }
    }
}

/// How a song gets into another program (E08-REQ-10). The steps use what these programs read, not their brands' files.
struct OtherProgram: Identifiable {
    let id: String, name: String, kinds: [Exporter.Kind], steps: [String]

    static let all = [
        OtherProgram(id: "bandlab", name: "BandLab", kinds: [.stems, .midi], steps: ["Export the stems.", "In BandLab, make a new project and import all the files. Each gets a track of its own.", "Every file starts at zero, so they are in time with each other.", "Set the tempo of the project to the one in VoxHarmony before you add loops."]),
        OtherProgram(id: "fl-studio", name: "FL Studio", kinds: [.stems, .midi], steps: ["Export the stems and the MIDI file.", "Drag the stems into the playlist, all to the very left.", "Use File, Import, MIDI file for the notes. The tempo comes with them."]),
        OtherProgram(id: "sibelius", name: "Sibelius", kinds: [.musicxml], steps: ["Export MusicXML.", "In Sibelius, choose File, Open, and pick the file.", "Voices, chords and syllables are there. Check the note values: a singer never sings them exactly."]),
        OtherProgram(id: "pro-tools", name: "Pro Tools", kinds: [.stems, .midi], steps: ["Export the stems and the MIDI file.", "Import the MIDI file first, and take its tempo map.", "Import the audio files to new tracks at the start of the session."]),
        OtherProgram(id: "cubase", name: "Cubase", kinds: [.dawproject, .stems, .midi], steps: ["Export the DAWproject.", "In Cubase 14 or later, choose File, Import, DAWproject.", "In an older Cubase, import the MIDI file and then the stems at the start of the project."]),
    ]
}

/// The system's own sheet for sending and saving files.
struct ShareSheet: UIViewControllerRepresentable {
    let urls: [URL]
    func makeUIViewController(context: Context) -> UIActivityViewController { UIActivityViewController(activityItems: urls, applicationActivities: nil) }
    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}
