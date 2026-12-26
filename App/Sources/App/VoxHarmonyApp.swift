import SwiftUI
import VoxCore

@main
struct VoxHarmonyApp: App {
    @State private var library = TakeLibrary.start(LaunchOptions.current)
    @Environment(\.scenePhase) private var phase

    init() { LocalCopy.removeAll() }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(library)
                .tint(Theme.indigo)
                .task { Exporter.removeAll() }
                .onChange(of: phase) { _, phase in if phase != .active { library.saveChanges() } }
                .onOpenURL { url in Task { await library.importFile(url) } }
        }
    }
}

/// Takes on the left, the open take on the right. On a narrow screen the second slides over the first.
struct RootView: View {
    @Environment(TakeLibrary.self) private var library
    /// An iPad held upright would hide the takes, and with them the first screen.
    @State private var columns = NavigationSplitViewVisibility.all
    /// The open take. It belongs to the choice in the list and not to the view that shows it.
    @State private var open: (id: Take.ID, model: StudioModel)?

    var body: some View {
        @Bindable var library = library
        NavigationSplitView(columnVisibility: $columns) {
            TakesView()
        } detail: {
            NavigationStack {
                if let take = library.selected, let open, open.id == take.id {
                    StudioView(take: take, model: open.model).id(take.id)
                } else if library.selected != nil {
                    ProgressView()
                } else {
                    ContentUnavailableView("Choose a take", systemImage: "waveform", description: Text("Or record a new one."))
                }
            }
        }
        .navigationSplitViewStyle(.balanced)
        .onChange(of: library.selection, initial: true) { _, id in
            open?.model.close()
            library.saveChanges()
            guard let id, let take = library.selected else { open = nil; return }
            let model = StudioModel()
            open = (id, model)
            Task {
                // Another take may have been chosen before this one began to open.
                guard self.open?.model === model else { return }
                await model.open(take, in: library)
            }
        }
        .alert(library.problem?.title ?? "", isPresented: $library.isShowingProblem, presenting: library.problem) { _ in
            Button("OK", role: .cancel) {}
        } message: { Text($0.message) }
    }
}
