import SwiftUI
import VoxCore

/// One take, open for listening and arranging.
struct StudioView: View {
    let take: Take
    @Environment(TakeLibrary.self) private var library
    @State private var model = StudioModel()

    var body: some View {
        @Bindable var player = model.player
        Group {
            switch model.phase {
            case .opening:
                ProgressView("Opening the take")
            case .unreadable:
                ContentUnavailableView("This take cannot be opened", systemImage: "waveform.slash",
                                       description: Text("Its sound file is damaged or missing."))
            case .ready:
                VStack(spacing: 16) {
                    if (take.duration ?? 0) > TakeLibrary.longestTake + 1 {
                        Label("This take is longer than 10 minutes. The first 10 minutes are used.", systemImage: "scissors")
                            .font(.callout)
                            .foregroundStyle(Theme.secondary)
                    }
                    WaveformView(waveform: model.waveform, position: model.player.position) { model.player.seek(to: $0) }
                        .frame(minHeight: 120, maxHeight: 280)
                    TransportBar(player: model.player)
                }
                .padding(16)
                .frame(maxHeight: .infinity, alignment: .top)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Theme.surface)
        .navigationTitle(take.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if let url = try? library.store.audioURL(of: take) {
                ShareLink(item: url) { Label("Share original", systemImage: "square.and.arrow.up") }
            }
        }
        .alert("Sound could not start", isPresented: $player.hasFailed) {
            Button("OK", role: .cancel) {}
        } message: { Text("Another app or a call may be using it. Try again in a moment.") }
        .task { await model.open(take, in: library.store) }
        .onDisappear { model.player.pause() }
    }
}

/// Play, pause, back to the start, and the time.
struct TransportBar: View {
    let player: TakePlayer

    var body: some View {
        HStack(spacing: 16) {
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
        .padding(12)
        .background(.bar, in: RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous))
    }
}
