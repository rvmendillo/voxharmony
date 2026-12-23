import SwiftUI
import VoxCore

@main
struct VoxHarmonyApp: App {
    @State private var library = TakeLibrary.start(LaunchOptions.current)

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(library)
                .tint(Theme.indigo)
                .onOpenURL { url in Task { await library.importFile(url) } }
        }
    }
}

/// Takes on the left, the open take on the right. On a narrow screen the second slides over the first.
struct RootView: View {
    @Environment(TakeLibrary.self) private var library

    var body: some View {
        @Bindable var library = library
        NavigationSplitView {
            TakesView()
        } detail: {
            NavigationStack {
                if let take = library.selected {
                    StudioView(take: take).id(take.id)
                } else {
                    ContentUnavailableView("Choose a take", systemImage: "waveform", description: Text("Or record a new one."))
                }
            }
        }
        .alert(library.problem?.title ?? "", isPresented: $library.isShowingProblem, presenting: library.problem) { _ in
            Button("OK", role: .cancel) {}
        } message: { Text($0.message) }
    }
}
