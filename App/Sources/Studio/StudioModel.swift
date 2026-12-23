import Observation
import VoxCore

/// The open take: its sound, its outline and its player.
@MainActor @Observable
final class StudioModel {
    enum Phase { case opening, ready, unreadable }

    private(set) var phase = Phase.opening
    private(set) var waveform = Waveform(step: 0.01, levels: [])
    let player = TakePlayer()

    func open(_ take: Take, in store: TakeStore) async {
        guard phase == .opening else { return }
        let opened = await Task.detached(priority: .userInitiated) { () -> (AudioSamples, Waveform)? in
            guard let audio = try? AudioImporter.read(store.audioURL(of: take)) else { return nil }
            return (audio, Waveform(audio.mono(), sampleRate: audio.sampleRate))
        }.value
        guard let (audio, outline) = opened else { phase = .unreadable; return }
        waveform = outline
        player.load(RecordedSound(audio))
        phase = .ready
    }
}
