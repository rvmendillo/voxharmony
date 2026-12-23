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
        guard let audio, let analysis else { player.set(controls); return }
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
            let made = await Task.detached(priority: .userInitiated) { () -> (VoiceShifter, [[PlannedNote]], Mixer)? in
                let shifter = known ?? VoiceShifter(audio.mono(), sampleRate: audio.sampleRate, trace: analysis.trace)
                guard let sung = wanted.sing(analysis, with: shifter, stop: stop) else { return nil }
                let lead = sung.lead.map { AudioSamples(sampleRate: audio.sampleRate, channels: [$0]) } ?? audio
                return (shifter, sung.plan, Mixer(lead: lead, voices: sung.stems))
            }.value
            guard let (shifter, plan, mixer) = made, self.stop === stop else { return }
            self.shifter = shifter
            voices = plan
            isSinging = false
            load(mixer)
        }
    }

    /// Balance and effects as the singer set them, for the voices that are in the mixer.
    var controls: MixControls {
        let strips = take?.strips ?? [.lead]
        return MixControls(arrangement == nil ? [strips[0]] : strips, effects: [take?.leadEffect, take?.harmonyEffect])
    }

    private func load(_ mixer: Mixer) {
        self.mixer = mixer
        player.load(mixer, controls)
    }
}
