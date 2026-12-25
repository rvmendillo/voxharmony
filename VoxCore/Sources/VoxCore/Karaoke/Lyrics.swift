import Foundation

/// The words of a song, line by line, with the time at which each line begins (E11-REQ-03, 04).
public struct Lyrics: Codable, Hashable, Sendable {
    public struct Line: Codable, Hashable, Sendable {
        /// Seconds from the start of the song. Nil until somebody sets it.
        public var start: Double?
        /// Empty for a rest between two verses.
        public var text: String
        public init(start: Double? = nil, text: String) { self.start = start; self.text = text }
    }

    public var lines: [Line]
    public init(lines: [Line]) { self.lines = lines }

    /// Reads a file of words. Old files are written in the letters of Western Windows, which would look like Chinese in UTF-16.
    public init?(file data: Data) {
        let starts = data.prefix(2), hasMark = starts.elementsEqual([0xFF, 0xFE]) || starts.elementsEqual([0xFE, 0xFF])
        let zeros = data.prefix(4_000).filter { $0 == 0 }.count, isWide = hasMark || 4 * zeros > min(4_000, data.count)
        let text = isWide ? String(data: data, encoding: hasMark ? .utf16 : data.first == 0 ? .utf16BigEndian : .utf16LittleEndian)
            : String(data: data, encoding: .utf8) ?? String(data: data, encoding: .windowsCP1252) ?? String(data: data, encoding: .isoLatin1)
        self.init(text ?? "")
        if isEmpty { return nil }
    }

    /// Reads an LRC file, or plain text with one line for each line that is sung.
    public init(_ text: String) {
        var timed: [Line] = [], plain: [Line] = [], offset = 0.0
        for raw in text.replacingOccurrences(of: "\r\n", with: "\n").components(separatedBy: CharacterSet(charactersIn: "\n\r")) {
            var rest = Substring(raw.trimmingCharacters(in: .whitespaces).drop { $0 == "\u{FEFF}" }), times: [Double] = [], isTag = false
            while rest.first == "[", let close = rest.firstIndex(of: "]") {
                let tag = rest[rest.index(after: rest.startIndex)..<close]
                if let time = Lyrics.seconds(tag) {
                    times.append(time)
                } else if tag.lowercased().hasPrefix("offset:"), let shift = Double(tag.dropFirst(7).trimmingCharacters(in: .whitespaces)) {
                    // Positive means that the words come earlier.
                    offset = shift / 1_000; isTag = true
                } else if ["ti:", "ar:", "al:", "au:", "by:", "re:", "ve:", "length:", "la:", "#:"].contains(where: { tag.lowercased().hasPrefix($0) }) {
                    isTag = true
                } else { break }
                rest = rest[rest.index(after: close)...].drop { $0 == " " }
            }
            let words = Lyrics.withoutWordTimes(rest)
            if !times.isEmpty { timed += times.map { Line(start: $0, text: words) } } else if !isTag, !words.isEmpty { plain.append(Line(text: words)) }
        }
        if timed.isEmpty { lines = plain; return }
        let order = timed.enumerated().sorted { ($0.element.start ?? 0, $0.offset) < ($1.element.start ?? 0, $1.offset) }
        lines = order.map { Line(start: max(0, ($0.element.start ?? 0) - offset), text: $0.element.text) }
    }

    /// "mm:ss.xx", also with hours or without the fraction.
    private static func seconds(_ tag: Substring) -> Double? {
        let parts = tag.split(separator: ":", omittingEmptySubsequences: false)
        guard (2...3).contains(parts.count), parts.allSatisfy({ !$0.isEmpty && $0.allSatisfy { $0.isNumber || $0 == "." } }) else { return nil }
        var sum = 0.0
        for part in parts { guard let v = Double(part), v.isFinite else { return nil }; sum = sum * 60 + v }
        return sum < 86_400 ? sum : nil
    }

    /// Some files give every word a time in angle brackets. The app follows whole lines.
    private static func withoutWordTimes(_ text: Substring) -> String {
        var out = "", rest = text
        while let open = rest.firstIndex(of: "<") {
            out += rest[..<open]
            guard let close = rest[open...].firstIndex(of: ">") else { return out + rest[open...] }
            if seconds(rest[rest.index(after: open)..<close]) == nil { out += rest[open...close] }
            rest = rest[rest.index(after: close)...]
        }
        return (out + rest).split(separator: " ").joined(separator: " ")
    }

