import Foundation

private func xml(_ text: String) -> String {
    let clean = String(text.unicodeScalars.filter { $0.value >= 32 || $0 == "\n" || $0 == "\t" })
    return clean.replacingOccurrences(of: "&", with: "&amp;").replacingOccurrences(of: "<", with: "&lt;").replacingOccurrences(of: ">", with: "&gt;").replacingOccurrences(of: "\"", with: "&quot;")
}

extension Score {
    /// E08-REQ-06, for Sibelius, MuseScore and others.
    public func musicXML() -> String {
        var out = """
        <?xml version="1.0" encoding="UTF-8"?>
        <score-partwise version="4.0">
          <work><work-title>\(xml(title))</work-title></work>
          <identification><encoding><software>VoxHarmony Studio</software></encoding></identification>
          <part-list>

        """
        for (i, part) in parts.enumerated() { out += "    <score-part id=\"P\(i + 1)\"><part-name>\(xml(part.name))</part-name></score-part>\n" }
        out += "  </part-list>\n"
        for (i, part) in parts.enumerated() {
            out += "  <part id=\"P\(i + 1)\">\n"
            for bar in 0..<barCount { out += measure(part, bar, isLead: i == 0) }
            out += "  </part>\n"
        }
        return out + "</score-partwise>\n"
    }

