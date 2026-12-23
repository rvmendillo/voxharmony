import SwiftUI
import VoxCore

/// Takes the music out of the app.
struct ExportSheet: View {
    let title: String
    let names: [String]
    var tracks: [String] = []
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
                    row(.stems, "Stems as WAV", "You and each voice in a file of its own, without effects", "square.stack.3d.up")
                } footer: {
                    Text(isSilent ? "Everything is muted, so there is nothing to export."
                         : "Muted voices are left out. A file leaves this device only when you share it.")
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
        .disabled(running != nil || isSilent)
        .accessibilityIdentifier("export-\(kind.rawValue)")
    }

    private func export(_ kind: Exporter.Kind) {
        running = kind
        let mixer = mixer, controls = controls, names = names, tracks = tracks, title = title, stop = StopSign()
        self.stop = stop
        Task {
            let result = await Task.detached(priority: .userInitiated) {
                Result { try Exporter.export(kind, mixer, controls, names: names, tracks: tracks, title: title, to: Exporter.freshFolder(), stop: stop) }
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

/// The system's own sheet for sending and saving files.
struct ShareSheet: UIViewControllerRepresentable {
    let urls: [URL]
    func makeUIViewController(context: Context) -> UIActivityViewController { UIActivityViewController(activityItems: urls, applicationActivities: nil) }
    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}
