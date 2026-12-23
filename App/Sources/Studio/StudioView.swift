import SwiftUI
import VoxCore

/// One take, open for listening and arranging.
struct StudioView: View {
    let take: Take
    @Environment(TakeLibrary.self) private var library
    @State private var model = StudioModel()

    var body: some View {
        Group {
            switch model.phase {
            case .opening:
                ProgressView("Opening the take")
            case .unreadable:
                ContentUnavailableView("This take cannot be opened", systemImage: "waveform.slash",
                                       description: Text("Its sound file is damaged or missing."))
            case .ready:
                VStack(spacing: 16) {
                    WaveformView(waveform: model.waveform, position: model.player.position) { model.player.seek(to: $0) }
                        .frame(minHeight: 120, maxHeight: 280)
                    TransportBar(player: model.player)
                }
                .padding(16)
                .frame(maxHeight: .infinity, alignment: .top)
            }
        }
        .navigationTitle(take.name)
        .navigationBarTitleDisplayMode(.inline)
        .task { await model.open(take, in: library.store) }
        .onDisappear { model.player.pause() }
    }
}

/// Play, pause, back to the start, and the time.
struct TransportBar: View {
    let player: TakePlayer

    var body: some View {
        HStack(spacing: 20) {
            Button { player.seek(to: 0) } label: { Image(systemName: "backward.end.fill").frame(width: 44, height: 44) }
                .accessibilityLabel("Back to the start")
            Button { player.isPlaying ? player.pause() : player.play() } label: {
                Image(systemName: player.isPlaying ? "pause.fill" : "play.fill")
                    .font(.title2)
                    .foregroundStyle(.white)
                    .frame(width: 60, height: 60)
                    .background(Theme.button, in: Circle())
            }
            .accessibilityLabel(player.isPlaying ? "Pause" : "Play")
            .accessibilityIdentifier("play")
            Spacer()
            Text("\(Format.clock(player.position)) / \(Format.clock(player.duration))")
                .font(.body.monospacedDigit())
                .foregroundStyle(Theme.secondary)
                .accessibilityLabel("Position")
                .accessibilityValue("\(Format.spoken(player.position)) of \(Format.spoken(player.duration))")
                .accessibilityIdentifier("time")
        }
        .foregroundStyle(Theme.indigo)
    }
}