    private func measure(_ part: Part, _ bar: Int, isLead: Bool) -> String {
        let from = start(ofBar: bar)
        var out = "    <measure number=\"\(bar + firstNumber)\"\(bar == 0 && firstNumber == 0 ? " implicit=\"yes\"" : "")>\n"
        if bar == 0 {
            out += "      <attributes><divisions>4</divisions><key><fifths>\(key?.fifths ?? 0)</fifths><mode>\(key?.mode.rawValue ?? "major")</mode></key>"
            out += "<time><beats>\(beatsPerBar)</beats><beat-type>4</beat-type></time>"
            out += part.isBass ? "<clef><sign>F</sign><line>4</line></clef>" : "<clef><sign>G</sign><line>2</line></clef>"
            out += "</attributes>\n"
            if isLead {
                let bpm = tempo
                out += "      <direction placement=\"above\"><direction-type><metronome><beat-unit>quarter</beat-unit><per-minute>\(Int(bpm.rounded()))</per-minute></metronome></direction-type><sound tempo=\"\(String(format: "%.2f", bpm))\"/></direction>\n"
            }
        }
        var waiting = isLead ? signs(inBar: bar) : []
        for symbol in symbols(part, bar: bar) {
            while let sign = waiting.first, sign.start < from + symbol.at + symbol.length { out += harmony(sign, offset: max(0, sign.start - from - symbol.at)); waiting.removeFirst() }
            out += "      <note>"
            if let midi = symbol.midi {
                let s = Spelling(midi, in: key)
                out += "<pitch><step>\(s.name)</step>\(s.alter != 0 ? "<alter>\(s.alter)</alter>" : "")<octave>\(s.octave)</octave></pitch>"
            } else {
                out += symbol.length == barLength ? "<rest measure=\"yes\"/>" : "<rest/>"
            }
            out += "<duration>\(symbol.length)</duration>"
            if symbol.isContinued, symbol.midi != nil { out += "<tie type=\"stop\"/>" }
            if symbol.isTied { out += "<tie type=\"start\"/>" }
            out += "<voice>1</voice>"
            if symbol.midi != nil || symbol.length != barLength {
                out += "<type>\([1: "whole", 2: "half", 4: "quarter", 8: "eighth", 16: "16th"][symbol.value]!)</type>\(symbol.isDotted ? "<dot/>" : "")"
            }
            if symbol.midi != nil, symbol.isTied || symbol.isContinued {
                out += "<notations>\(symbol.isContinued ? "<tied type=\"stop\"/>" : "")\(symbol.isTied ? "<tied type=\"start\"/>" : "")</notations>"
            }
            if let syllable = symbol.syllable { out += "<lyric number=\"1\"><syllabic>single</syllabic><text>\(xml(syllable))</text></lyric>" }
            out += "</note>\n"
        }
        return out + "    </measure>\n"
    }

    private func harmony(_ sign: Sign, offset: Int) -> String {
        let root = Spelling(60 + sign.chord.root, in: key)
        let kind: String = switch sign.chord.kind {
        case .major: "major"
        case .minor: "minor"
        case .dominant7: "dominant"
        case .major7: "major-seventh"
        case .minor7: "minor-seventh"
        case .sus4: "suspended-fourth"
        case .sus2: "suspended-second"
        case .diminished: "diminished"
        case .halfDiminished: "half-diminished"
        case .diminished7: "diminished-seventh"
        case .augmented: "augmented"
        }
        return "      <harmony><root><root-step>\(root.name)</root-step>\(root.alter != 0 ? "<root-alter>\(root.alter)</root-alter>" : "")</root><kind text=\"\(xml(sign.chord.kind.suffix))\">\(kind)</kind>\(offset > 0 ? "<offset>\(offset)</offset>" : "")</harmony>\n"
    }

    /// E08-REQ-07. The notes are those that were sung, not the ones on paper. Bar one of the score is a bar line of the file,
    /// and time zero of the song is where the stems begin.
    public func midi(tracks: [Track] = [], song: SongFrame? = nil) -> MIDIFile {
        // The file begins with whole bars, so that the stems and the bars of another program agree. They hold the pickup and
        // the silence before it.
        let silence = max(0, pickup.first ?? firstBar), needed = Double(pickup.count) + (silence > 0.02 ? 1 : 0), bar = Double(beatsPerBar)
        let wait = (max(needed, startBeats.rounded()) / bar).rounded(.up) * bar
        func moved(_ note: PartNote) -> PartNote { var n = note; n.beat = max(0, n.beat + wait); return n }
        var out = parts.map { part in
            MIDIFile.Part(name: part.name, program: part.program, isDrums: part.isDrums, notes: part.sung.map(moved),
                          words: Dictionary(uniqueKeysWithValues: part.notes.enumerated().compactMap { i, n in n.syllable.map { (i, $0) } }))
        }
        if let song {
            let shift = song.beat(at: firstBar)
            func add(_ name: String, _ program: Int, isDrums: Bool = false, _ notes: [PartNote]) {
                guard !notes.isEmpty else { return }
                out.append(MIDIFile.Part(name: name, program: program, isDrums: isDrums, notes: notes.map { note in var n = note; n.beat = max(0, n.beat - shift + wait); return n }))
            }
            // Everything else that plays notes. Melodies of instruments are on paper already.
            for track in tracks {
                if let drums = track.drums {
                    add(track.name, 0, isDrums: true, drums.notes(in: song))
                } else if let part = track.part, part.isDrums {
                    add(track.name, 0, isDrums: true, part.notes)
                } else if let backing = track.backing, let kind = backing.kind {
                    let notes = backing.notes(in: song)
                    add(track.name, kind.chords, notes.chords)
                    add(track.name + " bass", kind.bass, notes.bass)
                }
            }
        }
        // What comes before bar one lasts exactly as long as in the song.
        var speeds: [(beat: Double, bpm: Double)] = []
        func speed(_ beats: Double, _ seconds: Double) -> Double { min(10_000, max(4, 60 * beats / max(0.001, seconds))) }
        let still = wait - Double(pickup.count)
        if still > 0 { speeds.append((0, silence > 0.02 ? speed(still, silence) : 10_000)) }
        for (i, time) in pickup.enumerated() {
            let next = i + 1 < pickup.count ? pickup[i + 1] : firstBar
            speeds.append((still + Double(i), speed(1, next - max(0, time))))
        }
        speeds += tempos.map { ($0.beat + wait, $0.bpm) }
        if firstBar < 0, let first = tempos.first?.bpm {
            // Bar one began before the recording did. Its first beats are as short as what is left of them.
            let beat = 60 / first, gone = Int((-firstBar / beat).rounded(.down)), rest = Double(gone + 1) * beat + firstBar
            var early: [(beat: Double, bpm: Double)] = gone > 0 ? [(wait, 10_000)] : []
            early.append((wait + Double(gone), speed(1, rest)))
            speeds.removeAll { $0.beat >= wait && $0.beat < wait + Double(gone + 1) }
            if !speeds.contains(where: { $0.beat == wait + Double(gone + 1) }) { early.append((wait + Double(gone + 1), first)) }
            speeds = (speeds + early).sorted { $0.beat < $1.beat }
        }
        var file = MIDIFile(parts: out, tempos: speeds, beatsPerBar: beatsPerBar)
        file.fifths = key.map { ($0.fifths, $0.mode == .minor) }
        file.marks = chords.map { (max(0, Double($0.start) / 4 + wait), $0.chord.name(in: key)) }
        return file
    }

    /// Beats from the start of the song to bar one, at the tempo of bar one.
    var startBeats: Double { max(0, firstBar) * (tempos.first?.bpm ?? 100) / 60 }
}

