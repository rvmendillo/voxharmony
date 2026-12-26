import Foundation

/// Reads and writes standard MIDI files.
public struct MIDIFile: Equatable, Sendable {
    public enum Failure: Error { case notMIDI, unsupported }

    public struct Part: Equatable, Sendable {
        public var name: String
        public var program: Int
        public var isDrums: Bool
        /// In quarter notes from the start of the file.
        public var notes: [PartNote]
        /// Words under the notes, by the place of the note.
        public var words: [Int: String]
        public init(name: String, program: Int, isDrums: Bool = false, notes: [PartNote], words: [Int: String] = [:]) { self.name = name; self.program = program; self.isDrums = isDrums; self.notes = notes; self.words = words }
    }

    public var parts: [Part]
    /// Tempo changes: quarter note, and beats per minute from there on.
    public var tempos: [(beat: Double, bpm: Double)]
    public var beatsPerBar: Int
    /// Sharps of the key, or minus the flats. Only written.
    public var fifths: (count: Int, isMinor: Bool)?
    /// Words at places of the song, such as chord names. Only written.
    public var marks: [(beat: Double, text: String)] = []

    public init(parts: [Part], tempos: [(beat: Double, bpm: Double)] = [(0, 120)], beatsPerBar: Int = 4) { self.parts = parts; self.tempos = tempos; self.beatsPerBar = beatsPerBar }

    public static func == (a: MIDIFile, b: MIDIFile) -> Bool { a.parts == b.parts && a.beatsPerBar == b.beatsPerBar && a.tempos.map(\.beat) == b.tempos.map(\.beat) && a.tempos.map(\.bpm) == b.tempos.map(\.bpm) }

    // MARK: Reading

    public init(_ data: Data) throws {
        let b = [UInt8](data)
        var p = 0
        func number(_ at: Int, _ count: Int) throws -> Int {
            guard at >= 0, at + count <= b.count else { throw Failure.notMIDI }
            return b[at..<(at + count)].reduce(0) { $0 << 8 | Int($1) }
        }
        guard b.count > 14, Array(b[0..<4]) == Array("MThd".utf8) else { throw Failure.notMIDI }
        let division = try number(12, 2)
        guard division > 0, division & 0x8000 == 0 else { throw Failure.unsupported }
        let quarter = Double(division)
        p = 8 + (try number(4, 4))
        parts = []; tempos = []; beatsPerBar = 4
        var hasMetre = false
        /// Words of a track without notes of its own, as karaoke files have them.
        var loose: [(tick: Int, text: String)] = []
        while p + 8 <= b.count {
            let length = try number(p + 4, 4), isTrack = Array(b[p..<(p + 4)]) == Array("MTrk".utf8), end = min(b.count, p + 8 + length)
            var q = p + 8
            p = p + 8 + length
            guard isTrack else { continue }
            var tick = 0, status: UInt8 = 0, name = "", programs = [Int](repeating: 0, count: 16), open: [Int: [(tick: Int, velocity: Int)]] = [:]
            var words: [(tick: Int, text: String)] = [], notes: [Int: [PartNote]] = [:], first: [Int: Int] = [:]
            func length7() -> Int? {
                var v = 0
                for _ in 0..<4 { guard q < end else { return nil }; let c = b[q]; q += 1; v = v << 7 | Int(c & 0x7F); if c < 0x80 { return v } }
                return nil
            }
            func close(_ channel: Int, _ key: Int) {
                let place = channel << 8 | key
                guard let on = open[place]?.first else { return }
                open[place]!.removeFirst()
                notes[channel, default: []].append(PartNote(beat: Double(on.tick) / quarter, length: max(PartNote.shortest, Double(tick - on.tick) / quarter), midi: key, level: Double(on.velocity) / 127))
            }
            while q < end, let delta = length7(), q < end {
                tick += delta
                if b[q] >= 0x80 { status = b[q]; q += 1 }
                if status == 0xFF {
                    guard q < end else { break }
                    let kind = b[q]; q += 1
                    guard let n = length7(), q + n <= end else { break }
                    let body = Array(b[q..<(q + n)]); q += n
                    switch kind {
                    case 0x03: if name.isEmpty { name = String(decoding: body, as: UTF8.self) }
                    // Karaoke files write their words as lyrics, or as text beside the notes.
                    case 0x05, 0x01: if n > 0, body[0] != 0x40, kind == 0x05 || tick > 0 { words.append((tick, String(decoding: body, as: UTF8.self))) }
                    case 0x51 where n == 3:
                        let micros = body.reduce(0) { $0 << 8 | Int($1) }
                        if micros > 0 { tempos.append((Double(tick) / quarter, 60_000_000 / Double(micros))) }
                    case 0x58 where n >= 2 && !hasMetre:
                        beatsPerBar = max(1, min(12, Int((Double(body[0]) * 4 / pow(2, Double(min(6, body[1])))).rounded()))); hasMetre = true
                    default: break
                    }
                    if kind == 0x2F { break }
                } else if status == 0xF0 || status == 0xF7 {
                    guard let n = length7() else { break }
                    q += n
                } else {
                    guard status >= 0x80 else { throw Failure.notMIDI }
                    let kind = status & 0xF0, channel = Int(status & 0x0F), bytes = kind == 0xC0 || kind == 0xD0 ? 1 : 2
                    guard q + bytes <= end else { break }
                    let a = Int(b[q] & 0x7F), v = bytes == 2 ? Int(b[q + 1] & 0x7F) : 0
                    q += bytes
                    switch kind {
                    case 0x90 where v > 0: if first[channel] == nil { first[channel] = programs[channel] }; open[channel << 8 | a, default: []].append((tick, v))
                    case 0x90, 0x80: close(channel, a)
                    case 0xC0: programs[channel] = a
                    default: break
                    }
                }
            }
            for place in open.keys.sorted() { while open[place]?.isEmpty == false { close(place >> 8, place & 0xFF) } }
            if notes.isEmpty { loose += words }
            for channel in notes.keys.sorted() {
                let isDrums = channel == 9, program = first[channel] ?? 0
                let own = notes.count > 1 || name.isEmpty ? (isDrums ? "Drums" : InstrumentPart.name(program)) : name
                let sorted = notes[channel]!.sorted { ($0.beat, $0.midi) < ($1.beat, $1.midi) }
                var under: [Int: String] = [:]
                if !words.isEmpty, !isDrums {
                    let places = Dictionary(sorted.indices.map { (Int((sorted[$0].beat * quarter).rounded()), $0) }, uniquingKeysWith: { a, _ in a })
                    for word in words { if let i = places[word.tick] { under[i] = word.text } }
                }
                parts.append(Part(name: own, program: program, isDrums: isDrums, notes: sorted, words: under))
            }
        }
        if !loose.isEmpty, !parts.contains(where: { !$0.words.isEmpty }) {
            // They belong to the part that has a note under most of them.
            func under(_ part: Part) -> [Int: String] {
                let places = Dictionary(part.notes.indices.map { (Int((part.notes[$0].beat * quarter).rounded()), $0) }, uniquingKeysWith: { a, _ in a })
                return Dictionary(loose.compactMap { word in places[word.tick].map { ($0, word.text) } }, uniquingKeysWith: { a, _ in a })
            }
            let fits = parts.indices.filter { !parts[$0].isDrums }.map { (part: $0, words: under(parts[$0])) }
            // Of two that fit alike, the one with fewer notes sings: chords have more.
            if let best = fits.max(by: { ($0.words.count, -parts[$0.part].notes.count) < ($1.words.count, -parts[$1.part].notes.count) }) { parts[best.part].words = best.words }
        }
        if tempos.isEmpty { tempos = [(0, 120)] }
        tempos.sort { $0.beat < $1.beat }
    }

