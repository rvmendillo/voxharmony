import Foundation

/// Where everything of a score lies on paper. The unit is the space between two lines of a staff. The app only draws the
/// marks, on the screen and in the PDF alike.
public struct ScoreLayout: Equatable, Sendable {
    public enum Mark: Equatable, Sendable {
        /// From, to, and how thick.
        case line(Double, Double, Double, Double, Double)
        /// A sign of the music font at its origin. The font is four spaces high.
        case sign(String, Double, Double)
        /// Text at the left end of its baseline, or around its middle, with its height.
        case text(String, Double, Double, Double, isCentred: Bool, isBold: Bool)
        /// A tie from left to right. Up when the last number is negative.
        case tie(Double, Double, Double, Double)
    }

    public struct Page: Equatable, Sendable { public var marks: [Mark] = []; public var height: Double = 0 }
    /// The frame of a bar, for the mark that follows the music.
    public struct Bar: Equatable, Sendable { public var page: Int, x: Double, y: Double, width: Double, height: Double }

    public private(set) var pages: [Page] = [Page()]
    public private(set) var bars: [Bar] = []

    private static let staffGap = 10.5, margin = 1.0
    private static let sharpSteps = [38, 35, 39, 36, 33, 37, 34], flatSteps = [34, 37, 33, 36, 32, 35, 31]

    /// Points for one space, so that a whole system with every part fits on a page of `height` points.
    public static func space(for score: Score, usual: Double, height: Double) -> Double {
        min(usual, height / (Double(max(0, score.parts.count - 1)) * staffGap + 4 + 15))
    }

    /// With `height`, the score is cut into pages. Without it, everything is on one long page.
    public init(_ score: Score, width: Double, height: Double? = nil) {
        guard !score.parts.isEmpty else { return }
        let names = min(12, 1 + 0.75 * Double(score.parts.map(\.name.count).max() ?? 0)), left = ScoreLayout.margin + names
        let signs = abs(score.key?.fifths ?? 0), head = 3.6 + Double(signs) * 1.0, metre = 2.4
        let widths = (0..<score.barCount).map { ScoreLayout.slots(score, $0).width }
        let full = width - left - ScoreLayout.margin
        var y = 1.0
        pages[0].marks.append(.text(score.title, width / 2, y + 2.4, 2.6, isCentred: true, isBold: true))
        y += 4
        let tempo = "\u{2669} = \(Int(score.tempo.rounded()))"
        pages[0].marks.append(.text(score.hasBeat ? tempo : "Freely", left, y + 1.4, 1.6, isCentred: false, isBold: false))
        y += 4.5
        let tall = Double(score.parts.count - 1) * ScoreLayout.staffGap + 4
        var bar = 0
        while bar < score.barCount {
            let front = head + (bar == 0 ? metre : 0)
            var count = 1, used = front + widths[bar]
            while bar + count < score.barCount, used + widths[bar + count] <= full { used += widths[bar + count]; count += 1 }
            if let height, y + tall + 5 > height, !(pages.count == 1 && bar == 0) {
                pages[pages.count - 1].height = height
                pages.append(Page())
                y = 5
            }
            let isLast = bar + count == score.barCount
            // The last line is only stretched when it is nearly full.
            let stretch = isLast && used < 0.7 * full ? min(1.25, (full - front) / max(1, used - front)) : (full - front) / max(1, used - front)
            system(score, bars: bar..<(bar + count), widths: widths, stretch: stretch, left: left, top: y, front: front)
            y += tall + 10.5
            bar += count
        }
        pages[pages.count - 1].height = height ?? y
    }

    /// Where the notes of a bar lie from left to right, as distances from its start, and how wide it is before stretching.
    private static func slots(_ score: Score, _ bar: Int) -> (places: [Int: Double], width: Double) {
        var starts: Set<Int> = [0]
        for part in score.parts { for symbol in score.symbols(part, bar: bar) { starts.insert(symbol.at) } }
        let sorted = starts.sorted(), steps: [(Double, Double)] = [(1, 2.5), (2, 3.1), (4, 3.9), (8, 5.2), (16, 7.2)]
        var places: [Int: Double] = [:], x = 1.6
        for (i, at) in sorted.enumerated() {
            places[at] = x
            let gap = Double((i + 1 < sorted.count ? sorted[i + 1] : score.barLength) - at)
            var size = 7.2
            for k in 1..<steps.count where gap <= steps[k].0 {
                let share = (gap - steps[k - 1].0) / (steps[k].0 - steps[k - 1].0)
                size = steps[k - 1].1 + share * (steps[k].1 - steps[k - 1].1)
                break
            }
            x += size
        }
        return (places, x + 0.4)
    }

    private mutating func add(_ mark: Mark) { pages[pages.count - 1].marks.append(mark) }

