import AVFoundation
import Observation
import UIKit
import VoxCore

/// One time through a song: the music plays, the voice is recorded, and the notes are compared with the guide. The result is a
/// take like any other, with the song as a track under it (E11-REQ-07).
@MainActor @Observable
final class KaraokeSession {
    enum Phase: Equatable { case starting, singing, saving, refused, failed, empty, finished(Take, KaraokeScore?, [Problem]) }

    private(set) var phase = Phase.starting
    /// Place in the song that the singer hears, in seconds. Negative while the song waits.
    private(set) var time = -KaraokeSession.wait
    /// The line that is sung now. It changes far less often than the time, and so do the words on the screen.
    private(set) var line: Int?
    private(set) var levels: [Float] = []
    private(set) var heard: [HeardPitch] = []
    private(set) var points: Int?
    private(set) var hasHeadphones = true
    private(set) var isFilmStopped = false

    /// Silence before the song, to get ready.
    static let wait = 3.0

    let song: KaraokeSong
    let camera: (any Camera)?
    private let store: TakeStore
    private let original: URL
    private let audio: AudioSamples
    private let sound: SongSound
    private let microphone: any Microphone
    private let player: TakePlayer
    private let monitor: VoiceMonitor
    private let correction: Double
    let guide: PitchGuide?
    private var take: Take?
    private var filming: Filming?
    private var clock: (time: Double, position: Double)?
    private var ticker: Task<Void, Never>?
    private var observers: [any NSObjectProtocol] = []
    private var ticks = 0
    private var isFilmNoted = false
    private var problems: [Problem] = []
    private var heardUntil = 0.0
    /// When the last sound of the song was played.
    private var overSince: Date?
    /// How late sound left and came in while the song ran. When headphones are pulled out, the device answers for the next ones.
    private var delays = (output: 0.0, input: 0.0)

    /// `audio` is the song as it should be heard, and `original` its file.
    init(_ song: KaraokeSong, audio: AudioSamples, original: URL, store: TakeStore, microphone: any Microphone, camera: (any Camera)? = nil, monitor: VoiceMonitor = .off,
         player: TakePlayer? = nil, correction: Double = UserDefaults.standard.double(forKey: OverdubSession.correctionKey) / 1_000) {
        self.song = song; self.audio = audio; self.original = original; self.store = store; self.microphone = microphone; self.camera = camera
        self.monitor = monitor; self.correction = correction; self.player = player ?? TakePlayer(isWithRecording: true)
        sound = SongSound(audio, lead: Self.wait)
        guide = song.guideInUse
    }

    func begin(now: Date = Date()) async {
        guard phase == .starting, take == nil else { return }
        guard await microphone.askForAccess() else { phase = .refused; camera?.close(); return }
        do {
            NotificationCenter.default.post(name: .voxWillRecord, object: nil)
            let (take, url) = try store.prepare(name: song.title, origin: .recorded, fileExtension: "wav", now: now)
            self.take = take
            filming = Filming.start(camera, for: take, in: store)
            microphone.play(back: monitor)
            try microphone.start(writingTo: url)
            hasHeadphones = !AVAudioSession.sharedInstance().currentRoute.outputs.contains { [.builtInSpeaker, .builtInReceiver].contains($0.portType) }
            player.load(sound, MixControls([.lead]))
            player.play()
            guard player.isPlaying else { throw RecordingSession.Failure.couldNotStart }
            phase = .singing
            UIApplication.shared.isIdleTimerDisabled = true
            watchForInterruptions()
            ticker = Task { [weak self] in
                while !Task.isCancelled {
                    self?.tick()
                    try? await Task.sleep(for: .milliseconds(40))
                }
            }
        } catch {
            microphone.stop()
            player.pause()
            endFilm()
            discard()
            phase = .failed
        }
    }

    private func tick() {
        guard phase == .singing else { return }
        // The song is over, or something took the sound away.
        // What is heard at the end of the song is sung a moment later, with wireless headphones a good deal later.
        if !player.isPlaying, microphone.isRecording, player.position >= player.duration - 0.1 {
            let over = overSince ?? Date()
            overSince = over
            time = sound.songTime(player.duration) - max(0, delays.output - Date().timeIntervalSince(over))
            if guide != nil { listen() }
            if Date().timeIntervalSince(over) < delays.output + 0.3 { return }
            return stop()
        }
        guard microphone.isRecording, player.isPlaying else {
            problems.append(microphone.isOutOfSpace ? .deviceFull : .partKept)
            return stop()
        }
        if let now = player.clock { clock = now; measure() }
        if camera != nil { isFilmStopped = filming?.hasStopped ?? true }
        if !isFilmNoted, let take, let footage = filming?.footage(recordedFrom: microphone.startedAt, inputDelay: delays.input) {
            isFilmNoted = true
            try? store.note(footage, of: take)
        }
        time = sound.songTime(player.heardPosition)
        let now = song.lyrics?.index(at: time)
        if now != line { line = now }
        levels.append(microphone.level)
        if levels.count > 240 { levels.removeFirst(levels.count - 240) }
        guard let guide else { return }
        listen()
        ticks += 1
        if ticks % 25 == 0 { points = KaraokeScore(guide, heard: heard, until: time)?.points }
    }

    private func measure() { let session = AVAudioSession.sharedInstance(); delays = (session.outputLatency, session.inputLatency) }

