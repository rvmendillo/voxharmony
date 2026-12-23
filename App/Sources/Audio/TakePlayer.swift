import AVFoundation
import Observation
import os
import VoxCore

/// Plays a sound from the playhead. The screen states a wish; the audio thread follows it without waiting.
@MainActor @Observable
final class TakePlayer {
    private(set) var isPlaying = false
    /// Seconds from the start of the take.
    private(set) var position = 0.0
    private(set) var duration = 0.0
    /// True when the last attempt to play failed.
    var hasFailed = false

    @ObservationIgnored private var engine: AVAudioEngine
    @ObservationIgnored private let deck = Deck()
    @ObservationIgnored private var node: AVAudioSourceNode?
    @ObservationIgnored private var sampleRate = 0.0
    @ObservationIgnored private var ticker: Task<Void, Never>?
    @ObservationIgnored private var observers: [any NSObjectProtocol] = []
    /// Keeps replaced sounds until the audio thread has let go of them, so it never frees memory.
    @ObservationIgnored private var recent: [any PlayableSound] = []

    init(engine: AVAudioEngine = AVAudioEngine()) {
        self.engine = engine
        watchTheSystem()
    }

    deinit {
        engine.stop()
        observers.forEach { NotificationCenter.default.removeObserver($0) }
    }

    /// Changes what is heard. The place and playing go on.
    func load(_ sound: any PlayableSound, _ controls: MixControls) {
        if sound.sampleRate != sampleRate { connect(at: sound.sampleRate) }
        if recent.last !== sound { recent.append(sound) }
        duration = Double(sound.frameCount) / sound.sampleRate
        deck.wish { $0.sound = sound; $0.controls = controls }
        // While the engine rests nobody reports, but nobody pulls either.
        if !engine.isRunning { deck.settle() }
        forgetOldSounds()
    }

    private func forgetOldSounds() {
        guard let inUse = deck.report().sound, let at = recent.lastIndex(where: { ObjectIdentifier($0) == inUse }) else { return }
        recent.removeFirst(at)
    }

    /// The place that the singer hears now. Headphones without a wire are late.
    var heardPosition: Double {
        guard isPlaying, !engine.isInManualRenderingMode else { return position }
        let session = AVAudioSession.sharedInstance()
        return max(0, position - session.outputLatency - session.ioBufferDuration)
    }

    /// Levels, places and switches. Heard with the next block.
    func set(_ controls: MixControls) { deck.wish { $0.controls = controls } }

    func play() {
        guard !isPlaying, duration > 0 else { return }
        if position >= duration - 0.02 { seek(to: 0) }
        do {
            if !engine.isInManualRenderingMode { try AudioSession.listen() }
            try engine.start()
        } catch {
            hasFailed = true
            return
        }
        isPlaying = true
        deck.wish { $0.isPlaying = true }
        ticker = Task { [weak self] in
            while !Task.isCancelled {
                self?.follow()
                try? await Task.sleep(for: .milliseconds(30))
            }
        }
    }

    func pause() {
        guard isPlaying else { return }
        let report = deck.report()
        if report.isCurrent { position = min(duration, Double(report.frame) / sampleRate) }
        isPlaying = false
        ticker?.cancel()
        deck.wish { $0.isPlaying = false }
        // Let the fade finish, then rest.
        Task {
            try? await Task.sleep(for: .milliseconds(100))
            if !isPlaying, !engine.isInManualRenderingMode { engine.pause() }
        }
    }

    func seek(to seconds: Double) {
        position = min(duration, max(0, seconds))
        let frame = Int((position * sampleRate).rounded())
        deck.wish { $0.jump += 1; $0.jumpFrame = frame }
    }

    private func follow() {
        forgetOldSounds()
        let report = deck.report()
        guard isPlaying, report.isCurrent else { return }
        if report.reachedEnd {
            pause()
            position = duration
        } else {
            position = min(duration, Double(report.frame) / sampleRate)
        }
    }

    private func startOver() {
        pause()
        engine = AVAudioEngine()
        node = nil
        if sampleRate > 0 { connect(at: sampleRate) }
        seek(to: position)
    }

    private func connect(at rate: Double) {
        let wasRunning = engine.isRunning
        engine.stop()
        if let node { engine.detach(node) }
        guard let format = AVAudioFormat(standardFormatWithSampleRate: rate, channels: 2) else { return }
        let node = Self.makeNode(deck, format)
        engine.attach(node)
        engine.connect(node, to: engine.mainMixerNode, format: format)
        self.node = node
        sampleRate = rate
        if wasRunning { try? engine.start() }
    }

