import Foundation
import VoxCore
import VoxDemo

/// Runs the core from the command line, so that other tools can measure what it does.
let usage = """
usage:
  voxcli demo <out.wav> [<cents>]       sing the demo song with the synthetic voice, off key by so many cents
  voxcli info <in.wav>                  describe a WAV file
  voxcli listen <in.wav>                key, tempo and notes
  voxcli trace <in.wav>                 pitch over time: seconds, MIDI number or -1, clarity, level in dB
  voxcli sing <in.wav> <out folder> [style=<id>] [looseness=<0…1>] [seed=<number>] [adlib=<seed>] [beatbox=<pattern>]
              [tune=<strength>,<seconds>] [lead=<effect>[,<amount>[,<size>]]] [harmony=<effect>[,<amount>[,<size>]]]
                                        write lead, voices and mix, with the planned notes as text
  voxcli effects <in.wav> <out folder>  write the lead alone, once with each effect
beatbox patterns: \(Beatbox.all.map(\.id).joined(separator: ", "))
styles: \(Style.all.map(\.id).joined(separator: ", "))
effects: \(EffectPreset.all.map(\.id).joined(separator: ", "))
"""

func fail(_ message: String) -> Never {
    FileHandle.standardError.write(Data((message + "\n").utf8))
    exit(1)
}

func describe(_ heard: Analysis) {
    print("keys: " + heard.keys.map { "\($0.key.name) \(Int(($0.confidence * 100).rounded())) %" }.joined(separator: ", "))
    print(String(format: "tuning: %.0f cents", heard.tuning))
    if let beats = heard.beats { print(String(format: "tempo: %.1f, %d beats in a bar, confidence %.2f", beats.beatsPerMinute, beats.beatsPerBar, beats.confidence)) }
}

func makeFolder(_ path: String) throws -> URL {
    let folder = URL(fileURLWithPath: path, isDirectory: true)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    return folder
}

/// A take with the choices from the command line.
func take(_ audio: AudioSamples, options: some Sequence<String>) -> Take {
    var take = Take(name: "command line", createdAt: Date(), origin: .imported, duration: audio.duration, audioPath: "")
    take.seed = 1 // so that two runs give the same files
    for option in options {
        let parts = option.split(separator: "=", maxSplits: 1).map(String.init), value = parts.count > 1 ? parts[1] : ""
        let numbers = value.split(separator: ",").map { Double($0) }
        func effect() -> EffectChoice {
            let id = String(value.prefix { $0 != "," })
            guard EffectPreset.with(id: id) != nil else { fail("no effect called \(id)") }
            return EffectChoice(id: id, amount: numbers.count > 1 ? numbers[1] : nil, size: (numbers.count > 2 ? numbers[2] : nil) ?? 0.5)
        }
        switch parts[0] {
        case "style": take.styleID = value
        case "looseness": take.looseness = Double(value)
        case "adlib": take.adLibSeed = UInt64(value)
        case "beatbox": take.beatbox = value
        case "seed": take.seed = UInt64(value)
        case "tune": take.tune = Tune(strength: (numbers.first ?? nil) ?? 1, speed: (numbers.count > 1 ? numbers[1] : nil) ?? 0)
        case "lead": take.leadEffect = effect()
        case "harmony": take.harmonyEffect = effect()
        default: fail("unknown option \(option)")
        }
    }
    return take
}

/// Sings an arrangement in the same way as the app.
func sing(_ arrangement: Arrangement?, _ audio: AudioSamples, _ heard: Analysis) -> (mixer: Mixer, voices: Arrangement.Voices?) {
    let voices = arrangement?.sing(heard, with: VoiceShifter(audio.voice(), sampleRate: audio.sampleRate, trace: heard.trace))
    let lead = voices?.lead.map { AudioSamples(sampleRate: audio.sampleRate, channels: [$0]) } ?? audio
    return (Mixer(lead: lead, voices: voices?.stems ?? []), voices)
}