/// A file of files without compression, as DAWproject needs it. It is written piece by piece, so that stems of any size fit.
public final class ZipWriter {
    private let handle: FileHandle
    private var directory = Data(), count: UInt16 = 0, at: UInt32 = 0
    public enum Failure: Error { case tooLarge }

    public init(_ url: URL) throws {
        guard FileManager.default.createFile(atPath: url.path, contents: nil) else { throw CocoaError(.fileWriteUnknown) }
        handle = try FileHandle(forWritingTo: url)
    }

    private static let table: [UInt32] = (0..<256).map { i in (0..<8).reduce(UInt32(i)) { c, _ in c & 1 != 0 ? 0xEDB8_8320 ^ (c >> 1) : c >> 1 } }

    private static func bytes(_ v: UInt32, _ n: Int) -> [UInt8] { (0..<n).map { UInt8(truncatingIfNeeded: v >> (8 * UInt32($0))) } }

    public func add(_ name: String, _ data: Data) throws { try add(name, size: data.count) { body in try body(data) } }

    public func add(_ name: String, file: URL) throws {
        let size = (try FileManager.default.attributesOfItem(atPath: file.path)[.size] as? NSNumber)?.intValue ?? 0
        try add(name, size: size) { body in
            let input = try FileHandle(forReadingFrom: file)
            defer { try? input.close() }
            while let block = try input.read(upToCount: 1 << 20), !block.isEmpty { try body(block) }
        }
    }

    private func add(_ name: String, size: Int, _ write: ((Data) throws -> Void) throws -> Void) throws {
        guard size + Int(at) + name.utf8.count + 100 < Int(UInt32.max) else { throw Failure.tooLarge }
        let title = Array(name.utf8), start = at
        // Names in UTF-8, and one fixed date, because the same song should give the same file.
        func head(_ crc: UInt32) -> [UInt8] {
            var out: [UInt8] = [20, 0, 0, 8, 0, 0, 0, 0, 0x21, 0x5B]
            out += Self.bytes(crc, 4)
            out += Self.bytes(UInt32(size), 4)
            out += Self.bytes(UInt32(size), 4)
            out += Self.bytes(UInt32(title.count), 2)
            out += [0, 0]
            return out
        }
        var local: [UInt8] = [0x50, 0x4B, 3, 4]
        local += head(0)
        local += title
        try handle.write(contentsOf: Data(local))
        var crc: UInt32 = 0xFFFF_FFFF, written = 0
        try write { block in
            block.withUnsafeBytes { raw in for b in raw { crc = Self.table[Int((crc ^ UInt32(b)) & 0xFF)] ^ (crc >> 8) } }
            written += block.count
            try self.handle.write(contentsOf: block)
        }
        guard written == size else { throw CocoaError(.fileReadCorruptFile) }
        crc = ~crc
        at += UInt32(30 + title.count + size)
        try handle.seek(toOffset: UInt64(start) + 14)
        try handle.write(contentsOf: Data(Self.bytes(crc, 4)))
        try handle.seekToEnd()
        directory.append(contentsOf: [0x50, 0x4B, 1, 2, 20, 0] as [UInt8])
        directory.append(contentsOf: head(crc))
        directory.append(contentsOf: [UInt8](repeating: 0, count: 10))
        directory.append(contentsOf: Self.bytes(start, 4))
        directory.append(contentsOf: title)
        count += 1
    }

