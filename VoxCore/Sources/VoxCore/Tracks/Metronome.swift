import Foundation

/// Clicks on the beats of a song (E09-REQ-15, 16). Only the preview has them.
public struct Metronome: Sendable {
    /// Frames of the clicks, rising, and whether each starts a bar.
    let hits: [(frame: Int, isBar: Bool)]
    private let high: [Float], low: [Float]

    public init(_ beats: BeatGrid, until end: Double, sampleRate: Double) {
        let first = Int(beats.beat(at: 0).rounded(.up)), last = Int(beats.beat(at: end).rounded(.down))
        var hits: [(frame: Int, isBar: Bool)] = []
        for beat in first..<max(first, last + 1) {
            let frame = beats.time(ofBeat: Double(beat)) * sampleRate
            hits.append((Int(frame.rounded()), beats.startsBar(beat)))
        }
        self.init(hits: hits, sampleRate: sampleRate)
    }

    init(hits: [(frame: Int, isBar: Bool)], sampleRate: Double) {
        self.hits = hits
        func click(_ hz: Double) -> [Float] {
            (0..<Int(0.03 * sampleRate)).map { (i: Int) -> Float in
                let t = Double(i) / sampleRate, tone = sin(2 * Double.pi * hz * t), shape = exp(-t / 0.006) * min(1, t / 0.0005)
                return Float(0.5 * tone * shape)
            }
        }
        high = click(1_760); low = click(1_175)
    }

    /// Adds the clicks to a block of sound. Safe on the audio thread.
    func add(from frame: Int, count: Int, _ left: UnsafeMutablePointer<Float>, _ right: UnsafeMutablePointer<Float>) {
        // The first click that can still sound.
        var a = 0, b = hits.count
        while a < b { let m = (a + b) / 2; if hits[m].frame + high.count <= frame { a = m + 1 } else { b = m } }
        while a < hits.count, hits[a].frame < frame + count {
            let hit = hits[a], n = high.count
            for k in max(0, frame - hit.frame)..<max(max(0, frame - hit.frame), min(n, frame + count - hit.frame)) {
                let v = hit.isBar ? high[k] : low[k], i = hit.frame + k - frame
                left[i] = max(-1, min(1, left[i] + v)); right[i] = max(-1, min(1, right[i] + v))
            }
            a += 1
        }
    }
}

/// What a singer hears: the mix with a metronome, or while recording, a bar of clicks before it.
public final class StudioSound: PlayableSound, @unchecked Sendable {
    private let mix: any PlayableSound
    private let metronome: Metronome?
    private let countIn: Metronome?
    /// Frames of the count-in, and where the music starts after it.
    public let lead: Int
    public let start: Int

    /// `from` is the place in seconds where the music starts. With `countIn`, a bar of clicks comes first. They lie on the beats
    /// of the song before that place, so that the music and its clicks go on in the same pulse.
    public init(_ mix: any PlayableSound, beats: BeatGrid?, isClicking: Bool, countIn: Bool = false, from: Double = 0) {
        self.mix = mix
        let rate = mix.sampleRate
        metronome = isClicking ? beats.map { Metronome($0, until: 600, sampleRate: rate) } : nil
        start = Int((from * rate).rounded())
        if countIn {
            if let beats {
                let last = Int((beats.beat(at: from) - 1e-3).rounded(.up)) - 1, first = last - max(1, beats.beatsPerBar) + 1, begin = beats.time(ofBeat: Double(first))
                let hits = (first...last).map { (frame: Int(((beats.time(ofBeat: Double($0)) - begin) * rate).rounded()), isBar: beats.startsBar($0)) }
                self.countIn = Metronome(hits: hits, sampleRate: rate)
                lead = Int(((from - begin) * rate).rounded())
            } else {
                // Without a beat, four seconds are counted.
                self.countIn = Metronome(hits: (0..<4).map { (frame: Int(Double($0) * rate), isBar: $0 == 0) }, sampleRate: rate)
                lead = Int(4 * rate)
            }
        } else {
            self.countIn = nil
            lead = 0
        }
    }

    public var sampleRate: Double { mix.sampleRate }
    /// While recording, silence follows the music, so that a singer can go on after its end.
    public var frameCount: Int { countIn == nil ? mix.frameCount : lead + max(mix.frameCount, Int(600 * mix.sampleRate)) - start }
    public func end(_ controls: MixControls) -> Int { countIn == nil ? mix.end(controls) : frameCount }

    public func render(from frame: Int, count: Int, controls: MixControls, left: UnsafeMutablePointer<Float>, right: UnsafeMutablePointer<Float>) {
        var done = 0
        if let countIn, frame < lead {
            done = min(count, lead - frame)
            for k in 0..<done { left[k] = 0; right[k] = 0 }
            countIn.add(from: frame, count: done, left, right)
        }
        guard done < count else { return }
        let from = frame + done - lead + (countIn == nil ? 0 : start), rest = count - done
        mix.render(from: from, count: rest, controls: controls, left: left + done, right: right + done)
        metronome?.add(from: from, count: rest, left + done, right + done)
    }
}

/// Finds where a new recording belongs in the song it was sung to (E09-REQ-14).
public struct OverdubTiming: Sendable {
    /// All in seconds of the clock that the whole device shares. At `playedAt` the system took the frame at `position`.
    public var playedAt: Double
    public var position: Double
    public var recordedAt: Double
    /// How late the sound leaves the headphones and how late it comes in from the microphone.
    public var outputDelay: Double
    public var inputDelay: Double
    /// What the singer set by ear, positive when recordings come too late.
    public var correction: Double

    public init(playedAt: Double, position: Double, recordedAt: Double, outputDelay: Double, inputDelay: Double, correction: Double = 0) {
        self.playedAt = playedAt; self.position = position; self.recordedAt = recordedAt
        self.outputDelay = outputDelay; self.inputDelay = inputDelay; self.correction = correction
    }

    /// The place in the song that the singer heard while the first sample was sung.
    public var firstSample: Double { position + (recordedAt - inputDelay) - (playedAt + outputDelay) - correction }

    /// The clip for a recording of `length` seconds. What was sung before `start`, during the count-in, is cut off but stays in the file.
    public func clip(file: String, length: Double, start: Double) -> Clip? {
        // A singer breathes in before the first beat.
        let begin = max(0, max(firstSample, start - 0.25)), from = begin - firstSample
        guard length - from > Clip.shortest else { return nil }
        return Clip(file: file, start: begin, from: from, length: length - from)
    }
}
