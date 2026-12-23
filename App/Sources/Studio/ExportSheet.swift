import SwiftUI
import VoxCore

/// Takes the music out of the app.
struct ExportSheet: View {
    let title: String
    let names: [String]
    let mixer: Mixer
    let controls: MixControls
    @Environment(\.dismiss) private var dismiss
    @State private var running: Exporter.Kind?
    @State private var files: SharedFiles?
    @State private var hasFailed = false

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
                    Text("Muted voices are left out. A file leaves this device only when you share it.")
                }
                .listRowBackground(Theme.raised)
            }
            .scrollContentBackground(.hidden)
            .background(Theme.surface)
            .navigationTitle("Export")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("Done") { dismiss() } }
        }
        .presentationDetents([.medium, .large])
        .interactiveDismissDisabled(running != nil)
        .sheet(item: $files) { ShareSheet(urls: $0.urls) }
        .alert(Problem.notExported.title, isPresented: $hasFailed) {
            Button("OK", role: .cancel) {}
        } message: { Text(Problem.notExported.message) }
    }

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
        .disabled(running != nil)
        .accessibilityIdentifier("export-\(kind.rawValue)")
    }

    private func export(_ kind: Exporter.Kind) {
        running = kind
        let mixer = mixer, controls = controls, names = names, title = title
        Task {
            let urls = await Task.detached(priority: .userInitiated) {
                try? Exporter.export(kind, mixer, controls, names: names, title: title, to: Exporter.freshFolder())
            }.value
            running = nil
            if let urls, !urls.isEmpty { files = SharedFiles(urls: urls) } else { hasFailed = true }
        }
    }
}

/// The system's own sheet for sending and saving files.
struct ShareSheet: UIViewControllerRepresentable {
    let urls: [URL]
    func makeUIViewController(context: Context) -> UIActivityViewController { UIActivityViewController(activityItems: urls, applicationActivities: nil) }
    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}
