import SwiftUI
import VoxCore

/// Records one take. Stop is the only action while recording.
struct RecorderView: View {
    let finish: (Take) -> Void
    let camera: (any Camera)?
    /// False while the singer looks for the right place in front of the camera.
    @State private var isReady: Bool
    @State private var session: RecordingSession
    /// Why the recording ended by itself. It is told here, before the recorder closes: while the screens change places behind it,
    /// the system can drop an alert.
    @State private var news: Problem?
    @Environment(\.dismiss) private var dismiss

    init(store: TakeStore, microphone: any Microphone, camera: (any Camera)? = nil, finish: @escaping (Take) -> Void) {
        self.finish = finish
        self.camera = camera
        _isReady = State(initialValue: camera == nil)
        _session = State(initialValue: RecordingSession(store: store, microphone: microphone, camera: camera))
    }

    var body: some View {
        if let camera, !isReady { FramingView(camera: camera) { isReady = true } } else { recorder }
    }

    private var recorder: some View {
        ZStack {
            Theme.surface.ignoresSafeArea()
            switch session.phase {
            case .failed, .refused:
                message("Recording did not start.", "Another app may be using the microphone. Close it and try again.")
            case .empty:
                message("Nothing was recorded.", "The microphone gave no sound. Try again.")
            default:
                recording
            }
        }
        .task { await session.start() }
        .onChange(of: session.phase) { _, phase in
            guard case .finished(let take, let problem) = phase else { return }
            if let problem { news = problem } else { close(take) }
        }
        .alert(news?.title ?? "", isPresented: Binding { news != nil } set: { if !$0 { news = nil } }, presenting: news) { _ in
            Button("OK", role: .cancel) { if case .finished(let take, _) = session.phase { close(take) } }
        } message: { Text($0.message) }
        .interactiveDismissDisabled()
    }

    /// The take is on disk since the recording ended, so nothing is lost when the app is closed before this.
    private func close(_ take: Take) {
        finish(take)
        dismiss()
    }

    private var recording: some View {
        VStack(spacing: 24) {
            Spacer()
            Text(Format.clock(session.time))
                .font(.system(.largeTitle, design: .rounded).monospacedDigit().bold())
                .foregroundStyle(Theme.ink)
                .accessibilityLabel("Recorded")
                .accessibilityValue(Format.spoken(session.time))
            if let camera { CameraPreview(camera: camera).clipShape(RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous)).accessibilityLabel("Camera picture") }
            if session.isFilmStopped { Notice(symbol: "video.slash", text: "The camera has stopped. Your voice is still being recorded.") }
            LevelHistory(levels: session.levels)
                .frame(height: camera == nil ? 120 : 48)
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
        .padding(16)
        .frame(maxWidth: 560)
    }

    private func message(_ title: String, _ text: String) -> some View {
        VStack(spacing: 16) {
            Image(systemName: "mic.slash").font(.largeTitle).foregroundStyle(Theme.indigo).accessibilityHidden(true)
            Text(title).font(.title2.bold()).foregroundStyle(Theme.ink)
            Text(text).foregroundStyle(Theme.secondary)
            Button("Close") { dismiss() }.buttonStyle(SecondButtonStyle())
        }
        .multilineTextAlignment(.center)
        .padding(16)
        .frame(maxWidth: 560)
    }
}

/// The microphone of the device, or a stand-in for tests and screenshots.
@MainActor
enum AppMicrophone {
    static func make(_ options: LaunchOptions = .current, forSongs: Bool = false) -> any Microphone {
        #if DEBUG || targetEnvironment(simulator)
        if options.demoMicrophone || options.refuseMicrophone || options.microphoneBreaks {
            let demo = DemoMicrophone()
            demo.allowsAccess = !options.refuseMicrophone
            demo.breaksAfter = options.microphoneBreaks ? 2 : nil
            return demo
        }
        #endif
        return forSongs ? SongMicrophone() : DeviceMicrophone()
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
