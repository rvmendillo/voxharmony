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

    /// Takes the last time back, after a tap at the wrong moment.
    public mutating func untap() {
        guard let i = lines.lastIndex(where: { $0.start != nil }) else { return }
        lines[i].start = nil
    }

    public mutating func clearTimes() { for i in lines.indices { lines[i].start = nil } }

    /// The same words on another timeline. A line that would begin before zero begins at zero.
    public func moved(by seconds: Double) -> Lyrics { Lyrics(lines: lines.map { Line(start: $0.start.map { max(0, $0 + seconds) }, text: $0.text) }) }

    public var plainText: String { lines.map(\.text).joined(separator: "\n") }

    /// Other words with the times that still fit: a line that only got a new spelling keeps its time.
    public func rewritten(as text: String) -> Lyrics {
        var new = Lyrics(text)
        guard !new.isTimed else { return new }
        if new.lines.count == lines.count {
            for i in new.lines.indices { new.lines[i].start = lines[i].start }
        } else {
            // From the front, as far as nothing has changed. After that nobody knows.
            for i in new.lines.indices { guard i < lines.count, new.lines[i].text == lines[i].text else { break }; new.lines[i].start = lines[i].start }
        }
        return new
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
