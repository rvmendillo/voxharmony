import Foundation
import VoxCore
import VoxDemo

/// Runs the core from the command line, so that other tools can measure what it does.
let usage = """
usage:
  voxcli demo <out.wav>                 sing the demo song with the synthetic voice
  voxcli info <in.wav>                  describe a WAV file
  voxcli listen <in.wav>                key, tempo and notes
  voxcli trace <in.wav>                 pitch over time: seconds, MIDI number or -1, clarity, level in dB
  voxcli sing <in.wav> <out folder> [style] [looseness]
                                        write lead, voices and mix, with the planned notes as text
styles: \(Style.all.map(\.id).joined(separator: ", "))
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

let arguments = Array(CommandLine.arguments.dropFirst())
guard arguments.count >= 2 else { fail(usage) }
let file = URL(fileURLWithPath: arguments[1])
do {
    switch arguments[0] {
    case "demo":
        try WAVFile.write(SyntheticVoice().sing(Song.mary.sung()).audio, to: file)
    case "info":
        let audio = try WAVFile.read(url: file)
        print(String(format: "%.0f Hz, %d channel(s), %.2f s, peak %.3f, RMS %.3f",
                     audio.sampleRate, audio.channelCount, audio.duration, Double(audio.peak), Double(audio.rms)))
    case "listen":
        let heard = Listener.listen(to: try WAVFile.read(url: file))
        describe(heard)
        let syllables = heard.keys.first.map { Solfege.syllables(heard.notes, in: $0.key) } ?? []
        for (note, name) in zip(heard.notes, syllables) { print(String(format: "%.3f %.3f %d %@", note.start, note.end, note.midi, name)) }
    case "trace":
        let trace = PitchTracker.trace(Listener.analysisSound(try WAVFile.read(url: file)))
        for i in 0..<trace.count { print(String(format: "%.5f %.4f %.3f %.1f", Double(i) * trace.step, trace.midi[i], trace.clarity[i], trace.level[i])) }
    case "sing" where arguments.count >= 3:
        let audio = try WAVFile.read(url: file), folder = URL(fileURLWithPath: arguments[2], isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let style = Style.with(id: arguments.count > 3 ? arguments[3] : nil), looseness = arguments.count > 4 ? Double(arguments[4]) ?? 0.5 : 0.5
        let heard = Listener.listen(to: audio)
        describe(heard)
        guard let key = heard.keys.first?.key else { fail("no melody found") }
        let plan = HarmonyPlanner.plan(heard.notes, style: style, key: key), began = Date()
        let shifter = VoiceShifter(audio.mono(), sampleRate: audio.sampleRate, trace: heard.trace)
        let stems = VoiceRenderer.stems(plan, with: shifter, seed: 1, looseness: looseness) ?? []
        print(String(format: "%d voices of %.1f s made in %.2f s", stems.count, audio.duration, Date().timeIntervalSince(began)))
        let mixer = Mixer(lead: audio, voices: stems), controls = MixControls([.lead] + style.voices.map(\.strip))
        var mix = AudioSamples(sampleRate: audio.sampleRate, channelCount: 2, frames: 0)
        mixer.render(controls) { for c in 0..<2 { mix.channels[c] += $0.channels[c] } }
        try WAVFile.write(mix, to: folder.appendingPathComponent("mix.wav"))
        for (i, stem) in stems.enumerated() {
            try WAVFile.write(AudioSamples(sampleRate: audio.sampleRate, channels: [stem]), to: folder.appendingPathComponent("voice-\(i + 1).wav"))
            let text = plan[i].map { String(format: "%.4f %.4f %d %d", $0.start, $0.end, $0.lead, $0.target) }.joined(separator: "\n")
            try text.write(to: folder.appendingPathComponent("voice-\(i + 1).txt"), atomically: true, encoding: .utf8)
        }
    default: fail(usage)
    }
} catch { fail("\(error)") }
