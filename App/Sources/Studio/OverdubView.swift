import SwiftUI
import VoxCore

/// Sing another part while the song plays.
struct OverdubView: View {
    @State private var session: OverdubSession
    let finish: (Clip) -> Void
    let camera: (any Camera)?
    @State private var isReady: Bool
    @Environment(\.dismiss) private var dismiss

    init(session: OverdubSession, camera: (any Camera)? = nil, finish: @escaping (Clip) -> Void) {
        _session = State(initialValue: session)
        self.finish = finish
        self.camera = camera
        _isReady = State(initialValue: camera == nil)
    }

    var body: some View {
        if let camera, !isReady { FramingView(camera: camera) { isReady = true } } else { recorder }
    }

    private var recorder: some View {
        ZStack {
            Theme.surface.ignoresSafeArea()
            switch session.phase {
            case .refused: message("VoxHarmony cannot use the microphone.", "Allow it in Settings to record.")
            case .failed: message("Recording did not start.", "Another app may be using the microphone. Close it and try again.")
            case .empty: message("Nothing was recorded.", "Sing after the count-in, then tap Stop.")
            default: recording
            }
        }
        .task { await session.begin() }
        .onChange(of: session.phase) { _, phase in
            guard phase == .finished, let clip = session.clip else { return }
            finish(clip)
            dismiss()
        }
        .interactiveDismissDisabled()
    }

    private var recording: some View {
        VStack(spacing: 24) {
            Spacer()
            Text(session.phase == .recording ? Format.clock(session.time) : "Get ready")
                .font(.system(.largeTitle, design: .rounded).monospacedDigit().bold())
                .foregroundStyle(Theme.ink)
                .accessibilityIdentifier("overdub-time")
            if let camera { CameraPreview(camera: camera).clipShape(RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous)).accessibilityLabel("Camera picture") }
            LevelHistory(levels: session.levels).frame(height: camera == nil ? 120 : 48).accessibilityHidden(true)
            if !session.hasHeadphones {
                Notice(symbol: "headphones", text: "Use headphones. Without them the music gets into your recording.")
            }
            Text("Sing along. Your voice becomes a track of its own.").font(.callout).foregroundStyle(Theme.secondary).multilineTextAlignment(.center)
            Spacer()
            Button { session.stop() } label: { Label("Stop", systemImage: "stop.fill") }
                .buttonStyle(MainButtonStyle(fill: Theme.stopButton))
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