    /// Outside the main actor, because the block runs on the audio thread.
    private nonisolated static func makeNode(_ deck: Deck, _ format: AVAudioFormat) -> AVAudioSourceNode {
        AVAudioSourceNode(format: format) { silence, _, count, list -> OSStatus in
            let buffers = UnsafeMutableAudioBufferListPointer(list)
            guard buffers.count == 2,
                  let left = buffers[0].mData?.assumingMemoryBound(to: Float.self),
                  let right = buffers[1].mData?.assumingMemoryBound(to: Float.self) else { return noErr }
            deck.render(count: Int(count), left: left, right: right)
            silence.pointee = false
            return noErr
        }
    }

    /// Pulling out headphones stops the sound, and so do a call and a new recording.
    private func watchTheSystem() {
        let center = NotificationCenter.default
        observers.append(center.addObserver(forName: .voxWillRecord, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.pause() }
        })
        // After a crash of the system's audio service every audio object is dead and has to be made again.
        observers.append(center.addObserver(forName: AVAudioSession.mediaServicesWereResetNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.startOver() }
        })
        observers.append(center.addObserver(forName: AVAudioSession.routeChangeNotification, object: nil, queue: .main) { [weak self] note in
            let reason = note.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt
            if reason == AVAudioSession.RouteChangeReason.oldDeviceUnavailable.rawValue { MainActor.assumeIsolated { self?.pause() } }
        })
        observers.append(center.addObserver(forName: AVAudioSession.interruptionNotification, object: nil, queue: .main) { [weak self] note in
            let began = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt == AVAudioSession.InterruptionType.began.rawValue
            if began { MainActor.assumeIsolated { self?.pause() } }
        })
        // A new output, such as a headset with another sample rate, stops the engine.
        observers.append(center.addObserver(forName: .AVAudioEngineConfigurationChange, object: nil, queue: .main) { [weak self] note in
            let changed = note.object as? AVAudioEngine
            MainActor.assumeIsolated {
                guard let self, changed === self.engine, self.isPlaying, !self.engine.isRunning else { return }
                do { try self.engine.start() } catch { self.pause() }
            }
        })
    }
}

/// Shared by the screen and the audio thread.
private final class Deck: @unchecked Sendable {
    /// `isCurrent` is false while a jump or another sound is still waiting. `sound` is the only one that the audio thread holds.
    struct Report { var frame = 0; var reachedEnd = false; var isCurrent = false; var sound: ObjectIdentifier? }
    private struct Told { var frame = 0; var reachedEnd = false; var jump = 0; var sound: ObjectIdentifier? }

    private let wished = OSAllocatedUnfairLock(uncheckedState: PlaybackWish())
    private let told = OSAllocatedUnfairLock(initialState: Told())
    // Only the audio thread touches these two.
    private var following = PlaybackWish()
    private var head = PlaybackHead()

    func wish(_ change: (inout PlaybackWish) -> Void) {
        wished.withLockUnchecked { change(&$0); $0.revision += 1 }
    }

    func report() -> Report {
        let (jump, sound) = wished.withLockUnchecked { ($0.jump, $0.sound.map { ObjectIdentifier($0) }) }
        return told.withLock { Report(frame: $0.frame, reachedEnd: $0.reachedEnd, isCurrent: $0.jump == jump && $0.sound == sound, sound: $0.sound) }
    }

    /// Follows the last wish without a sound. Only while the engine rests.
    func settle() {
        following = wished.withLockUnchecked { $0 }
        head.settle(following)
        tell()
    }

    /// Runs on the audio thread. When the screen holds a lock, the last wish still counts for this block.
    func render(count: Int, left: UnsafeMutablePointer<Float>, right: UnsafeMutablePointer<Float>) {
        _ = wished.withLockIfAvailableUnchecked { if $0.revision != following.revision { following = $0 } }
        head.render(following, count: count, left: left, right: right)
        tell()
    }

    private func tell() {
        let held = head.soundInUse.map { ObjectIdentifier($0) }, isOnly = held == following.sound.map { ObjectIdentifier($0) }
        let now = Told(frame: head.frame, reachedEnd: head.reachedEnd, jump: isOnly ? following.jump : -1, sound: isOnly ? held : nil)
        _ = told.withLockIfAvailable { $0 = now }
    }
}
