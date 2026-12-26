import AVFoundation
import Observation
import UIKit
import VoxCore

/// Records a new track while the song plays (E09-REQ-13 to 17).
@MainActor @Observable
final class OverdubSession {
    enum Phase: Equatable { case starting, countIn, recording, saving, refused, failed, empty, finished }

    private(set) var phase = Phase.starting
    /// Place in the song, in seconds.
    private(set) var time = 0.0
    private(set) var levels: [Float] = []
    private(set) var clip: Clip?
    /// False when the music would come out of the speaker and into the microphone.
    private(set) var hasHeadphones = true

    /// Milliseconds that the singer found by ear. Positive when recordings come too late.
    nonisolated static let correctionKey = "recordingCorrection"

    private let take: Take
    private let store: TakeStore
    private let sound: StudioSound
    private let controls: MixControls
    private let microphone: any Microphone
    private let player: TakePlayer
    private let camera: (any Camera)?
    private var filming: Filming?
    private(set) var isFilmStopped = false
    /// Why it ended, when the singer did not end it, or what is missing.
    private(set) var problem: Problem?
    /// How late sound left and came in while the music ran. When headphones are pulled out, the device answers for the next ones.
    private var delays = (output: 0.0, input: 0.0)
    private let correction: Double
    private var file: (file: String, url: URL)?
    private var clock: (time: Double, position: Double)?
    private var ticker: Task<Void, Never>?
    private var observers: [any NSObjectProtocol] = []

    init(_ take: Take, store: TakeStore, sound: StudioSound, controls: MixControls, microphone: any Microphone, camera: (any Camera)? = nil, player: TakePlayer? = nil,
         correction: Double = UserDefaults.standard.double(forKey: OverdubSession.correctionKey) / 1_000) {
        self.take = take; self.store = store; self.sound = sound; self.controls = controls
        self.microphone = microphone; self.player = player ?? TakePlayer(isWithRecording: true); self.correction = correction
        self.camera = camera
    }

    private var isNoted = false
    private var start: Double { Double(sound.start) / sound.sampleRate }

    /// From the sound that the player pulls to the place in the song.
    private func place(_ position: Double) -> Double { position + start - Double(sound.lead) / sound.sampleRate }

    func begin() async {
        guard phase == .starting, file == nil else { return }
        guard await microphone.askForAccess() else { phase = .refused; camera?.close(); return }
        do {
            NotificationCenter.default.post(name: .voxWillRecord, object: nil)
            let new = try store.newClip(of: take)
            file = new
            filming = Filming.start(camera, for: take, in: store)
            try microphone.start(writingTo: new.url)
            hasHeadphones = !AVAudioSession.sharedInstance().currentRoute.outputs.contains { [.builtInSpeaker, .builtInReceiver].contains($0.portType) }
            // A loop would sing over itself.
            player.load(sound, controls.looping(nil, sampleRate: sound.sampleRate))
            player.play()
            guard player.isPlaying else { throw RecordingSession.Failure.couldNotStart }
            phase = .countIn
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
        guard phase == .countIn || phase == .recording else { return }
        // Without the music, for example after headphones were pulled out, nobody can sing in time.
        guard microphone.isRecording, player.isPlaying else {
            problem = microphone.isOutOfSpace ? .deviceFull : .partKept
            return stop()
        }
        measure()
        note()
        if camera != nil { isFilmStopped = filming?.hasStopped ?? true }
        // Measured once the music runs evenly, and again and again, because clocks of two devices can drift.
        if let now = player.clock { clock = now }
        time = place(player.position)
        if phase == .countIn, time >= start { phase = .recording }
        levels.append(microphone.level)
        if levels.count > 240 { levels.removeFirst(levels.count - 240) }
        if time >= TakeLibrary.longestTake { stop() }
    }

    /// Writes down where this part belongs, as soon as that is known. When the app is closed by force, it is found again.
    private func note() {
        guard !isNoted, let file, let clock, let started = microphone.startedAt, clock.position > 0 else { return }
        let timing = OverdubTiming(playedAt: clock.time, position: place(clock.position), recordedAt: started, outputDelay: delays.output, inputDelay: delays.input, correction: correction)
        guard var clip = timing.clip(file: file.file, length: TakeLibrary.longestTake, start: start), filming == nil || camera?.filmed != nil else { return }
        isNoted = true
        clip.footage = filming?.footage(recordedFrom: started, inputDelay: delays.input)
        try? store.note(running: clip, of: take)
    }

    /// Throws away what was sung since the start, because the singer asked for it, and counts in again.
    func startOver() async {
        guard phase == .countIn || phase == .recording else { return }
        phase = .starting
        ticker?.cancel()
        observers.forEach { NotificationCenter.default.removeObserver($0) }
        observers = []
        microphone.stop()
        player.pause()
        player.seek(to: 0)
        if let filming { _ = await filming.camera.stop(); try? FileManager.default.removeItem(at: filming.file.url) }
        if let file { try? FileManager.default.removeItem(at: file.url) }
        filming = nil; file = nil; clock = nil; problem = nil; levels = []; isFilmStopped = false; isNoted = false
        await begin()
    }

    private func measure() { let session = AVAudioSession.sharedInstance(); delays = (session.outputLatency, session.inputLatency) }

    /// Ends the recording and finds its place.
    func stop() {
        guard phase == .countIn || phase == .recording, let file else { return }
        if let now = player.clock { clock = now; measure() }
        let started = microphone.startedAt, delays = delays
        microphone.stop()
        player.pause()
        ticker?.cancel()
        observers.forEach { NotificationCenter.default.removeObserver($0) }
        observers = []
        UIApplication.shared.isIdleTimerDisabled = false
        _ = try? WAVFile.repair(url: file.url)
        guard WAVFile.holdsSound(file.url), let length = AudioImporter.duration(of: file.url), let clock, let started else {
            endFilm()
            discard()
            phase = .empty
            return
        }
        let timing = OverdubTiming(playedAt: clock.time, position: place(clock.position), recordedAt: started, outputDelay: delays.output, inputDelay: delays.input, correction: correction)
        clip = timing.clip(file: file.file, length: length, start: start)
        guard clip != nil else { endFilm(); phase = .empty; return }
        if camera != nil, filming?.hasStopped ?? true { problem = problem ?? .filmStopped }
        guard let filming else { camera?.close(); phase = .finished; return }
        phase = .saving
        Task {
            clip?.footage = await filming.finish(recordedFrom: started, inputDelay: delays.input)
            if clip?.footage == nil { problem = problem ?? .filmStopped }
            camera?.close()
            phase = .finished
        }
    }

    private func endFilm() {
        guard let camera else { return }
        if let filming { try? FileManager.default.removeItem(at: filming.file.url) }
        Task { _ = await camera.stop(); camera.close() }
    }

    /// A recording without sound is no loss. One with sound stays in the folder of the take.
    private func discard() {
        if let file, !WAVFile.holdsSound(file.url) { try? FileManager.default.removeItem(at: file.url) }
    }

    private func watchForInterruptions() {
        let center = NotificationCenter.default
        observers.append(center.addObserver(forName: AVAudioSession.interruptionNotification, object: nil, queue: .main) { [weak self] note in
            let began = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt == AVAudioSession.InterruptionType.began.rawValue
            if began { MainActor.assumeIsolated { self?.problem = .partKept; self?.stop() } }
        })
    }
}