    public var isEmpty: Bool { lines.allSatisfy { $0.text.isEmpty } }
    /// True when every line can light up at its time.
    public var isTimed: Bool { !lines.isEmpty && lines.allSatisfy { $0.start != nil } }
    /// The next line that needs a time.
    public var nextWithoutTime: Int? { lines.firstIndex { $0.start == nil } }

    /// The line that is sung at a time. Nil before the first one, and while there are no times.
    public func index(at time: Double) -> Int? {
        guard isTimed else { return nil }
        return lines.lastIndex { ($0.start ?? .infinity) <= time }
    }

    /// Gives the next line without a time the time at which the singer tapped. It never lies before the line above it.
    public mutating func tap(at time: Double) {
        guard let i = nextWithoutTime else { return }
        lines[i].start = max(i > 0 ? lines[i - 1].start ?? 0 : 0, time)
    }

    /// Takes the last tap back. Returns the time that the line had, so that the song can go back there.
    @discardableResult
    public mutating func untap() -> Double? {
        let i = (nextWithoutTime ?? lines.count) - 1
        guard i >= 0 else { return nil }
        defer { lines[i].start = nil }
        return lines[i].start
    }

    public mutating func clearTimes() { for i in lines.indices { lines[i].start = nil } }

    /// The same words on another timeline. A line that would begin before zero begins at zero.
    public func moved(by seconds: Double) -> Lyrics { Lyrics(lines: lines.map { Line(start: $0.start.map { max(0, $0 + seconds) }, text: $0.text) }) }

    public var plainText: String { lines.map(\.text).joined(separator: "\n") }

    /// Other words with the times that still fit. Lines that did not change keep theirs, also when lines were put between them,
    /// and so does a line that only got a new spelling.
    public func rewritten(as text: String) -> Lyrics {
        if text == plainText { return self }
        let typed = Lyrics(text)
        if typed.isTimed || typed.lines.isEmpty { return typed }
        let clean = text.replacingOccurrences(of: "\r\n", with: "\n").components(separatedBy: CharacterSet(charactersIn: "\n\r"))
        var new = clean.map { Line(text: $0.split(separator: " ").joined(separator: " ")) }
        // The longest row of lines that both have.
        let n = lines.count, m = new.count
        guard n * m < 4_000_000 else { return typed }
        var common = [[Int]](repeating: [Int](repeating: 0, count: m + 1), count: n + 1)
        for i in stride(from: n - 1, through: 0, by: -1) {
            for j in stride(from: m - 1, through: 0, by: -1) {
                common[i][j] = lines[i].text == new[j].text ? common[i + 1][j + 1] + 1 : max(common[i + 1][j], common[i][j + 1])
            }
        }
        var i = 0, j = 0, from = (old: 0, new: 0), isRest = [Bool](repeating: false, count: m)
        /// Between two lines that stayed, as many new ones as old ones are the old ones in another spelling.
        func pair(_ old: Range<Int>, _ next: Range<Int>) {
            let words = next.filter { !new[$0].text.isEmpty }, before = old.filter { !lines[$0].text.isEmpty }
            guard words.count == before.count else { return }
            for (k, l) in zip(words, before) { new[k].start = lines[l].start }
        }
        while i < n, j < m {
            if lines[i].text == new[j].text {
                pair(from.old..<i, from.new..<j)
                new[j].start = lines[i].start; isRest[j] = new[j].text.isEmpty
                i += 1; j += 1; from = (i, j)
            } else if common[i + 1][j] >= common[i][j + 1] { i += 1 } else { j += 1 }
        }
        pair(from.old..<n, from.new..<m)
        // An empty line that is no rest of the old words only parts two verses.
        return Lyrics(lines: new.indices.filter { !new[$0].text.isEmpty || isRest[$0] }.map { new[$0] })
    }

    public func lrc(title: String = "") -> String {
        let head = title.isEmpty ? "" : "[ti:\(title.filter { $0 != "]" && !$0.isNewline })]\n"
        return head + lines.map { line in
            guard let start = line.start else { return line.text }
            let hundredths = Int((start * 100).rounded()), s = hundredths / 100
            func two(_ n: Int) -> String { n < 10 ? "0\(n)" : "\(n)" }
            return "[\(two(s / 60)):\(two(s % 60)).\(two(hundredths % 100))]\(line.text)"
        }.joined(separator: "\n") + "\n"
    }
}