    public func close() throws {
        let size = UInt32(directory.count), n = Self.bytes(UInt32(count), 2)
        var end: [UInt8] = [0x50, 0x4B, 5, 6, 0, 0, 0, 0]
        end += n
        end += n
        end += Self.bytes(size, 4)
        end += Self.bytes(at, 4)
        end += [0, 0]
        try handle.write(contentsOf: directory)
        try handle.write(contentsOf: Data(end))
        try handle.close()
    }
}

/// The song as a project for Cubase, Studio One, Bitwig and others that read DAWproject (E08-REQ-09).
public enum DAWProject {
    public struct Stem: Sendable {
        public var name: String, path: String, duration: Double, sampleRate: Double, strip: Strip
        public init(name: String, path: String, duration: Double, sampleRate: Double, strip: Strip) { self.name = name; self.path = path; self.duration = duration; self.sampleRate = sampleRate; self.strip = strip }
    }

    /// The stems lie in seconds and the notes in beats, each on tracks of their own.
    public static func project(_ score: Score, midi: MIDIFile, stems: [Stem]) -> String {
        func n(_ v: Double) -> String { String(format: "%.6f", locale: Locale(identifier: "en_US_POSIX"), v) }
        var id = 0
        func next() -> String { id += 1; return "id\(id)" }
        let master = next()
        func channel(_ strip: Strip) -> String {
            let pan = (min(1, max(-1, strip.pan)) + 1) / 2
            return """
                  <Channel audioChannels="2" destination="\(master)" role="regular" solo="\(strip.isSoloed)" id="\(next())">
                    <Mute value="\(strip.isMuted)" id="\(next())" name="Mute"/>
                    <Pan max="1.000000" min="0.000000" unit="normalized" value="\(n(pan))" id="\(next())" name="Pan"/>
                    <Volume max="2.000000" min="0.000000" unit="linear" value="\(n(min(2, strip.level)))" id="\(next())" name="Volume"/>
                  </Channel>

            """
        }
        var tracks = "", lanes = ""
        for stem in stems {
            let track = next()
            tracks += "    <Track contentType=\"audio\" loaded=\"true\" id=\"\(track)\" name=\"\(xml(stem.name))\">\n" + channel(stem.strip) + "    </Track>\n"
            lanes += """
                  <Lanes track="\(track)" id="\(next())">
                    <Clips timeUnit="seconds" id="\(next())">
                      <Clip time="0.0" duration="\(n(stem.duration))" contentTimeUnit="seconds" playStart="0.0" name="\(xml(stem.name))">
                        <Audio channels="2" duration="\(n(stem.duration))" sampleRate="\(Int(stem.sampleRate))" timeUnit="seconds" id="\(next())"><File path="\(xml(stem.path))"/></Audio>
                      </Clip>
                    </Clips>
                  </Lanes>

            """
        }
        for part in midi.parts {
            let track = next(), end = (part.notes.map { $0.beat + $0.length }.max() ?? 0).rounded(.up)
            // The notes are for another instrument. Until there is one, they must not double the stems.
            tracks += "    <Track contentType=\"notes\" loaded=\"true\" id=\"\(track)\" name=\"\(xml(part.name)) (notes)\">\n" + channel(Strip(level: 0.7, isMuted: true)) + "    </Track>\n"
            lanes += "      <Lanes track=\"\(track)\" id=\"\(next())\">\n        <Clips id=\"\(next())\">\n          <Clip time=\"0.0\" duration=\"\(n(max(1, end)))\" playStart=\"0.0\">\n            <Notes id=\"\(next())\">\n"
            for note in part.notes { lanes += "              <Note time=\"\(n(note.beat))\" duration=\"\(n(note.length))\" channel=\"\(part.isDrums ? 9 : 0)\" key=\"\(note.midi)\" vel=\"\(n(note.level))\" rel=\"\(n(note.level))\"/>\n" }
            lanes += "            </Notes>\n          </Clip>\n        </Clips>\n      </Lanes>\n"
        }
        let tempo = next(), metre = next()
        var points = ""
        if midi.tempos.count > 1 {
            points = "    <TempoAutomation timeUnit=\"beats\" unit=\"bpm\" id=\"\(next())\">\n      <Target parameter=\"\(tempo)\"/>\n"
            for t in midi.tempos { points += "      <RealPoint time=\"\(n(t.beat))\" value=\"\(n(t.bpm))\" interpolation=\"hold\"/>\n" }
            points += "    </TempoAutomation>\n"
        }
        return """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <Project version="1.0">
          <Application name="VoxHarmony Studio" version="1.0"/>
          <Transport>
            <Tempo max="10000.000000" min="4.000000" unit="bpm" value="\(n(midi.tempos.first?.bpm ?? 120))" id="\(tempo)" name="Tempo"/>
            <TimeSignature denominator="4" numerator="\(midi.beatsPerBar)" id="\(metre)"/>
          </Transport>
          <Structure>
        \(tracks)    <Track contentType="audio notes" loaded="true" id="\(next())" name="Master">
              <Channel audioChannels="2" role="master" solo="false" id="\(master)">
                <Volume max="2.000000" min="0.000000" unit="linear" value="1.000000" id="\(next())" name="Volume"/>
              </Channel>
            </Track>
          </Structure>
          <Arrangement id="\(next())">
            <Lanes timeUnit="beats" id="\(next())">
        \(lanes)    </Lanes>
        \(points)  </Arrangement>
        </Project>

        """
    }

