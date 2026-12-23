import Foundation
import VoxCore
import VoxDemo

/// Runs the core from the command line, to measure it with other tools.
let usage = """
usage:
  voxcli demo <out.wav>     sing the demo melody with a synthetic voice
  voxcli info <in.wav>      describe a WAV file
"""

func fail(_ message: String) -> Never {
    FileHandle.standardError.write(Data((message + "\n").utf8))
    exit(1)
}

let arguments = Array(CommandLine.arguments.dropFirst())
guard arguments.count == 2 else { fail(usage) }
let url = URL(fileURLWithPath: arguments[1])
do {
    switch arguments[0] {
    case "demo":
        try WAVFile.write(SyntheticVoice().sing(Melody.mary.sung()).audio, to: url)
    case "info":
        let audio = try WAVFile.read(url: url)
        print(String(format: "%.0f Hz, %d channel(s), %.2f s, peak %.3f, RMS %.3f",
                     audio.sampleRate, audio.channelCount, audio.duration, Double(audio.peak), Double(audio.rms)))
    default: fail(usage)
    }
} catch { fail("\(error)") }