    // MARK: Writing

    static let quarter = 960

    /// Format 1: a track for the tempo, and one for each part.
    public func data() -> Data {
        func bytes(_ v: Int, _ count: Int) -> [UInt8] { (0..<count).reversed().map { UInt8(truncatingIfNeeded: v >> (8 * $0)) } }
        func length7(_ v: Int) -> [UInt8] {
            var out = [UInt8(v & 0x7F)], rest = v >> 7
            while rest > 0 { out.insert(UInt8(rest & 0x7F) | 0x80, at: 0); rest >>= 7 }
            return out
        }
        func chunk(_ events: [(tick: Int, order: Int, body: [UInt8])]) -> [UInt8] {
            var out: [UInt8] = [], last = 0
            for e in events.sorted(by: { ($0.tick, $0.order) < ($1.tick, $1.order) }) { out += length7(e.tick - last) + e.body; last = e.tick }
            out += [0, 0xFF, 0x2F, 0]
            return Array("MTrk".utf8) + bytes(out.count, 4) + out
        }
        func meta(_ kind: UInt8, _ body: [UInt8]) -> [UInt8] { [0xFF, kind] + length7(body.count) + body }
        func tick(_ beat: Double) -> Int { max(0, Int((beat * Double(MIDIFile.quarter)).rounded())) }
        var out = Array("MThd".utf8) + bytes(6, 4) + bytes(1, 2) + bytes(parts.count + 1, 2) + bytes(MIDIFile.quarter, 2)
        var song: [(tick: Int, order: Int, body: [UInt8])] = [(0, 0, meta(0x58, [UInt8(beatsPerBar), 2, 24, 8]))]
        if let fifths { song.append((0, 0, meta(0x59, [UInt8(bitPattern: Int8(fifths.count)), fifths.isMinor ? 1 : 0]))) }
        for tempo in tempos { song.append((tick(tempo.beat), 1, meta(0x51, bytes(Int((60_000_000 / tempo.bpm).rounded()), 3)))) }
        for mark in marks { song.append((tick(mark.beat), 2, meta(0x06, Array(mark.text.utf8)))) }
        out += chunk(song)
        // Fifteen channels are free for melodies. More parts than that go to a second port, or two would share an instrument.
        var melodies = 0
        let needsPorts = parts.filter { !$0.isDrums }.count > 15
        for part in parts {
            let place = melodies % 15, channel = part.isDrums ? 9 : place < 9 ? place : place + 1, port = part.isDrums ? 0 : melodies / 15
            if !part.isDrums { melodies += 1 }
            var events: [(tick: Int, order: Int, body: [UInt8])] = [(0, 0, meta(0x03, Array(part.name.utf8))), (0, 1, [0xC0 | UInt8(channel), UInt8(part.program)])]
            if needsPorts { events.insert((0, 0, meta(0x21, [UInt8(port)])), at: 0) }
            for (i, note) in part.notes.enumerated() {
                let key = UInt8(min(127, max(0, note.midi)))
                if let word = part.words[i] { events.append((tick(note.beat), 3, meta(0x05, Array(word.utf8)))) }
                events.append((tick(note.beat), 4, [0x90 | UInt8(channel), key, UInt8(min(127, max(1, Int((note.level * 127).rounded()))))]))
                // A note ends before the same key is struck again.
                events.append((max(tick(note.beat) + 1, tick(note.beat + note.length)), 2, [0x80 | UInt8(channel), key, 64]))
            }
            out += chunk(events)
        }
        return Data(out)
    }
}
