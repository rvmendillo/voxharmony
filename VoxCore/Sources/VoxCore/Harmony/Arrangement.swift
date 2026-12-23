import Foundation

/// What the voices are made from. As long as it stays the same, voices that were made once can be used again (AD-5).
/// Everything else about the sound, such as levels and rooms, is the work of the mixer.
public struct Arrangement: Hashable, Sendable {
    public let style: Style
    public let key: Key
    public let seed: UInt64
    public let looseness: Double
    public let tune: Tune
    public let harmonyTune: Tune
    /// Above 1 for a smaller head than the singer's.
    public let leadFormant: Double
    public let harmonyFormant: Double

    /// Nil when the take has no melody, or when nothing has to be sung.
    public init?(_ take: Take, _ analysis: Analysis?) {
        guard let analysis, analysis.hasMelody, let key = take.key(analysis) else { return nil }
        style = take.style; self.key = key; seed = take.seedInUse; looseness = take.loosenessInUse
        tune = take.tuneInUse
        // The voices follow the lead, unless their own effect wants them tuned.
        harmonyTune = tune.isOff ? take.harmonyEffect?.preset?.tune ?? tune : tune
        leadFormant = take.leadEffect?.formant ?? 1
        harmonyFormant = take.harmonyEffect?.formant ?? 1
        guard changesLead || !style.voices.isEmpty else { return nil }
    }

    /// True when the lead is not the recording as it is.
    public var changesLead: Bool { !tune.isOff || leadFormant != 1 }

    /// The harmony notes. With Tune on, they are planned for the notes that the lead is moved to.
    public func plan(_ analysis: Analysis) -> [[PlannedNote]] {
        HarmonyPlanner.plan(harmonyTune.isOff ? analysis.notes : Tuner.corrected(analysis.notes, key: key), style: style, key: key)
    }

    public struct Voices: Sendable {
        public let plan: [[PlannedNote]]
        /// Nil when the lead is the recording as it is.
        public let lead: [Float]?
        public let stems: [[Float]]
    }

    /// Sings everything. Returns nil when it is told to stop.
    public func sing(_ analysis: Analysis, with shifter: VoiceShifter, stop: StopSign? = nil) -> Voices? {
        let plan = plan(analysis), notes = Tuner.corrected(analysis.notes, key: key)
        func line(_ tune: Tune) -> TuneLine { Tuner.line(analysis.trace, notes: notes, tune: tune) }
        var lead: [Float]?
        if changesLead {
            lead = VoiceRenderer.lead(with: shifter, tune: line(tune), formant: leadFormant, stop: stop)
            if lead == nil { return nil }
        }
        guard let stems = VoiceRenderer.stems(plan, with: shifter, seed: seed, looseness: looseness, tune: line(harmonyTune), formant: harmonyFormant, stop: stop)
        else { return nil }
        return Voices(plan: plan, lead: lead, stems: stems)
    }
}
