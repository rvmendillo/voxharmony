import Observation
import VoxCore

/// The open take: its sound, what was heard in it, its harmony voices and its player.
@MainActor @Observable
final class StudioModel {
    enum Phase { case opening, ready, unreadable }

    private(set) var phase = Phase.opening
    private(set) var waveform = Waveform(step: 0.01, levels: [])
    /// Nil while the app is still listening.
    private(set) var analysis: Analysis?
    /// The planned notes of the voices that can be heard now.
    private(set) var voices: [[PlannedNote]] = []
    /// True while new voices are being made.
    private(set) var isSinging = false
    let player = TakePlayer()

    @ObservationIgnored private(set) var mixer: Mixer?
    @ObservationIgnored private var audio: AudioSamples?
    @ObservationIgnored private var shifter: VoiceShifter?
    @ObservationIgnored private var take: Take?
    /// What the voices are made from, or will be in a moment.
    @ObservationIgnored private var arrangement: Arrangement?
    @ObservationIgnored private var stop: StopSign?

    func open(_ take: Take, in library: TakeLibrary) async {
        guard phase == .opening else { return }
        self.take = take
        let store = library.store
        let opened = await Task.detached(priority: .userInitiated) { () -> (AudioSamples, Waveform)? in
            guard let audio = try? AudioImporter.read(store.audioURL(of: take)) else { return nil }
            return (audio, Waveform(audio.mono(), sampleRate: audio.sampleRate))
        }.value
        guard let (audio, outline) = opened else { phase = .unreadable; return }
        self.audio = audio
        waveform = outline
        load(Mixer(lead: audio))
        phase = .ready
        analysis = await library.analysis(of: take, audio: audio)
        update(self.take ?? take)
    }

    /// Follows what the singer changed. New voices replace the old ones as soon as they are ready; the music goes on.
    func update(_ take: Take) {
        self.take = take
        guard let audio, let analysis else { player.set(MixControls([take.strips[0]])); return }
        let wanted = Arrangement(take, analysis)
        guard wanted != arrangement else {
            // While new voices are on their way, the old ones keep their own balance.
            if !isSinging { player.set(controls) }
            return
        }
        arrangement = wanted
        stop?.raise()
        stop = nil
        isSinging = false
        guard let wanted else {
            voices = []
            load(Mixer(lead: audio))
            return
        }
        let stop = StopSign(), known = shifter
        self.stop = stop
        isSinging = true
        Task {
            let made = await Task.detached(priority: .userInitiated) { () -> (VoiceShifter, [[PlannedNote]], [[Float]])? in
                let shifter = known ?? VoiceShifter(audio.mono(), sampleRate: audio.sampleRate, trace: analysis.trace)
                let plan = wanted.plan(analysis)
                guard let stems = VoiceRenderer.stems(plan, with: shifter, seed: wanted.seed, looseness: wanted.looseness, stop: stop) else { return nil }
                return (shifter, plan, stems)
            }.value
            guard let (shifter, plan, stems) = made, self.stop === stop else { return }
            self.shifter = shifter
            voices = plan
            isSinging = false
            load(Mixer(lead: audio, voices: stems))
        }
    }

    /// The balance as the singer set it, for the voices that are in the mixer.
    var controls: MixControls {
        let strips = take?.strips ?? [.lead]
        return MixControls(arrangement == nil ? [strips[0]] : strips)
    }

    private func load(_ mixer: Mixer) {
        self.mixer = mixer
        player.load(mixer, controls)
    }
}
