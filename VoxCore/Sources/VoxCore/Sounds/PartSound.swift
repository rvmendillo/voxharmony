import Foundation

/// Plays the parts of a track (AD-16). `font` is the bank with the sounds of the instruments.
public enum PartSound {
    /// Nil when the track has no parts, or when they need instruments and there are none.
    public static func make(_ track: Track, _ song: SongFrame, font: SoundFont?, sampleRate: Double, stop: StopSign? = nil) -> TrackSound? {
        if let drums = track.drums {
            let notes = (0..<song.barCount).flatMap { drums.notes(bar: $0, beatsPerBar: song.beats.beatsPerBar) }.filter { song.time(ofBeat: $0.beat) < song.length }
            if drums.kit == .mouth { return Beatbox.sound(of: notes, song, sampleRate: sampleRate) }
            return font.flatMap { play([(drums.kit.program, true, notes)], song, $0, sampleRate, stop) }
        }
        if let backing = track.backing, let kind = backing.kind {
            var spans: [(start: Double, end: Double, chord: Chord)] = []
            for span in song.chords {
                guard let chord = span.chord, span.start < song.length else { continue }
                // Chords begin on beats. A guess that lies beside one is moved onto it.
                let start = max(0, song.beat(at: span.start).rounded()), end = song.beat(at: min(span.end, song.length)).rounded()
                guard end > start else { continue }
                if let last = spans.last, last.chord == chord, last.end == start { spans[spans.count - 1].end = end } else { spans.append((start, end, chord)) }
            }
            let notes = backing.notes(spans, beatsPerBar: song.beats.beatsPerBar)
            return font.flatMap { play([(kind.chords, false, notes.chords), (kind.bass, false, notes.bass)], song, $0, sampleRate, stop) }
        }
        if let part = track.part { return font.flatMap { play([(part.program, part.isDrums, part.notes)], song, $0, sampleRate, stop) } }
        return nil
    }

    private static func play(_ parts: [(program: Int, isDrums: Bool, notes: [PartNote])], _ song: SongFrame, _ font: SoundFont, _ rate: Double, _ stop: StopSign?) -> TrackSound? {
        struct Event { var frame: Int, isOn: Bool, channel: Int, key: Int, velocity: Int }
        var events: [Event] = []
        let synth = Synthesizer(soundFont: font, sampleRate: rate)
        for (i, part) in parts.enumerated() {
            let channel = part.isDrums ? 9 : i
            synth.programChange(channel: channel, program: part.program)
            for note in part.notes {
                let start = song.time(ofBeat: note.beat), end = song.time(ofBeat: note.beat + note.length)
                guard start >= -0.001, start < 600 else { continue }
                let from = max(0, Int((start * rate).rounded())), velocity = min(127, max(1, Int((note.level * 118).rounded())))
                events.append(Event(frame: from, isOn: true, channel: channel, key: note.midi, velocity: velocity))
                events.append(Event(frame: max(from + 64, Int((end * rate).rounded())), isOn: false, channel: channel, key: note.midi, velocity: 0))
            }
        }
        guard let first = events.map(\.frame).min(), let last = events.map(\.frame).max() else { return TrackSound(first: 0, left: []) }
        // A key goes up before it is struck again.
        events.sort { ($0.frame, $0.isOn ? 1 : 0) < ($1.frame, $1.isOn ? 1 : 0) }
        let count = min(last - first + Int(1.5 * rate), Int(600 * rate) - first)
        var left = [Float](repeating: 0, count: count), right = left, at = 0, next = 0, isStopped = false
        left.withUnsafeMutableBufferPointer { l in
            right.withUnsafeMutableBufferPointer { r in
                while at < count {
                    while next < events.count, events[next].frame - first <= at {
                        let e = events[next]
                        if e.isOn { synth.noteOn(channel: e.channel, key: e.key, velocity: e.velocity) } else { synth.noteOff(channel: e.channel, key: e.key) }
                        next += 1
                    }
                    if stop?.isUp == true { isStopped = true; return }
                    let end = next < events.count ? min(count, events[next].frame - first) : count, n = min(8_192, end - at)
                    synth.render(left: l.baseAddress! + at, right: r.baseAddress! + at, frames: n)
                    at += n
                }
            }
        }
        if isStopped { return nil }
        // Strings end by themselves. What still sounds after a second and a half fades.
        let fade = min(count, Int(0.3 * rate))
        for i in 0..<fade { let g = Float(i) / Float(fade); left[count - 1 - i] *= g; right[count - 1 - i] *= g }
        return TrackSound(first: first, left: left, right: right)
    }
}

extension Beatbox {
    /// A drum pattern with the sounds of the mouth.
    static func sound(of notes: [PartNote], _ song: SongFrame, sampleRate: Double) -> TrackSound {
        let count = Int((song.length + 0.3) * sampleRate)
        var out = [Float](repeating: 0, count: count), random = SeededRandom(seed: 0xBEA7)
        let sounds = [Sound.kick, .snare, .hat, .snap].map { sound in (0..<3).map { _ in make(sound, sampleRate, &random) } }
        for note in notes {
            // Every drum has a sound of the mouth that comes near it. A long "ts" stands for an open hat.
            let sound: Sound = switch note.midi { case 36, 45, 50: .kick; case 38: .snare; case 37, 39: .snap; default: .hat }
            let hit = sounds[sound.rawValue][random.int(0...2)], from = Int(song.time(ofBeat: note.beat) * sampleRate), gain = Float(0.3 * note.level * random.double(0.9...1))
            let isLong = [46, 49].contains(note.midi), up = note.midi == 50 ? 1.6 : note.midi == 45 ? 1.25 : 1.0
            for i in 0..<max(0, min(isLong ? 3 * hit.count : Int(Double(hit.count) / up), count - from)) where from >= 0 {
                let place = isLong ? i % hit.count : min(hit.count - 1, Int(Double(i) * up))
                out[from + i] += (isLong ? sounds[2][i / hit.count][min(place, hit.count - 1)] * Float(pow(0.6, Double(i / hit.count))) : hit[place]) * gain
            }
        }
        return TrackSound(first: 0, left: out)
    }
}
