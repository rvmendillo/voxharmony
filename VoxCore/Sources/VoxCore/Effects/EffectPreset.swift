import Foundation

/// The numbers of an effect chain. A part whose main number is zero is not used. Only plain numbers, so the audio thread can
/// read them without waiting (AD-6).
///
/// Levels are measured from the loudness of the take, so a quiet recording sounds the same as a loud one.
struct ChainSettings {
    /// Filters in Hz, gains in dB.
    var highPass = 0.0, lowPass = 0.0, bell = 0.0, bellGain = 0.0, shelf = 0.0, shelfGain = 0.0
    /// Evens out what is louder than `threshold` dB above the loudness of the take. The usual level stays as it is, so quiet
    /// words come forward and loud ones step back.
    var ratio = 0.0, threshold = 0.0
    /// Warmth at 1, distortion from 3 on.
    var drive = 0.0
    /// Holds every sample until the next tick of this many per second.
    var holdRate = 0.0
    /// A very short echo that rings like a pipe: seconds, feedback, mix.
    var pipe = 0.0, pipeFeedback = 0.0, pipeMix = 0.0
    /// Pitch that wavers like an old tape: seconds.
    var wow = 0.0
    /// Two late copies, left and right, that waver a little: level.
    var double = 0.0
    /// Seconds, feedback, level.
    var echo = 0.0, echoFeedback = 0.0, echoLevel = 0.0
    /// Level, seconds until it is silent at middle size, the pitch above which the walls swallow sound, how far apart they
    /// are, and seconds until the first sound comes back.
    var room = 0.0, decay = 0.0, damping = 6_000.0, walls = 1.0, before = 0.01
    var hiss = 0.0
    /// Brings the result back to the loudness of the plain voice.
    var gain = 1.0

    /// Seconds that ring on after the last sound.
    func tail(size: Double) -> Double {
        var out = room > 0 ? decay(size: size) : 0
        if echoLevel > 0 { out = max(out, echo * log(0.001) / log(echoFeedback)) }
        return min(10, out)
    }

    func decay(size: Double) -> Double { decay * pow(2, 3 * (min(1, max(0, size)) - 0.5)) }
}

/// A finished sound for the lead or for the harmonies.
public struct EffectPreset: Identifiable, Sendable {
    public let id: String
    public let name: String
    public let symbol: String
    /// What the listener hears, in one line.
    public let hint: String
    /// How much of it a singer gets at first.
    public let usual: Double
    /// Some sounds need the voice itself to be sung again: tuned, or with another head.
    public let tune: Tune?
    public let formant: Double
    let chain: ChainSettings

    /// True when the size of the room can be chosen.
    public var hasSize: Bool { chain.room > 0 }
    /// True when the mixer cannot do it alone, so that it works only for a take with a melody.
    public var singsAgain: Bool { tune != nil || formant != 1 }

    private init(_ id: String, _ name: String, _ symbol: String, _ hint: String, usual: Double, tune: Tune? = nil, formant: Double = 1,
                 _ build: (inout ChainSettings) -> Void) {
        var chain = ChainSettings()
        build(&chain)
        self.id = id; self.name = name; self.symbol = symbol; self.hint = hint; self.usual = usual; self.tune = tune; self.formant = formant
        self.chain = chain
    }

