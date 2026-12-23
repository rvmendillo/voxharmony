import Foundation
import Observation
import VoxCore

/// The open take: its sound, what was heard in it, its chords, its harmony voices and its player.
@MainActor @Observable
final class StudioModel {
    enum Phase { case opening, ready, unreadable }

    private(set) var phase = Phase.opening
    private(set) var waveform = Waveform(step: 0.01, levels: [])
    /// Nil while the app is still listening.
    private(set) var analysis: Analysis?
    /// What was read about the chords.
    private(set) var chords = ChordSheet()
    /// What was read in the song that the singer picked.
    private(set) var song: SongReading?
    private(set) var isReadingSong = false
    /// True while the song plays along, so that the singer hears whether both fit.
    private(set) var isSongPlaying = false
    /// The planned notes of the voices that can be heard now.
    private(set) var voices: [[PlannedNote]] = []
    /// True while new voices are being made.
    private(set) var isSinging = false
    /// Where Tune takes the lead that can be heard now.
    private(set) var leadLine = TuneLine.still
    /// Made when it is first needed: SwiftUI builds many models that it throws away at once.
    @ObservationIgnored private(set) lazy var player = TakePlayer()

    /// The mix that the player has, without the song. It changes only in `load`, so sound, names and balance always belong
    /// together. Exports use it.
    @ObservationIgnored private(set) var mixer: Mixer?
    private(set) var soundingStyle = Style.solo
    @ObservationIgnored private var sounding: Arrangement?
    /// The recording without voices.
    @ObservationIgnored private var plain: Mixer?
    /// The voices before these, for a singer who compares two styles. Only of short takes, because of their size.
    @ObservationIgnored private var earlier: (arrangement: Arrangement, style: Style, mixer: Mixer)?
    @ObservationIgnored private var guide: GuideSound.Song?
    @ObservationIgnored private var audio: AudioSamples?
    @ObservationIgnored private var shifter: Task<VoiceShifter, Never>?
    /// Raised when the singer leaves the take.
    @ObservationIgnored private var leaving = StopSign()
    @ObservationIgnored private var take: Take?
    /// What the voices are made from, or will be in a moment.
    @ObservationIgnored private var arrangement: Arrangement?
    @ObservationIgnored private var stop: StopSign?

    /// The beats in use.
    func beats(_ take: Take) -> BeatGrid? { take.beats(analysis, song: song) }

    func open(_ take: Take, in library: TakeLibrary) async {
        self.take = take
        if leaving.isUp {
            // Back again, for example after the recorder covered this screen. What was stopped starts anew.
            leaving = StopSign()
            shifter = nil
            arrangement = sounding
        }
        if phase == .opening { await read(take, library.store) }
        guard phase == .ready, let audio else { return }
        // Listening goes on when the singer leaves, and its result is kept for the next time.
        let leaving = leaving
        if analysis == nil {
            let heard = await library.analysis(of: take, audio: audio)
            guard !leaving.isUp else { return }
            analysis = heard
            song = library.store.song(of: take)
        }
        update(self.take ?? take)
    }

    private func read(_ take: Take, _ store: TakeStore) async {
        let leaving = leaving
        let opened = await Task.detached(priority: .userInitiated) { () -> (AudioSamples, Waveform, Mixer)? in
            guard let audio = try? AudioImporter.read(store.audioURL(of: take)) else { return nil }
            return (audio, Waveform(audio.voice(), sampleRate: audio.sampleRate), Mixer(lead: audio))
        }.value
        guard !leaving.isUp else { return }
        guard let (audio, outline, mixer) = opened else { phase = .unreadable; return }
        self.audio = audio
        waveform = outline
        plain = mixer
        load(mixer, nil, .solo)
        phase = .ready
    }

    /// The singer leaves. Nothing that nobody will hear is made any longer.
    func close() {
        leaving.raise()
        stop?.raise()
        isSinging = false
        player.pause()
    }