    public static func metadata(_ title: String) -> String { "<?xml version=\"1.0\" encoding=\"UTF-8\" standalone=\"yes\"?>\n<MetaData>\n  <Title>\(xml(title))</Title>\n</MetaData>\n" }
}

extension WAVFile {
    /// Adds a time stamp of zero to a WAV file, so that programs put it at the start of the song (E08-REQ-08).
    public static func stamp(_ url: URL, name: String) throws {
        func text(_ s: String, _ n: Int) -> [UInt8] { let b = Array(s.utf8.prefix(n)); return b + [UInt8](repeating: 0, count: n - b.count) }
        func little(_ v: Int, _ n: Int) -> [UInt8] { (0..<n).map { UInt8(truncatingIfNeeded: v >> (8 * $0)) } }
        // Description, originator, its reference, date, time, the time stamp, version, and what belongs to later versions.
        var body = text(name, 256)
        body += text("VoxHarmony Studio", 32)
        body += text("", 32)
        body += text("2000-01-01", 10)
        body += text("00:00:00", 8)
        body += little(0, 8)
        body += little(1, 2)
        body += [UInt8](repeating: 0, count: 64 + 190)
        let handle = try FileHandle(forUpdating: url)
        defer { try? handle.close() }
        var end = try handle.seekToEnd()
        if end % 2 == 1 { try handle.write(contentsOf: Data([0])); end += 1 }
        try handle.write(contentsOf: Data(Array("bext".utf8) + little(body.count, 4)))
        try handle.write(contentsOf: Data(body))
        end += UInt64(8 + body.count)
        try handle.seek(toOffset: 4)
        try handle.write(contentsOf: Data(little(Int(end) - 8, 4)))
    }
}
