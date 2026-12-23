import SwiftUI
import UniformTypeIdentifiers
import VoxCore

/// The first screen: the brand, Record, Import and every take.
struct TakesView: View {
    @Environment(TakeLibrary.self) private var library
    @State private var isRecording = false
    @State private var isChoosingFile = false
    @State private var renaming: Take?
    @State private var newName = ""
    @State private var deleting: Take?

    var body: some View {
        @Bindable var library = library
        List(selection: $library.selection) {
            Section {
                VStack(spacing: 16) {
                    BrandHeader()
                    actions
                }
                .listRowInsets(EdgeInsets())
                .listRowBackground(Color.clear)
                .listRowSeparator(.hidden)
            }
            Section("Your takes") {
                if library.takes.isEmpty {
                    Text("Sing something. Your takes appear here.")
                        .foregroundStyle(Theme.secondary)
                }
                ForEach(library.takes) { take in
                    NavigationLink(value: take.id) { TakeRow(take: take) }
                        .swipeActions {
                            Button("Delete", systemImage: "trash") { deleting = take }.tint(Theme.stopButton)
                            Button("Rename", systemImage: "pencil") { startRenaming(take) }.tint(Theme.button)
                        }
                        .contextMenu {
                            Button("Rename", systemImage: "pencil") { startRenaming(take) }
                            if let url = try? library.store.audioURL(of: take) {
                                ShareLink("Share original", item: url)
                            }
                            Button("Delete", systemImage: "trash", role: .destructive) { deleting = take }
                        }
                }
            }
        }
        .navigationTitle("Takes")
        .navigationBarTitleDisplayMode(.inline)
        .fullScreenCover(isPresented: $isRecording) { RecorderView(library: library) }
        .fileImporter(isPresented: $isChoosingFile, allowedContentTypes: [.audio, .movie]) { result in
            if case .success(let url) = result { Task { await library.importFile(url) } }
        }
        .alert("Rename take", isPresented: isPresented($renaming), presenting: renaming) { take in
            TextField("Name", text: $newName)
            Button("Save") { library.rename(take, to: newName) }
            Button("Cancel", role: .cancel) {}
        }
        .confirmationDialog("Delete this take?", isPresented: isPresented($deleting), titleVisibility: .visible, presenting: deleting) { take in
            Button("Delete “\(take.name)”", role: .destructive) { library.delete(take) }
            Button("Cancel", role: .cancel) {}
        } message: { _ in
            Text("The recording and everything made from it will be removed.")
        }
    }

    private var actions: some View {
        VStack(spacing: 12) {
            Button { isRecording = true } label: { Label("Record", systemImage: "mic.fill") }
                .buttonStyle(MainButtonStyle())
                .accessibilityIdentifier("record")
            Button { isChoosingFile = true } label: {
                if library.isImporting {
                    HStack { ProgressView(); Text("Importing") }
                } else {
                    Label("Import", systemImage: "square.and.arrow.down")
                }
            }
            .buttonStyle(SecondButtonStyle())
            .disabled(library.isImporting)
            .accessibilityIdentifier("import")
        }
    }

    private func startRenaming(_ take: Take) {
        newName = take.name
        renaming = take
    }

    private func isPresented(_ take: Binding<Take?>) -> Binding<Bool> {
        Binding { take.wrappedValue != nil } set: { if !$0 { take.wrappedValue = nil } }
    }
}

struct BrandHeader: View {
    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: "waveform.and.mic")
                .font(.system(size: 28, weight: .bold))
                .foregroundStyle(.white)
                .frame(width: 60, height: 60)
                .background(Theme.brand, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text("VOXHARMONY STUDIO")
                    .font(.caption2.bold())
                    .tracking(1.6)
                    .foregroundStyle(Theme.secondary)
                    .accessibilityLabel("VoxHarmony Studio")
                Text("Your voice. Your harmony language.")
                    .font(.title3.bold())
                    .foregroundStyle(Theme.ink)
                Text("by Rey")
                    .font(.caption.bold())
                    .foregroundStyle(Theme.indigo)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(16)
        .background(Theme.raised, in: RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous))
        .accessibilityElement(children: .combine)
    }
}

struct TakeRow: View {
    let take: Take

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: take.origin == .recorded ? "mic" : "square.and.arrow.down")
                .foregroundStyle(Theme.indigo)
                .frame(width: 28)
                .accessibilityLabel(take.origin == .recorded ? "Recorded" : "Imported")
            VStack(alignment: .leading, spacing: 2) {
                Text(take.name).font(.body).foregroundStyle(Theme.ink)
                Text(details).font(.caption).foregroundStyle(Theme.secondary).accessibilityLabel(spokenDetails)
            }
        }
        .padding(.vertical, 4)
    }

    private var date: String { take.createdAt.formatted(.dateTime.day().month().year().hour().minute()) }
    private var details: String { date + (take.duration.map { " · " + Format.clock($0) } ?? "") }
    private var spokenDetails: String { date + (take.duration.map { ", " + Format.spoken($0) } ?? "") }
}
