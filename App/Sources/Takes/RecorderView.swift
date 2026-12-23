import SwiftUI
import VoxCore

/// Records one take. Stop is the only action while recording.
struct RecorderView: View {
    let library: TakeLibrary
    @State private var session: RecordingSession
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL

    init(library: TakeLibrary) {
        self.library = library
        _session = State(initialValue: RecordingSession(store: library.store, microphone: Self.microphone()))
    }

    var body: some View {
        ZStack {
            Theme.surface.ignoresSafeArea()
            switch session.phase {
            case .refused: refused
            case .failed: failed
            default: recording
            }
        }
        .task { await session.start() }
        .onChange(of: session.phase) { _, phase in
            guard case .finished(let take, let problem) = phase else { return }
            library.add(take)
            library.problem = problem
            dismiss()
        }
        .interactiveDismissDisabled()
    }

    private var recording: some View {
        VStack(spacing: 24) {
            Spacer()
            Text(Format.clock(session.time))
                .font(.system(.largeTitle, design: .rounded).monospacedDigit().bold())
                .foregroundStyle(Theme.ink)
                .accessibilityLabel("Recorded")
                .accessibilityValue(Format.spoken(session.time))
            LevelHistory(levels: session.levels)
                .frame(height: 120)
                .accessibilityHidden(true)
            Text(session.isLoud ? "Loud. Move back a little." : "Sing the melody on its own.")
                .font(.callout)
                .foregroundStyle(session.isLoud ? Theme.danger : Theme.secondary)
                .multilineTextAlignment(.center)
            Spacer()
            Button { session.stop() } label: { Label("Stop", systemImage: "stop.fill") }
                .buttonStyle(MainButtonStyle(fill: Theme.stopButton))
                .disabled(session.phase != .recording)
                .accessibilityIdentifier("stop")
        }
        .padding(24)
        .frame(maxWidth: 560)
    }

    private var refused: some View {
        message("VoxHarmony cannot use the microphone.", "Allow it in Settings to record. You can still import a file.", "mic.slash") {
            Button("Open Settings") { if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) } }
                .buttonStyle(MainButtonStyle())
        }
    }

    private var failed: some View {
        message("Recording did not start.", "Another app may be using the microphone. Close it and try again.", "exclamationmark.triangle") { EmptyView() }
    }

    private func message(_ title: String, _ text: String, _ symbol: String, @ViewBuilder action: () -> some View) -> some View {
        VStack(spacing: 16) {
            Image(systemName: symbol).font(.largeTitle).foregroundStyle(Theme.indigo).accessibilityHidden(true)
            Text(title).font(.title2.bold()).foregroundStyle(Theme.ink)
            Text(text).foregroundStyle(Theme.secondary)
            action()
            Button("Close") { dismiss() }.buttonStyle(SecondButtonStyle())
        }
        .multilineTextAlignment(.center)
        .padding(24)
        .frame(maxWidth: 560)
    }

    private static func microphone() -> any Microphone {
        #if DEBUG || targetEnvironment(simulator)
        let options = LaunchOptions.current
        if options.demoMicrophone || options.refuseMicrophone {
            let demo = DemoMicrophone()
            demo.allowsAccess = !options.refuseMicrophone
            return demo
        }
        #endif
        return DeviceMicrophone()
    }
}

/// The last twelve seconds of loudness, moving to the left.
struct LevelHistory: View {
    let levels: [Float]

    var body: some View {
        Canvas { context, size in
            let step: CGFloat = 5, count = Int(size.width / step)
            for (i, level) in levels.suffix(count).reversed().enumerated() {
                let height = max(3, CGFloat(min(1, level)) * size.height)
                let bar = CGRect(x: size.width - CGFloat(i + 1) * step, y: (size.height - height) / 2, width: 3, height: height)
                context.fill(Path(roundedRect: bar, cornerRadius: 1.5), with: .color(level > 0.89 ? Theme.danger : Theme.lead))
            }
        }
    }
}