    public static let all: [EffectPreset] = [
        EffectPreset("studio-room", "Studio Room", "music.mic", "Close and polished, in a small room", usual: 0.7) {
            $0.highPass = 90; $0.shelf = 6_000; $0.shelfGain = 2.5; $0.ratio = 2.5; $0.threshold = 2
            $0.room = 0.20; $0.decay = 0.55; $0.damping = 7_000; $0.walls = 0.55; $0.gain = 0.88
        },
        EffectPreset("even-level", "Even Level", "slider.horizontal.3", "Quiet words come forward, loud ones step back", usual: 0.8) {
            $0.highPass = 80; $0.bell = 280; $0.bellGain = -2; $0.ratio = 3.5; $0.threshold = -4; $0.gain = 0.83
        },
        EffectPreset("tuned-pop", "Tuned Pop", "star", "In tune, bright and doubled", usual: 0.7, tune: .pop) {
            $0.highPass = 110; $0.shelf = 5_500; $0.shelfGain = 4; $0.ratio = 3.5; $0.threshold = -2; $0.double = 0.35
            $0.room = 0.16; $0.decay = 0.9; $0.walls = 0.7; $0.gain = 0.8
        },
        EffectPreset("hard-tune", "Hard Tune", "bolt", "Jumps from note to note", usual: 0.8, tune: .hard) {
            $0.highPass = 120; $0.shelf = 5_000; $0.shelfGain = 3; $0.ratio = 5; $0.threshold = -3
            $0.echo = 0.18; $0.echoFeedback = 0.25; $0.echoLevel = 0.14; $0.gain = 0.87
        },
        EffectPreset("great-hall", "Great Hall", "building.columns", "A concert hall that rings for seconds", usual: 0.6) {
            $0.highPass = 100; $0.room = 0.42; $0.decay = 2.4; $0.damping = 5_000; $0.walls = 1.3; $0.before = 0.028; $0.gain = 0.87
        },
        EffectPreset("double-take", "Double Take", "person.2", "As if you had sung it three times", usual: 0.7) {
            $0.double = 0.75; $0.gain = 0.92
        },
        EffectPreset("old-radio", "Old Radio", "radio", "Thin and gritty, from a small speaker", usual: 1) {
            $0.highPass = 420; $0.lowPass = 3_000; $0.bell = 1_500; $0.bellGain = 5; $0.ratio = 6; $0.threshold = -4; $0.drive = 3; $0.hiss = 0.012; $0.gain = 0.57
        },
        EffectPreset("lo-fi-tape", "Lo-Fi Tape", "recordingtape", "Soft, warm and a little unsteady", usual: 0.9) {
            $0.highPass = 110; $0.lowPass = 5_200; $0.ratio = 2.5; $0.threshold = 0; $0.drive = 1.2; $0.wow = 0.001_4; $0.hiss = 0.006
            $0.room = 0.10; $0.decay = 0.6; $0.walls = 0.6; $0.gain = 0.79
        },
        EffectPreset("robot", "Robot", "cpu", "Metal in the voice, no wavering", usual: 0.9, tune: .hard) {
            $0.highPass = 140; $0.pipe = 0.006_3; $0.pipeFeedback = 0.68; $0.pipeMix = 0.75; $0.holdRate = 11_000; $0.ratio = 4; $0.threshold = -2; $0.gain = 0.75
        },
        EffectPreset("dream", "Dream", "cloud", "Far away, in clouds of echo", usual: 0.7) {
            $0.highPass = 160; $0.lowPass = 9_000; $0.double = 0.4; $0.echo = 0.38; $0.echoFeedback = 0.42; $0.echoLevel = 0.22
            $0.room = 0.45; $0.decay = 3.2; $0.damping = 4_200; $0.walls = 1.5; $0.before = 0.035; $0.gain = 0.76
        },
        EffectPreset("deep-voice", "Deep Voice", "arrow.down.to.line", "A larger head, the same notes", usual: 1, formant: 0.80) {
            $0.bell = 180; $0.bellGain = 2; $0.ratio = 2; $0.threshold = 2
        },
        EffectPreset("bright-voice", "Bright Voice", "sun.max", "A smaller head, the same notes", usual: 1, formant: 1.24) {
            $0.highPass = 120; $0.shelf = 6_000; $0.shelfGain = 2; $0.ratio = 2; $0.threshold = 2
        },
    ]

    public static func with(id: String?) -> EffectPreset? { all.first { $0.id == id } }
}

/// The effect that the singer chose, with how much of it.
public struct EffectChoice: Codable, Hashable, Sendable {
    public var id: String
    /// 0 to 1.
    public var amount: Double
    /// Size of the room, 0 to 1.
    public var size: Double

    public init(id: String, amount: Double? = nil, size: Double = 0.5) {
        self.id = id; self.amount = amount ?? EffectPreset.with(id: id)?.usual ?? 1; self.size = size
    }

    public var preset: EffectPreset? { .with(id: id) }
    /// The Tune that comes with the effect, as long as anything of it is heard.
    public var tune: Tune? { amount > 0 ? preset?.tune : nil }
    /// How much larger or smaller the head of the singer gets. 1 leaves it as it is. It goes in steps of 5 %, because every
    /// new value has to be sung again.
    public var formant: Double { pow(preset?.formant ?? 1, (min(1, max(0, amount)) * 20).rounded() / 20) }
}
