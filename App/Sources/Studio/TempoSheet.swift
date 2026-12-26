import SwiftUI
import VoxCore

/// The tempo, tapped or typed, and where the bars begin.
struct TempoSheet: View {
    let player: TakePlayer
    let heard: BeatGrid?
    let inUse: BeatGrid?
    let choice: BeatChoice?
    /// Beats are kept on what is played in the recording or the song.
    let hasPlayers: Bool
    let choose: (BeatChoice?) -> Void
    @Environment(\.dismiss) private var dismiss
    @AppStorage(OverdubSession.correctionKey) private var correction = 0
    @State private var taps = TapTempo()
    @State private var start: ContinuousClock.Instant?

    private var tempo: Double { (inUse ?? heard)?.beatsPerMinute.rounded() ?? 100 }

    var body: some View {
        NavigationStack {
            List {
                Group {
                    Section {
                        VStack(spacing: 12) {
                            Text(inUse == nil ? "Free" : "\(Int(tempo)) BPM")
                                .font(.largeTitle.bold().monospacedDigit())
                                .foregroundStyle(Theme.ink)
                                .accessibilityIdentifier("tempo-value")
                            Text(explanation).font(.callout).foregroundStyle(Theme.secondary).multilineTextAlignment(.center)
                            Button { tap() } label: { Label("Tap the beat", systemImage: "hand.tap") }.buttonStyle(MainButtonStyle())
                            HStack(spacing: 12) {
                                Button("Half") { change { $0.change(.half) } }
                                Button("Double") { change { $0.change(.double) } }
                            }
                            .buttonStyle(SecondButtonStyle())
                        }
                        .frame(maxWidth: .infinity)
                        Stepper("Tempo", value: Binding { tempo } set: { bpm in change { $0.set(bpm) } }, in: BeatChoice.tempos, step: 1)
                    }
                    Section(titled: "Bars") {
                        Stepper("Beats in a bar: \(inUse?.beatsPerBar ?? 4)",
                                value: Binding { inUse?.beatsPerBar ?? 4 } set: { count in change { $0.beatsPerBar = count } }, in: 2...12)
                        Button("A bar starts at the playhead") { change { $0.downbeat = player.position } }
                    }
                    Section {
                        Stepper("Recordings \(correction == 0 ? "in time" : correction > 0 ? "\(correction) ms earlier" : "\(-correction) ms later")", value: $correction, in: -200...200, step: 5)
                    } footer: { Quiet("When a part that you sang over the music lies beside the beat, move the next ones here.") }
                    Section {
                        Button { player.isPlaying ? player.pause() : player.play() } label: {
                            Label(player.isPlaying ? "Pause" : "Play the take", systemImage: player.isPlaying ? "pause.fill" : "play.fill")
                        }
                        if choice != nil { Button("Use the beat of the singing") { choose(nil) } }
                    }
                }
                .listRowBackground(Theme.raised)
            }
            .scrollContentBackground(.hidden)
            .background(Theme.surface)
            .navigationTitle("Tempo")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("Done") { dismiss() } }
        }
        .presentationDetents([.medium, .large])
    }

    private var explanation: String {
        if choice?.beatsPerMinute != nil { return hasPlayers ? "Your tempo, kept on the players." : "Even beats at your tempo." }
        if inUse != nil { return "The beats follow your singing." }
        return "No steady beat was heard. Tap along, or set a tempo."
    }

    private func change(_ edit: (inout BeatChoice) -> Void) {
        var new = choice ?? BeatChoice(from: heard)
        edit(&new)
        choose(new)
    }

    private func tap() {
        let start = start ?? .now
        self.start = start
        let time = start.duration(to: .now).components
        guard let bpm = taps.tap(at: Double(time.seconds) + Double(time.attoseconds) * 1e-18) else { return }
        change { $0.tapped(bpm, at: player.isPlaying ? player.heardPosition : nil) }
    }
}
