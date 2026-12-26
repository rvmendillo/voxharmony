import SwiftUI
import UniformTypeIdentifiers
import VoxCore

/// The first screen: the brand, Record, Import and every take.
struct TakesView: View {
    @Environment(TakeLibrary.self) private var library
    @Environment(\.openURL) private var openURL
    @Environment(\.dynamicTypeSize) private var textSize
    /// Compact on a phone that is held sideways. There the takes would begin below the screen.
    @Environment(\.verticalSizeClass) private var height
    private var isLow: Bool { height == .compact }
    @State private var isRecording = false
    @State private var isRefused = false
    @State private var microphone = AppMicrophone.make()
    @State private var isChoosingFile = false
    @State private var renaming: Take?
    @State private var newName = ""
    @State private var deleting: Take?
    @State private var isShowingAbout = false
    @State private var isFilming = false
    @State private var isSinging = false
    @State private var songMicrophone = AppMicrophone.make(forSongs: true)
    @State private var camera = AppCamera.make()

    var body: some View {
        @Bindable var library = library
        List(selection: $library.selection) {
            Section {
                VStack(spacing: 16) {
                    if !isLow { BrandHeader() }
                    actions
                }
                .listRowInsets(EdgeInsets())
                .listRowBackground(Color.clear)
                .listRowSeparator(.hidden)
            }
            Section(titled: "Your takes") {
                if library.takes.isEmpty {
                    Text("Sing something. Your takes appear here.")
                        .foregroundStyle(Theme.secondary)
                        .listRowBackground(Theme.raised)
                }
                ForEach(library.takes) { take in
                    NavigationLink(value: take.id) { TakeRow(take: take) }
                        .listRowBackground(Theme.raised)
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
        .scrollContentBackground(.hidden)
        .background(Theme.surface)
        .navigationTitle("Takes")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            Button("About", systemImage: "info.circle") { isShowingAbout = true }.accessibilityIdentifier("about")
        }
        .sheet(isPresented: $isShowingAbout) { AboutView() }
        .fullScreenCover(isPresented: $isRecording) {
            RecorderView(store: library.store, microphone: microphone) { library.add($0) }
        }
        .fullScreenCover(isPresented: $isFilming) {
            RecorderView(store: library.store, microphone: songMicrophone, camera: camera) { library.add($0) }
        }
        .fullScreenCover(isPresented: $isSinging) { KaraokeView(root: library.store.root) }
        .alert("VoxHarmony cannot use the microphone.", isPresented: $isRefused) {
            Button("Open Settings") { if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) } }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Allow it in Settings to record. You can still import a file.")
        }
        .filePicker(isPresented: $isChoosingFile, types: [.audio, .movie]) { await library.importFile($0) }
        .alert("Rename take", isPresented: isPresented($renaming), presenting: renaming) { take in
            TextField("Name", text: $newName)
            Button("Save") { library.rename(take, to: newName) }
            Button("Cancel", role: .cancel) {}
        }
        .confirmationDialog("Delete this take?", isPresented: isPresented($deleting), titleVisibility: .visible, presenting: deleting) { take in
            Button("Delete “\(take.name)”", role: .destructive) { library.delete(take) }
            Button("Cancel", role: .cancel) {}
        } message: { take in
            Text(library.store.isFromEarlierVersion(take)
                 ? "The recording will be removed. Harmonies that version 0.3.0 made from it stay in the Files app."
                 : "The recording and everything made from it will be removed.")
        }
    }

    /// In the narrow column of an iPad, large letters need the room of the picture.
    @ViewBuilder private func word(_ title: String, systemImage: String) -> some View {
        if textSize.isAccessibilitySize, UIDevice.current.userInterfaceIdiom == .pad { Text(title) } else { Label(title, systemImage: systemImage) }
    }

    private var actions: some View {
        let row = isLow && !textSize.isAccessibilitySize ? AnyLayout(HStackLayout(spacing: 12)) : AnyLayout(VStackLayout(spacing: 12))
        return row {
            Button {
                Task { if await microphone.askForAccess() { isRecording = true } else { isRefused = true } }
            } label: { Label("Record", systemImage: "mic.fill") }
                .buttonStyle(MainButtonStyle())
                .accessibilityIdentifier("record")
            // Beside each other, but one under the other when the letters are large.
            let pair = textSize.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 12)) : AnyLayout(HStackLayout(spacing: 12))
            pair {
                Button { isSinging = true } label: { word("Karaoke", systemImage: "music.mic") }
                    .accessibilityIdentifier("karaoke")
                Button {
                    Task { if await songMicrophone.askForAccess() { isFilming = true } else { isRefused = true } }
                } label: { word("Video", systemImage: "video.fill") }
                    .accessibilityLabel("Record a video")
                    .accessibilityIdentifier("record-video")
            }
            .buttonStyle(SecondButtonStyle())
            // One word each, which must not be broken in the narrow column of an iPad.
            .lineLimit(1)
            .minimumScaleFactor(0.6)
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
        HStack(alignment: .top, spacing: 16) {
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
            VStack(alignment: .leading, spacing: 4) {
                Text(take.name).font(.body).foregroundStyle(Theme.ink)
                Text(details).font(.caption).foregroundStyle(Theme.secondary).accessibilityLabel(spokenDetails)
            }
        }
        .padding(.vertical, 4)
    }

    private var date: String { take.createdAt.formatted(.dateTime.day().month().year().hour().minute()) }
    private var details: String { date + (take.duration.map { " · " + Format.clock($0) } ?? "") + (take.points.map { " · \($0) points" } ?? "") }
    private var spokenDetails: String { date + (take.duration.map { ", " + Format.spoken($0) } ?? "") + (take.points.map { ", \($0) points" } ?? "") }
}