    private mutating func system(_ score: Score, bars range: Range<Int>, widths: [Double], stretch: Double, left: Double, top: Double, front: Double) {
        let right = left + front + range.reduce(0) { $0 + widths[$1] } * stretch, bottom = top + Double(score.parts.count - 1) * ScoreLayout.staffGap + 4
        for (p, part) in score.parts.enumerated() {
            let y = top + Double(p) * ScoreLayout.staffGap
            for line in 0..<5 { add(.line(left, y + Double(line), right, y + Double(line), 0.13)) }
            add(.text(part.name, ScoreLayout.margin, y + 2.5, 1.5, isCentred: false, isBold: false))
            add(.sign(part.isBass ? "\u{E062}" : "\u{E050}", left + 0.5, y + (part.isBass ? 1 : 3)))
            let fifths = score.key?.fifths ?? 0, steps = fifths > 0 ? ScoreLayout.sharpSteps : ScoreLayout.flatSteps
            for i in 0..<abs(fifths) {
                add(.sign(fifths > 0 ? "\u{E262}" : "\u{E260}", left + 3.5 + Double(i), y + ScoreLayout.height(steps[i] - (part.isBass ? 14 : 0), part.isBass)))
            }
            if range.lowerBound == 0 {
                let x = left + front - 2.2
                for (k, digit) in String(score.beatsPerBar).enumerated() { add(.sign(ScoreLayout.digit(digit), x + 1.6 * Double(k), y + 1)) }
                add(.sign(ScoreLayout.digit("4"), x + (score.beatsPerBar > 9 ? 0.8 : 0), y + 3))
            }
        }
        add(.line(left, top, left, bottom, 0.16))
        var x = left + front
        for bar in range {
            let slots = ScoreLayout.slots(score, bar), wide = slots.width * stretch
            func place(_ at: Int) -> Double { x + (slots.places[at] ?? 0) * stretch }
            for (p, part) in score.parts.enumerated() { measure(score, part, bar, y: top + Double(p) * ScoreLayout.staffGap, end: x + wide, isLast: bar == range.upperBound - 1, isFirst: bar == range.lowerBound, place) }
            chords(score, bar, y: top - 3.4, slots.places.keys.sorted(), x + wide, place)
            let isEnd = bar == score.barCount - 1
            add(.line(x + wide - (isEnd ? 0.7 : 0), top, x + wide - (isEnd ? 0.7 : 0), bottom, 0.16))
            if isEnd { add(.line(x + wide - 0.2, top, x + wide - 0.2, bottom, 0.5)) }
            if bar == range.lowerBound, bar > 0 { add(.text("\(bar + score.firstNumber)", left, top - 1, 1.2, isCentred: false, isBold: false)) }
            bars.append(Bar(page: pages.count - 1, x: x, y: top - 4, width: wide, height: bottom - top + 7))
            x += wide
        }
    }

    private static func digit(_ c: Character) -> String { String(UnicodeScalar(0xE080 + UInt32(c.wholeNumberValue ?? 0))!) }

    /// Distance of a step from the top line.
    private static func height(_ step: Int, _ isBass: Bool) -> Double { 4 - Double(step - (isBass ? 18 : 30)) * 0.5 }

    private mutating func chords(_ score: Score, _ bar: Int, y: Double, _ starts: [Int], _ end: Double, _ place: (Int) -> Double) {
        let from = score.start(ofBar: bar)
        for sign in score.signs(inBar: bar) {
            let at = max(0, sign.start - from), before = starts.last { $0 <= at } ?? 0, after = starts.first { $0 > at }
            // Between two notes it stands between them.
            let a = place(before), b = after.map(place) ?? end, gap = Double((after ?? score.barLength) - before)
            add(.text(sign.chord.name(in: score.key), a + (b - a) * Double(at - before) / max(1, gap), y + 0.8, 2.0, isCentred: false, isBold: true))
        }
    }