    /// Reads the pitch of everything that came in since the last time, at the place of the song where it was sung.
    private func listen() {
        guard let clock, let newest = microphone.latest(LivePitch.window), newest.end > heardUntil else { return }
        let step = 0.03, fresh = heardUntil == 0 ? step : min(0.4, newest.end - heardUntil)
        guard let all = microphone.latest(LivePitch.window + fresh) else { return }
        let width = Int(LivePitch.window * all.sampleRate)
        var back = Double(Int(fresh / step)) * step
        while back >= 0 {
            let to = all.sound.count - Int(back * all.sampleRate)
            if to >= width {
                let sungAt = all.end - back - LivePitch.window / 2 - delays.input, place = clock.position + sungAt - clock.time - delays.output - correction
                heard.append(HeardPitch(time: sound.songTime(place), midi: LivePitch.read(Array(all.sound[to - width..<to]), sampleRate: all.sampleRate)))
            }
            back -= step
        }
        heardUntil = all.end
    }

    /// Ends the song. What was sung becomes a take.
    func stop() {
        guard phase == .singing, var take else { return }
        if let now = player.clock { clock = now; measure() }
        let delays = delays, began = microphone.startedAt, end = time, wasPlayedBack = microphone.isPlayingBack
        if camera != nil, filming?.hasStopped ?? true { problems.append(.filmStopped) }
        microphone.stop()
        player.pause()
        ticker?.cancel()
        observers.forEach { NotificationCenter.default.removeObserver($0) }
        observers = []
        UIApplication.shared.isIdleTimerDisabled = false
        guard let url = try? store.audioURL(of: take), WAVFile.holdsSound(url) else {
            endFilm()
            discard()
            phase = .empty
            return
        }
        _ = try? WAVFile.repair(url: url)
        take.duration = AudioImporter.duration(of: url)
        // As the singer heard it. Who heard nothing did not choose it.
        if wasPlayedBack { take.leadEffect = monitor.effect }
        // The voice is safe from here on, whatever happens to the song and the film.
        try? store.save(take)
        phase = .saving
        let clip = clock.flatMap { clock in
            began.flatMap { began in
                OverdubTiming(playedAt: clock.time, position: sound.songTime(clock.position), recordedAt: began, outputDelay: delays.output, inputDelay: delays.input, correction: correction)
                    .songClip(file: "", length: audio.duration)
            }
        }
        let score = guide.flatMap { KaraokeScore($0, heard: heard, until: end, songEnd: audio.duration) }
        take.points = score?.points
        Task {
            // The system lets the app put the song under the voice when the singer leaves right now.
            let work = UIApplication.shared.beginBackgroundTask()
            defer { UIApplication.shared.endBackgroundTask(work) }
            if let filming {
                take.footage = await filming.finish(recordedFrom: began, inputDelay: delays.input)
                if take.footage == nil, !problems.contains(.filmStopped) { problems.append(.filmStopped) }
            }
            camera?.close()
            // Who stops before the song begins has only sung without it.
            if let clip, clip.start < (take.duration ?? 0) {
                if let track = await copySong(clip, to: take) {
                    take.addTrack(track)
                    take.lyrics = song.lyrics?.isTimed == true ? song.lyrics?.moved(by: clip.start - clip.from) : nil
                    take.lyricsSong = track.clips.first.map { Take.LyricsSong($0) }
                } else { problems.append(.songMissing) }
            } else if clip == nil { problems.append(.songMissing) }
            do { try store.save(take) } catch { problems.append(.notSaved) }
            phase = .finished(take, score, problems)
        }
    }

    /// The take gets a copy of what was heard, so that it stays whole when the song is deleted.
    private func copySong(_ clip: Clip, to take: Take) async -> Track? {
        let store = store, audio = audio, original = original, isDown = song.isVoiceDown, title = song.title, sung = take.duration ?? 0
        return await Task.detached(priority: .userInitiated) {
            guard let new = try? store.newClip(of: take, fileExtension: isDown ? "wav" : original.pathExtension) else { return nil }
            do {
                if isDown { try WAVFile.write(audio, to: new.url) } else { try FileManager.default.copyItem(at: original, to: new.url) }
            } catch { try? FileManager.default.removeItem(at: new.url); return nil }
            var clip = clip
            clip.file = new.file
            // The song ends a moment after the singer did. The rest can be pulled out again.
            clip.length = min(clip.length, max(Clip.shortest, sung - clip.start))
            clip.fadeOut = min(0.5, clip.length / 4)
            return Track(name: title, clips: [clip], strip: Strip(level: 0.75))
        }.value
    }

    private func endFilm() {
        guard let camera else { return }
        if let filming { try? FileManager.default.removeItem(at: filming.file.url) }
        Task { _ = await camera.stop(); camera.close() }
    }

    /// A folder without any sound in it is no loss. One with sound always stays.
    private func discard() {
        if let take, let url = try? store.audioURL(of: take), !WAVFile.holdsSound(url) { try? store.delete(take) }
        take = nil
    }

    private func interrupt() {
        guard phase == .singing else { return }
        problems.append(.partKept)
        stop()
    }

    private func watchForInterruptions() {
        let center = NotificationCenter.default
        observers.append(center.addObserver(forName: AVAudioSession.interruptionNotification, object: nil, queue: .main) { [weak self] note in
            let began = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt == AVAudioSession.InterruptionType.began.rawValue
            if began { MainActor.assumeIsolated { self?.interrupt() } }
        })
    }
}
