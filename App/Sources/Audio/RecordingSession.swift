import AVFoundation
import Observation
import UIKit
import VoxCore

/// One recording, from asking for the microphone to a finished take.
@MainActor @Observable
final class RecordingSession {
    enum Failure: Error { case couldNotStart }

    enum Phase: Equatable {
        case starting, recording, refused, failed
        /// Done. The problem says why it stopped, when the singer did not stop it.
        case finished(Take, Problem?)
    }

    private(set) var phase = Phase.starting
    private(set) var time = 0.0
    /// Recent levels, newest last, for the moving meter.
    private(set) var levels: [Float] = []

    private let store: TakeStore
    private let microphone: any Microphone
    private let longest: Double
    private var take: Take?
    private var ticker: Task<Void, Never>?
    private var observers: [any NSObjectProtocol] = []

    init(store: TakeStore, microphone: any Microphone, longest: Double = TakeLibrary.longestTake) {
        self.store = store
        self.microphone = microphone
        self.longest = longest
    }

    var isLoud: Bool { (levels.last ?? 0) > 0.89 }

    func start(now: Date = Date()) async {
        guard phase == .starting, take == nil else { return }
        guard await microphone.askForAccess() else { phase = .refused; return }
        do {
            let name = "Recording " + now.formatted(.dateTime.day().month(.abbreviated).hour().minute())
            let (take, audio) = try store.prepare(name: name, origin: .recorded, fileExtension: "wav", now: now)
            self.take = take
            try microphone.start(writingTo: audio)
            phase = .recording
            UIApplication.shared.isIdleTimerDisabled = true
            watchForInterruptions()
            ticker = Task { [weak self] in
                while !Task.isCancelled {
                    self?.tick()
                    try? await Task.sleep(for: .milliseconds(50))
                }
            }
        } catch {
            discardEmptyTake()
            phase = .failed
        }
    }

    func stop() { finish(because: nil) }

    private func tick() {
        guard phase == .recording else { return }
        time = microphone.time
        levels.append(microphone.level)
        if levels.count > 240 { levels.removeFirst(levels.count - 240) }
        if time >= longest { finish(because: .fullLength) }
    }

    /// A call, an alarm or another app can take the microphone away. What was sung so far becomes a take.
    private func watchForInterruptions() {
        let center = NotificationCenter.default
        observers.append(center.addObserver(forName: AVAudioSession.interruptionNotification, object: nil, queue: .main) { [weak self] note in
            let began = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt == AVAudioSession.InterruptionType.began.rawValue
            if began { MainActor.assumeIsolated { self?.finish(because: .interrupted) } }
        })
        observers.append(center.addObserver(forName: AVAudioSession.mediaServicesWereResetNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.finish(because: .interrupted) }
        })
    }

    private func finish(because reason: Problem?) {
        guard phase == .recording, var take else { return }
        microphone.stop()
        ticker?.cancel()
        observers.forEach { NotificationCenter.default.removeObserver($0) }
        observers = []
        UIApplication.shared.isIdleTimerDisabled = false
        guard let audio = try? store.audioURL(of: take), let length = AudioImporter.duration(of: audio) else {
            discardEmptyTake()
            phase = .failed
            return
        }
        take.duration = length
        // Without a document the recording is still found by the library, so a failed save loses nothing.
        try? store.save(take)
        phase = .finished(take, reason)
    }

    /// Removes the folder of a recording that never held any sound.
    private func discardEmptyTake() {
        if let take, let audio = try? store.audioURL(of: take), AudioImporter.duration(of: audio) == nil { try? store.delete(take) }
        take = nil
    }
}
