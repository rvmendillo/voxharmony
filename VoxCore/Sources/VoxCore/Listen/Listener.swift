import Foundation

/// Everything the app heard in a take. Estimates only: what the singer chose is kept in the `Take` (AD-7).
public struct Analysis: Codable, Equatable, Sendable {
    /// Raised when the listening changes, so that older takes are heard again.
    public static let currentVersion = 3

    public var version: Int
    public var trace: PitchTrace
    /// How far the singer is from concert pitch, in cents.
    public var tuning: Double
    public var notes: [SungNote]
    /// True when several voices or instruments sound together.
    public var hasSeveralVoices: Bool
    /// The likeliest keys, best first.
    public var keys: [KeyCandidate]
    public var beats: BeatGrid?
    /// The chords in the take itself, when several voices or instruments sound in it.
    public var chords: [ChordSpan]?
    /// What they were read from, so that they can be read again on other beats.
    public var chordEvidence: ChordEvidence?

    public var hasMelody: Bool { !notes.isEmpty }
    public var duration: Double { Double(trace.count) * trace.step }
}

/// Listens to a take: pitch, tuning, notes, key and beat.
public enum Listener {
    /// `events` are notes from the Basic Pitch model, when it could run. They tell whether several voices sound together.
    /// The melody is found without them.
    public static func listen(to audio: AudioSamples, events: [BasicPitch.NoteEvent] = []) -> Analysis {
        let x = analysisSound(audio)
        return listen(to: x, trace: PitchTracker.trace(x), events: events)
    }

    /// The same in parts, so that the tracker and the model can work side by side. `x` is what `analysisSound` returns.
    public static func listen(to x: [Float], trace: PitchTrace, events: [BasicPitch.NoteEvent]) -> Analysis {
        let trace = trace.asStored, tuning = Tuning.offset(trace)
        let notes = NoteFinder.notes(trace, sound: x, tuning: tuning)
        return Analysis(version: Analysis.currentVersion, trace: trace, tuning: tuning, notes: notes,
                        hasSeveralVoices: shareOfTogether(events) > 0.2, keys: Array(KeyFinder.rank(notes).prefix(3)),
                        beats: BeatFinder.grid(notes, duration: Double(x.count) / PitchTracker.analysisRate))
    }

    /// The mono sound that both the tracker and the Basic Pitch model listen to.
    public static func analysisSound(_ audio: AudioSamples) -> [Float] {
        DSP.resample(audio.voice(), from: audio.sampleRate, to: PitchTracker.analysisRate)
    }

    /// Share of the sounding time in which notes sound together that one voice cannot make alone.
    ///
    /// The model also hears overtones of a single voice as notes. Those lie an octave, a twelfth or two octaves and a
    /// third above, and do not count. Solo voices give 1 % or less, sung harmonies 50 % or more.
    static func shareOfTogether(_ events: [BasicPitch.NoteEvent]) -> Double {
        let end = events.map(\.endFrame).max() ?? 0
        guard end > 0 else { return 0 }
        var sounding = [[Int]](repeating: [], count: end)
        for (i, e) in events.enumerated() { for t in max(0, e.startFrame)..<max(0, e.endFrame) { sounding[t].append(i) } }
        var some = 0, several = 0
        for frame in sounding {
            guard let top = frame.max(by: { events[$0].amplitude < events[$1].amplitude }) else { continue }
            some += 1
            let main = events[top]
            if frame.contains(where: { i in
                let gap = abs(events[i].pitch - main.pitch)
                return events[i].amplitude > 0.6 * main.amplitude && gap % 12 != 0 && ![19, 28, 31].contains(gap)
            }) { several += 1 }
        }
        return some > 0 ? Double(several) / Double(some) : 0
    }
}
