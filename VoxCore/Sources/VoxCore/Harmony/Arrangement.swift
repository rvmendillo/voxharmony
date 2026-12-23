import Foundation

/// What has to be sung. As long as it stays the same, voices that were made once can be used again (AD-5).
/// Everything else about the sound, such as levels and rooms, is the work of the mixer.
public struct Arrangement: Equatable, Sendable {
    /// The notes of each harmony voice.
    public let plan: [[PlannedNote]]
    public let key: Key
    public let seed: UInt64
    public let looseness: Double
    public let tune: Tune
    public let harmonyTune: Tune
    /// Above 1 for a smaller head than the singer's.
    public let leadFormant: Double
    public let harmonyFormant: Double

    /// Nil when the take has no melody, or when nothing has to be sung.
    public init?(_ take: Take, _ analysis: Analysis?, chords: [ChordSpan] = []) {
        guard let analysis, analysis.hasMelody, let key = take.key(analysis) else { return nil }
        self.key = key; seed = take.seedInUse; looseness = take.loosenessInUse
        tune = take.tuneInUse
        // The voices follow the lead. An effect of their own that needs a tuned voice can only make that stronger.
        harmonyTune = (take.harmonyEffect?.tune ?? .off).joined(with: tune)
        leadFormant = take.leadEffect?.formant ?? 1
        harmonyFormant = take.harmonyEffect?.formant ?? 1
        // With Tune on, the harmonies are planned for the notes that the lead is moved to.
        let notes = harmonyTune.isOff ? analysis.notes : Tuner.corrected(analysis.notes, key: key)
        plan = HarmonyPlanner.plan(notes, style: take.style, key: key, chords: chords)
        guard changesLead || !plan.isEmpty else { return nil }
    }

    /// True when the lead is not the recording as it is.
    public var changesLead: Bool { !tune.isOff || leadFormant != 1 }

    public struct Voices: Sendable {
        /// Nil when the lead is the recording as it is.
        public let lead: [Float]?
        public let stems: [[Float]]
    }

    /// Where Tune takes the lead, for drawing.
    public func leadLine(_ analysis: Analysis) -> TuneLine { Tuner.line(analysis.trace, notes: Tuner.corrected(analysis.notes, key: key), tune: tune) }

    /// Sings everything. Returns nil when it is told to stop.
    public func sing(_ analysis: Analysis, with shifter: VoiceShifter, stop: StopSign? = nil) -> Voices? {
        let notes = Tuner.corrected(analysis.notes, key: key)
        func line(_ tune: Tune) -> TuneLine { Tuner.line(analysis.trace, notes: notes, tune: tune) }
        var lead: [Float]?
        if changesLead {
            lead = VoiceRenderer.lead(with: shifter, tune: line(tune), formant: leadFormant, stop: stop)
            if lead == nil { return nil }
        }
        guard let stems = VoiceRenderer.stems(plan, with: shifter, seed: seed, looseness: looseness, tune: line(harmonyTune), formant: harmonyFormant, stop: stop)
        else { return nil }
        return Voices(lead: lead, stems: stems)
    }
}
