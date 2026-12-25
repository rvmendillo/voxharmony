import Foundation

/// A song as the singer hears it: some silence to get ready, then the song.
public final class SongSound: PlayableSound, @unchecked Sendable {
    private let left: [Float], right: [Float]
    public let sampleRate: Double
    /// Frames of silence before the song.
    public let lead: Int

    public init(_ song: AudioSamples, lead seconds: Double = 0) {
        left = song.channels.first ?? []; right = song.channelCount > 1 ? song.channels[1] : left
        sampleRate = song.sampleRate; lead = Int((max(0, seconds) * song.sampleRate).rounded())
    }

    public var frameCount: Int { left.count + lead }

    /// Where a place in this sound lies in the song. Negative while the singer gets ready.
    public func songTime(_ position: Double) -> Double { position - Double(lead) / sampleRate }

    public func render(from frame: Int, count: Int, controls: MixControls, left outL: UnsafeMutablePointer<Float>, right outR: UnsafeMutablePointer<Float>) {
        for k in 0..<count {
            let i = frame + k - lead, isInside = i >= 0 && i < left.count
            outL[k] = isInside ? left[i] : 0; outR[k] = isInside ? right[i] : 0
        }
    }
}

extension OverdubTiming {
    /// Where a song belongs in a recording that was sung to it, as a clip on the timeline of the recording (E11-REQ-07).
    /// The microphone opens before the song, so the song usually begins a few seconds into the take.
    public func songClip(file: String, length: Double) -> Clip? {
        let start = max(0, -firstSample), from = max(0, firstSample)
        guard length - from > Clip.shortest else { return nil }
        return Clip(file: file, start: start, from: from, length: length - from)
    }
}
