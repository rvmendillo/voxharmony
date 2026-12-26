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

    /// The added tracks as the player has them, and the outlines of their recordings for drawing.
    let tracks = TrackRoom()
    /// Clicks on every beat, only for the ears.
    var isClicking = false { didSet { if isClicking != oldValue { play() } } }
    /// The beats of the click that the player has. A song for the chords can bring others.
    @ObservationIgnored private(set) var clicked: BeatGrid?
    @ObservationIgnored private weak var library: TakeLibrary?
    /// The added track that leads, as it was when its sound was read.
    private(set) var lead: Track?

    /// The mix that the player has, without the song. It changes only in `load`, so sound, names and balance always belong
    /// together. Exports use it.
    @ObservationIgnored private(set) var mixer: Mixer?
    private(set) var soundingStyle = Style.solo
    @ObservationIgnored private var sounding: Arrangement?
    /// Lead and voices, before the added tracks join.
    @ObservationIgnored private var base: Mixer?
    /// The recording without voices.
    @ObservationIgnored private var plain: Mixer?
    /// The voices before these, for a singer who compares two styles. Only of short takes, because of their size.
    @ObservationIgnored private var earlier: (arrangement: Arrangement, style: Style, mixer: Mixer)?
    @ObservationIgnored private var guide: GuideSound.Song?
    /// Counts the wishes to play the song or not, because reading it takes a while and only the last wish counts.
    @ObservationIgnored private var songRequest = 0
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
        self.library = library
        if leaving.isUp {
            // Back again, for example after the recorder covered this screen. What was stopped starts anew.
            leaving = StopSign()
            shifter = nil
            arrangement = sounding
        }
        if phase == .opening || audio == nil { await read(take, library.store) }
        guard phase == .ready, let audio else { return }
        // Listening goes on when the singer leaves, and its result is kept for the next time.
        let leaving = leaving
        if analysis == nil {
            let lead = lead
            let heard = await library.analysis(of: take, audio: audio, lead: lead)
            // Another track may lead by now, and then this belongs to the old one.
            guard !leaving.isUp, self.audio == nil ? false : lead == self.lead else { return }
            analysis = heard
            song = library.store.song(of: take)
        }
        update(self.take ?? take)
        await renewSong(take, library.store)
    }

    /// An older build read the song, and kept nothing with which its chords could follow the tempo. It is heard once more.
    private func renewSong(_ take: Take, _ store: TakeStore) async {
        guard let old = song, old.evidence == nil, let url = store.songURL(of: take) else { return }
        let leaving = leaving
        guard let evidence = await Task.detached(priority: .utility, operation: { Listening.evidence(in: url) }).value,
              !leaving.isUp, song == old, var new = song else { return }
        new.add(evidence)
        song = new
        try? store.save(new, of: take)
        if let now = self.take { update(now) }
    }

    private func read(_ take: Take, _ store: TakeStore) async {
        let leaving = leaving, lead = take.leadTrack.flatMap { id in take.trackList.first { $0.id == id } }
        let opened = await Task.detached(priority: .userInitiated) { () -> (AudioSamples, Waveform, Mixer)? in
            guard var audio = try? AudioImporter.read(store.audioURL(of: take)) else { return nil }
            if let lead {
                let sound = TrackSound.make(lead, recordings: TrackRoom.recordings(of: [lead], take, store, sampleRate: audio.sampleRate), sampleRate: audio.sampleRate).lead()
                // An empty track would leave nothing to play.
                audio.channels = [sound.isEmpty ? [Float](repeating: 0, count: Int(audio.sampleRate)) : sound]
            }
            return (audio, Waveform(audio.voice(), sampleRate: audio.sampleRate), Mixer(lead: audio))
        }.value
        guard !leaving.isUp else { return }
        guard let (audio, outline, mixer) = opened else { phase = .unreadable; return }
        self.lead = lead
        self.audio = audio
        waveform = outline
        plain = mixer
        load(mixer, nil, .solo)
        updateTracks()
        phase = .ready
    }

    /// Another track leads now. Everything that came from the old one is made again.
    private func switchLead() {
        guard let take, let library else { return }
        stop?.raise()
        stop = nil
        isSinging = false
        (analysis, audio, shifter, arrangement, sounding, earlier) = (nil, nil, nil, nil, nil, nil)
        lead = take.leadTrack.flatMap { id in take.trackList.first { $0.id == id } }
        let wanted = lead
        Task {
            await read(take, library.store)
            // It may have changed again while this one was read, or the singer has left.
            guard !leaving.isUp, lead == wanted || self.take?.leadTrack == take.leadTrack else { return }
            await open(self.take ?? take, in: library)
        }
    }

    private func updateTracks() {
        guard let take, let library, let audio, base != nil else { return }
        tracks.update(take.trackList.filter { $0.id != take.leadTrack }, of: take, in: library.store, song: frame(take), sampleRate: audio.sampleRate) { [weak self] in self?.join() }
    }

    /// The song on paper: the lead, the harmonies that sound now, and the instruments.
    func score(_ take: Take) -> Score? {
        guard let analysis else { return nil }
        let voices = zip(soundingStyle.voices, voices).filter { $0.0.rule != .percussion }.map { (name: $0.0.name, notes: $0.1) }
        // Instruments keep the beat that the app gave them, also when nobody sang.
        let score = Score(title: take.name, lead: analysis.notes, voices: analysis.hasMelody ? voices : [], key: take.key(analysis), song: frame(take), hasBeat: beats(take) != nil || !analysis.hasMelody, tracks: take.trackList)
        return score.parts.isEmpty && !take.trackList.contains { $0.isPlayed } ? nil : score
    }

    /// Beats, chords and length of the song, for everything that the app plays itself.
    func frame(_ take: Take) -> SongFrame {
        SongFrame(beats: beats(take) ?? analysis?.beats, chords: chords.chords(take.chordChoice), length: take.songLength(waveform.duration))
    }

    /// The singer leaves. Nothing that nobody will hear is made any longer.
    func close() {
        leaving.raise()
        stop?.raise()
        isSinging = false
        tracks.close()
        player.pause()
    }

    /// Follows what the singer changed. New voices replace the old ones as soon as they are ready; the music goes on.
    func update(_ take: Take) {
        let nudge = self.take?.chordChoice?.nudge
        self.take = take
        let wantedLead = take.leadTrack.flatMap { id in take.trackList.first { $0.id == id } }
        if phase == .ready, wantedLead?.id != lead?.id || wantedLead?.clips != lead?.clips { return switchLead() }
        guard let audio, let analysis, let plain, !leaving.isUp else { updateTracks(); player.set(controls); return }
        let sheet = ChordSheet(take, analysis, song: song, before: chords)
        if sheet != chords { chords = sheet }
        // Tempo and chords can have changed, and beats and backings follow them.
        updateTracks()
        if isSongPlaying && nudge != take.chordChoice?.nudge || isClicking && clicked != beats(take) { play() }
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
            if base === plain { player.set(controls) } else { load(plain, nil, .solo) }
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
        return MixControls(take.strips, effects: [take.leadEffect, take.harmonyEffect], tracks: soundingTracks(take)).looping(take.loop, sampleRate: mixer?.sampleRate ?? 44_100)
    }

    /// The added tracks in the order in which the player has them. One that was removed a moment ago is silent at once and keeps
    /// its place, so that names and levels never move to a neighbour.
    func soundingTracks(_ take: Take) -> [Track] {
        tracks.order.map { id in take.trackList.first { $0.id == id } ?? Track(name: "Removed", strip: Strip(level: 0, isMuted: true)) }
    }

    private func load(_ mixer: Mixer, _ arrangement: Arrangement?, _ style: Style) {
        if let sounding, let old = base, waveform.duration < 180 { earlier = (sounding, soundingStyle, old) }
        base = mixer
        sounding = arrangement
        soundingStyle = arrangement == nil ? .solo : style
        voices = arrangement?.plan ?? []
        leadLine = arrangement.flatMap { made in analysis.map { made.leadLine($0) } } ?? .still
        join()
    }

    private func join() {
        guard let base else { return }
        let sounds = tracks.sounds
        mixer = sounds.isEmpty ? base : base.with(sounds)
        play()
    }

    /// Seconds of the whole song, for the timeline.
    var songLength: Double { max(1, take?.songLength(waveform.duration) ?? 0, mixer.map { Double($0.frameCount) / $0.sampleRate } ?? 0, waveform.duration) }

    /// Writes the voices that sound now as tracks of their own. Another track can lead then, and these stay (E09).
    func keepVoices(in library: TakeLibrary) async {
        guard let take, let base, !soundingStyle.voices.isEmpty else { return }
        let parts = soundingStyle.voices, strips = Array(take.strips.dropFirst()), store = library.store, rate = base.sampleRate
        guard take.trackList.count + parts.count <= Track.most else { library.problem = .tooManyTracks; return }
        let made = await Task.detached(priority: .userInitiated) { () -> [Track]? in
            var out: [Track] = [], written: [URL] = []
            for (i, part) in parts.enumerated() {
                let voice = base.voice(i)
                guard let new = try? store.newClip(of: take) else { return nil }
                written.append(new.url)
                guard (try? WAVFile.write(AudioSamples(sampleRate: rate, channels: [voice]), to: new.url)) != nil else {
                    // Half a choir helps nobody and would only fill the device.
                    written.forEach { try? FileManager.default.removeItem(at: $0) }
                    return nil
                }
                out.append(Track(name: part.name, clips: [Clip(file: new.file, start: 0, length: Double(voice.count) / rate)], strip: i < strips.count ? strips[i] : part.strip, effect: take.harmonyEffect))
            }
            return out
        }.value
        guard let made else { library.problem = .notCopied; return }
        library.change(take.id) { take in
            for track in made { take.addTrack(track) }
            take.styleID = Style.solo.id; take.adLibSeed = nil; take.beatbox = nil
        }
    }

    /// Hands the mix to the player, with the song when it should play along.
    private func play() {
        guard let mixer else { return }
        var sound: any PlayableSound = mixer
        if isSongPlaying, let guide, let song { sound = GuideSound(mixer, song: guide, offset: song.place.offset + (take?.chordChoice?.nudge ?? 0)) }
        clicked = isClicking ? take.flatMap { beats($0) } : nil
        if let clicked { sound = StudioSound(sound, beats: clicked, isClicking: true) }
        player.load(sound, controls)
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
        library.forgetSong(take.id, isRemoved: false)
        library.change(take.id, isUndoable: false) { take in
            var choice = take.chordChoice ?? ChordChoice()
            choice.source = .song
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
        library.forgetSong(take.id, isRemoved: true)
        update(library.takes.first { $0.id == take.id } ?? take)
    }

    /// Lets the song play along, or stops it.
    func playSong(_ isOn: Bool, in library: TakeLibrary) async {
        songRequest += 1
        let request = songRequest
        guard isOn != isSongPlaying, let take else { return }
        if isOn, guide == nil {
            guard let url = library.store.songURL(of: take) else { return }
            let read = await Task.detached(priority: .userInitiated) {
                (try? AudioImporter.read(url)).map { GuideSound.Song(Listener.analysisSound($0)) }
            }.value
            guard request == songRequest, let read else { return }
            guide = read
        }
        isSongPlaying = isOn
        play()
    }
}