func write(_ mixer: Mixer, _ controls: MixControls, to url: URL) throws {
    var mix = AudioSamples(sampleRate: mixer.sampleRate, channelCount: 2, frames: 0)
    mixer.render(controls) { for c in 0..<2 { mix.channels[c] += $0.channels[c] } }
    try WAVFile.write(mix, to: url)
}

let arguments = Array(CommandLine.arguments.dropFirst())
guard arguments.count >= 2 else { fail(usage) }
let file = URL(fileURLWithPath: arguments[1])
do {
    switch arguments[0] {
    case "demo":
        var voice = SyntheticVoice()
        if arguments.count > 2 { voice.tuningCents = Double(arguments[2]) ?? 0 }
        try WAVFile.write(voice.sing(Song.mary.sung()).audio, to: file)
    case "info":
        let audio = try WAVFile.read(url: file)
        print(String(format: "%.0f Hz, %d channel(s), %.2f s, peak %.3f, RMS %.3f",
                     audio.sampleRate, audio.channelCount, audio.duration, Double(audio.peak), Double(audio.rms)))
    case "listen":
        let heard = Listener.listen(to: try WAVFile.read(url: file))
        describe(heard)
        for progression in ChordSheet(Take(name: "", createdAt: Date(), origin: .imported, audioPath: ""), heard).melody.progressions {
            print("chords, \(Int((progression.confidence * 100).rounded())) %: " + progression.chords.map { $0.chord?.name(in: heard.keys.first?.key) ?? "–" }.joined(separator: " "))
        }
        let syllables = heard.keys.first.map { Solfege.syllables(heard.notes, in: $0.key) } ?? []
        for (note, name) in zip(heard.notes, syllables) { print(String(format: "%.3f %.3f %d %@", note.start, note.end, note.midi, name)) }
    case "trace":
        let trace = PitchTracker.trace(Listener.analysisSound(try WAVFile.read(url: file)))
        for i in 0..<trace.count { print(String(format: "%.5f %.4f %.3f %.1f", Double(i) * trace.step, trace.midi[i], trace.clarity[i], trace.level[i])) }
    case "sing" where arguments.count >= 3:
        let audio = try WAVFile.read(url: file), folder = try makeFolder(arguments[2])
        let heard = Listener.listen(to: audio), take = take(audio, options: arguments.dropFirst(3))
        describe(heard)
        let began = Date()
        let arrangement = Arrangement(take, heard, chords: ChordSheet(take, heard).chords(nil)), (mixer, voices) = sing(arrangement, audio, heard)
        print(String(format: "%d voices of %.1f s made in %.2f s", voices?.stems.count ?? 0, audio.duration, Date().timeIntervalSince(began)))
        try write(mixer, take.controls, to: folder.appendingPathComponent("mix.wav"))
        if let lead = voices?.lead { try WAVFile.write(AudioSamples(sampleRate: audio.sampleRate, channels: [lead]), to: folder.appendingPathComponent("lead.wav")) }
        for (i, stem) in (voices?.stems ?? []).enumerated() {
            try WAVFile.write(AudioSamples(sampleRate: audio.sampleRate, channels: [stem]), to: folder.appendingPathComponent("voice-\(i + 1).wav"))
            let text = arrangement!.plan[i].map { String(format: "%.4f %.4f %d %d", $0.start, $0.end, $0.lead, $0.target) }.joined(separator: "\n")
            try text.write(to: folder.appendingPathComponent("voice-\(i + 1).txt"), atomically: true, encoding: .utf8)
        }
    case "effects" where arguments.count >= 3:
        let audio = try WAVFile.read(url: file), folder = try makeFolder(arguments[2]), heard = Listener.listen(to: audio)
        for effect in ["none"] + EffectPreset.all.map(\.id) {
            let take = take(audio, options: effect == "none" ? ["style=solo"] : ["style=solo", "lead=\(effect)"])
            let mixer = sing(Arrangement(take, heard), audio, heard).mixer, began = Date()
            try write(mixer, take.controls, to: folder.appendingPathComponent(effect + ".wav"))
            print(String(format: "%@ %.3f", effect, Date().timeIntervalSince(began)))
        }
    default: fail(usage)
    }
} catch { fail("\(error)") }