    private mutating func measure(_ score: Score, _ part: Score.Part, _ bar: Int, y: Double, end: Double, isLast: Bool, isFirst: Bool, _ place: (Int) -> Double) {
        let symbols = score.symbols(part, bar: bar), isBass = part.isBass
        var signs: [Int: Int] = [:]
        struct Head { var x: Double, y: Double, step: Int, symbol: Score.Symbol }
        var group: [Head] = []
        for (i, symbol) in symbols.enumerated() {
            let x = place(symbol.at)
            guard let midi = symbol.midi else {
                finish(&group, y)
                rest(symbol, x, y, isWhole: symbol.length == score.barLength, middle: (place(0) + end) / 2 - 1)
                continue
            }
            let spelling = Spelling(midi, in: score.key), head = y + ScoreLayout.height(spelling.step, isBass), wide = symbol.value == 1 ? 1.69 : 1.18
            // A sign counts for the rest of the bar. A tied note keeps the one it has.
            if signs[spelling.step] ?? Spelling.signature(spelling.letter, score.key) != spelling.alter {
                if !symbol.isContinued { add(.sign(["\u{E260}", "\u{E261}", "\u{E262}"][min(1, max(-1, spelling.alter)) + 1], x - 1.2, head)) }
                signs[spelling.step] = spelling.alter
            }
            var ledger = y + 5
            while ledger <= head + 0.01 { add(.line(x - 0.4, ledger, x + wide + 0.4, ledger, 0.16)); ledger += 1 }
            ledger = y - 1
            while ledger >= head - 0.01 { add(.line(x - 0.4, ledger, x + wide + 0.4, ledger, 0.16)); ledger -= 1 }
            add(.sign(symbol.value == 1 ? "\u{E0A2}" : symbol.value == 2 ? "\u{E0A3}" : "\u{E0A4}", x, head))
            if symbol.isDotted { add(.sign("\u{E1E7}", x + wide + 0.35, head - (abs((head - y).rounded() - (head - y)) < 0.1 ? 0.5 : 0))) }
            if let syllable = symbol.syllable { add(.text(syllable, x + wide / 2, y + max(7.2, head - y + 2.3), 1.5, isCentred: true, isBold: false)) }
            // Ties go on the side away from the stem.
            let side = head - y >= 2 ? 1.0 : -1.0
            if symbol.isTied {
                let next = i + 1 < symbols.count ? place(symbols[i + 1].at) : isLast ? end - 0.2 : end + 1.4
                add(.tie(x + wide * 0.8, head + side * 0.7, next + (i + 1 < symbols.count ? 0.3 : 0), side))
            }
            if isFirst, i == 0, symbol.isContinued { add(.tie(x - 1.6, head + side * 0.7, x + 0.3, side)) }
            if symbol.value >= 8 {
                if let last = group.last, last.symbol.at / 4 != symbol.at / 4 { finish(&group, y) }
                group.append(Head(x: x, y: head, step: spelling.step, symbol: symbol))
            } else {
                finish(&group, y)
                if symbol.value != 1 { group = [Head(x: x, y: head, step: spelling.step, symbol: symbol)]; finish(&group, y) }
            }
        }
        finish(&group, y)

        /// Stems, with flags for single notes and beams for the notes of a beat.
        func finish(_ group: inout [Head], _ y: Double) {
            defer { group = [] }
            guard !group.isEmpty else { return }
            let far = group.max { abs($0.y - y - 2) < abs($1.y - y - 2) }!, isUp = far.y - y >= 2
            func stem(_ h: Head) -> Double { isUp ? h.x + 1.1 : h.x + 0.08 }
            var tip = isUp ? group.map(\.y).min()! - 3.5 : group.map(\.y).max()! + 3.5
            // Stems of notes far outside reach the middle line.
            tip = isUp ? min(tip, y + 2) : max(tip, y + 2)
            for h in group { add(.line(stem(h), h.y + (isUp ? -0.15 : 0.15), stem(h), tip, 0.13)) }
            if group.count == 1 {
                let value = group[0].symbol.value
                if value >= 8 { add(.sign(value == 8 ? (isUp ? "\u{E240}" : "\u{E241}") : (isUp ? "\u{E242}" : "\u{E243}"), stem(group[0]) - 0.06, tip)) }
                return
            }
            let inner = isUp ? 0.25 : -0.25
            add(.line(stem(group[0]) - 0.06, tip + inner, stem(group[group.count - 1]) + 0.06, tip + inner, 0.5))
            for (i, h) in group.enumerated() where h.symbol.value == 16 {
                let second = tip + inner + (isUp ? 0.75 : -0.75)
                if i + 1 < group.count, group[i + 1].symbol.value == 16 { add(.line(stem(h) - 0.06, second, stem(group[i + 1]) + 0.06, second, 0.5)) }
                else if i == 0 { add(.line(stem(h), second, stem(h) + 1.1, second, 0.5)) }
                else if group[i - 1].symbol.value != 16 { add(.line(stem(h) - 1.1, second, stem(h), second, 0.5)) }
            }
        }
    }

    private mutating func rest(_ symbol: Score.Symbol, _ x: Double, _ y: Double, isWhole: Bool, middle: Double) {
        if isWhole { return add(.sign("\u{E4E3}", middle, y + 1)) }
        switch symbol.value {
        case 1: add(.sign("\u{E4E3}", x, y + 1))
        case 2: add(.sign("\u{E4E4}", x, y + 2))
        case 4: add(.sign("\u{E4E5}", x, y + 2))
        case 8: add(.sign("\u{E4E6}", x, y + 2))
        default: add(.sign("\u{E4E7}", x, y + 2))
        }
        if symbol.isDotted { add(.sign("\u{E1E7}", x + 1.6, y + 1.5)) }
    }
}