    /// Follows what the singer changed. New voices replace the old ones as soon as they are ready; the music goes on.
    func update(_ take: Take) {
        let nudge = self.take?.chordChoice?.nudge
        self.take = take
        guard let audio, let analysis, let plain, !leaving.isUp else { player.set(controls); return }
        let sheet = ChordSheet(take, analysis, song: song)
        if sheet != chords { chords = sheet }
        if isSongPlaying, nudge != take.chordChoice?.nudge { play() }
        let isFollowed = take.chordChoice?.isFollowed ?? true, style = take.style
        let wanted = Arrangement(take, analysis, chords: isFollowed ? sheet.chords(take.chordChoice) : [], beats: beats(take))
        guard wanted != arrangement || wanted == nil else {
            // Two styles can sing the same notes, and then only the names and the balance change.
            if !isSinging { soundingStyle = style }
            player.set(controls)
            return
        }
        arrangement = wanted
        stop?.raise()
        stop = nil
        isSinging = false
        guard let wanted else {
            if mixer === plain { player.set(controls) } else { load(plain, nil, .solo) }
            return
        }
        if wanted == sounding {
            soundingStyle = style
            player.set(controls)
            return
        }
        if let earlier, earlier.arrangement == wanted {
            load(earlier.mixer, wanted, style)
            return
        }
        player.set(controls)
        let stop = StopSign(), leaving = leaving
        self.stop = stop
        isSinging = true
        let shifter = shifter ?? Task.detached(priority: .userInitiated) {
            VoiceShifter(audio.voice(), sampleRate: audio.sampleRate, trace: analysis.trace, stop: leaving)
        }
        self.shifter = shifter
        Task {
            let shifter = await shifter.value
            let mixer = await Task.detached(priority: .userInitiated) { () -> Mixer? in
                guard !stop.isUp, !leaving.isUp, let sung = wanted.sing(analysis, with: shifter, stop: stop) else { return nil }
                let lead = sung.lead.map { AudioSamples(sampleRate: audio.sampleRate, channels: [$0]) } ?? audio
                return Mixer(lead: lead, voices: sung.stems)
            }.value
            guard let mixer, self.stop === stop, !stop.isUp else { return }
            isSinging = false
            load(mixer, wanted, self.take?.style ?? style)
        }
    }

    /// Balance and effects as the singer set them, for the voices that are in the mixer.
    var controls: MixControls {
        guard var take else { return MixControls([.lead]) }
        // The strips have to be those of the voices that sound, which may have an ad-lib or a beatbox less or more than wanted.
        take.styleID = soundingStyle.id
        take.adLibSeed = soundingStyle.voices.contains { $0.rule == .improvised } ? take.adLibSeed ?? 0 : nil
        take.beatbox = soundingStyle.voices.contains { $0.rule == .percussion } ? take.beatbox ?? "" : nil
        return MixControls(take.strips, effects: [take.leadEffect, take.harmonyEffect])
    }

    private func load(_ mixer: Mixer, _ arrangement: Arrangement?, _ style: Style) {
        if let sounding, let old = self.mixer, waveform.duration < 180 { earlier = (sounding, soundingStyle, old) }
        self.mixer = mixer
        sounding = arrangement
        soundingStyle = arrangement == nil ? .solo : style
        voices = arrangement?.plan ?? []
        leadLine = arrangement.flatMap { made in analysis.map { made.leadLine($0) } } ?? .still
        play()
    }

    /// Hands the mix to the player, with the song when it should play along.
    private func play() {
        guard let mixer else { return }
        if isSongPlaying, let guide, let song {
            player.load(GuideSound(mixer, song: guide, offset: song.place.offset + (take?.chordChoice?.nudge ?? 0)), controls)
        } else {
            player.load(mixer, controls)
        }
    }

    // MARK: The song for the chords

    /// Reads a song that the singer picked. Its chords are used at once.
    func pickSong(_ url: URL, in library: TakeLibrary) async {
        guard let take, let audio, let analysis, !isReadingSong else { return }
        isReadingSong = true
        defer { isReadingSong = false }
        await playSong(false, in: library)
        guard let read = await library.addSong(url, to: take, audio: audio, notes: analysis.notes) else { return }
        song = read
        guide = nil
        // A new song starts without the nudge and the changes that belonged to the old one.
        library.change(take.id) { take in
            var choice = take.chordChoice ?? ChordChoice()
            choice.source = .song; choice.nudge = 0; choice.removeEdits(in: .song)
            take.chordChoice = choice
        }
        update(library.takes.first { $0.id == take.id } ?? take)
    }

    func removeSong(in library: TakeLibrary) async {
        guard let take else { return }
        await playSong(false, in: library)
        do { try library.store.removeSong(of: take) } catch { library.problem = .notDeleted; return }
        song = nil
        guide = nil
        library.change(take.id) { take in
            guard var choice = take.chordChoice else { return }
            choice.source = nil; choice.nudge = 0; choice.removeEdits(in: .song)
            take.chordChoice = choice
        }
        update(library.takes.first { $0.id == take.id } ?? take)
    }

    /// Lets the song play along, or stops it.
    func playSong(_ isOn: Bool, in library: TakeLibrary) async {
        guard isOn != isSongPlaying, let take else { return }
        if isOn, guide == nil {
            guard let url = library.store.songURL(of: take) else { return }
            guide = await Task.detached(priority: .userInitiated) {
                (try? AudioImporter.read(url)).map { GuideSound.Song(Listener.analysisSound($0)) }
            }.value
            guard guide != nil else { return }
        }
        isSongPlaying = isOn
        play()
    }
}
