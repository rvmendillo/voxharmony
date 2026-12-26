import Foundation

/// Chords as the app reads them, with what else could be there.
public struct ChordReading: Codable, Equatable, Sendable {
    public struct Progression: Codable, Equatable, Sendable {
        public var chords: [ChordSpan]
        /// Mean chance of its chords.
        public var confidence: Double
    }

    /// The best first.
    public var progressions: [Progression]
    /// The likeliest chords for each stretch, best first. The stretches are those of the progressions.
    public var options: [[Chord]]

    /// Before the app has heard anything.
    public static let none = ChordReading(progressions: [], options: [])
}

/// Chords for a melody that nobody accompanied. Several can fit, so it proposes three (E04-REQ-01).
public enum MelodyChords {
    /// `beats` is nil for free singing.
    public static func read(_ notes: [SungNote], key: Key, beats: BeatGrid?) -> ChordReading {
        let stretches = Stretch.all(notes, beats)
        guard !stretches.isEmpty else { return .none }
        let book = key.mode == .major ? Songbook.major : Songbook.minor, chords = book.chords(key)
        let path = ChordPath(fits: stretches.map { book.fits($0.weights, key) },
                             moves: { t in stretches[t].startsBar ? book.moves : book.movesInBar }, first: book.first, last: book.last)
        let chances = path.chances()
        // Each proposal keeps away from the ones before it.
        var used = [[Double]](repeating: [Double](repeating: 0, count: chords.count), count: stretches.count), rows: [[Int]] = []
        for _ in 0..<3 {
            let row = path.best(avoiding: used)
            if !rows.contains(row) { rows.append(row) }
            for (t, s) in row.enumerated() { used[t][s] += 1.1 }
        }
        let progressions = rows.map { row -> ChordReading.Progression in
            let sure = row.enumerated().map { chances[$0.offset][$0.element] }
            let spans = stretches.indices.map { t -> ChordSpan in
                let stretch = stretches[t]
                return ChordSpan(start: stretch.start, end: stretch.end, chord: withSeventh(chords[row[t]], stretch.weights), confidence: sure[t])
            }
            return .init(chords: spans, confidence: sure.reduce(0, +) / Double(sure.count))
        }
        // In the order of the numbers that stand beside them.
        let order = rows.indices.sorted { (progressions[$0].confidence, path.score(rows[$0])) > (progressions[$1].confidence, path.score(rows[$1])) }
        let options = chances.map { row in row.indices.sorted { row[$0] > row[$1] }.prefix(3).map { chords[$0] } }
        return ChordReading(progressions: order.map { progressions[$0] }, options: options)
    }

    /// When the melody itself dwells on the seventh, the chord is written with it.
    private static func withSeventh(_ chord: Chord, _ weights: [Double]) -> Chord {
        let all = weights.reduce(0, +), minor = weights[PitchClass.of(chord.root + 10)], major = weights[PitchClass.of(chord.root + 11)]
        guard all > 0, max(minor, major) > 0.4 * all else { return chord }
        if minor >= major { return Chord(chord.root, chord.kind == .major ? .dominant7 : .minor7) }
        return chord.kind == .major ? Chord(chord.root, .major7) : chord
    }

    /// A piece of time that has one chord.
    struct Stretch {
        var start: Double, end: Double, startsBar: Bool
        /// How much each pitch class sounds in it.
        var weights = [Double](repeating: 0, count: 12)

        static func all(_ notes: [SungNote], _ beats: BeatGrid?) -> [Stretch] {
            guard let first = notes.first, let last = notes.last else { return [] }
            var out = beats.map { inBars($0) } ?? inPhrases(notes)
            out = out.filter { $0.end > first.start + 0.02 && $0.start < last.end - 0.02 }
            for i in out.indices { out[i].weigh(notes) }
            return out
        }

        /// Half bars, or whole ones when the bar cannot be halved or the music is fast.
        private static func inBars(_ grid: BeatGrid) -> [Stretch] {
            let beat = 60 / grid.beatsPerMinute, half = grid.beatsPerBar / 2
            let size = grid.beatsPerBar % 2 == 0 && Double(half) * beat >= 0.8 ? half : grid.beatsPerBar
            var out: [Stretch] = [], at = grid.firstBar % size == 0 ? 0 : grid.firstBar % size - size
            // The grid goes on evenly past its last beat, which closes the last bar.
            while at < grid.beats.count - 1 {
                out.append(Stretch(start: max(0, grid.time(ofBeat: Double(at))), end: grid.time(ofBeat: Double(at + size)), startsBar: grid.startsBar(at)))
                at += size
            }
            return out
        }

        /// Free singing: a new stretch about every one and a half seconds, where a note begins.
        private static func inPhrases(_ notes: [SungNote]) -> [Stretch] {
            var out: [Stretch] = [], start = notes[0].start
            for (before, note) in zip(notes, notes.dropFirst()) {
                let isPhrase = note.start - before.end > 0.35
                guard note.start - start >= 1.5 || (isPhrase && note.start - start >= 0.6) else { continue }
                out.append(Stretch(start: start, end: note.start, startsBar: true))
                start = note.start
            }
            out.append(Stretch(start: start, end: notes[notes.count - 1].end, startsBar: true))
            return out
        }

        /// Notes on the first beat and long notes count more.
        private mutating func weigh(_ notes: [SungNote]) {
            let length = end - start
            for note in notes where note.end > start && note.start < end {
                let heard = min(note.end, end) - max(note.start, start), isStrong = note.start - start < 0.12 * length
                weights[PitchClass.of(note.midi)] += heard / length * (isStrong ? 1.5 : 1)
            }
        }
    }
}

/// Which chords songs use, how they follow each other, and which notes are sung over them.
///
/// Counted in 2,203 songs with plain chords from the WuYun song set (CC BY 4.0, see THIRD_PARTY_NOTICES). The numbers are
/// chances out of a thousand. On songs that were left out of the count, the songbook's own chord is the first proposal for
/// 50 % of the half bars and one of the three for 73 %. A melody alone does not tell more: several chords suit it.
struct Songbook {
    private let steps: [(Int, Chord.Kind)]
    /// Logarithms: `moves[from][to]` at the start of a bar.
    let moves: [[Double]]
    /// Inside a bar a chord usually stays.
    let movesInBar: [[Double]]
    let first: [Double], last: [Double]
    private let notes: [[Double]]

    /// How much the melody counts against habit.
    private static let trust = 1.1

    /// Chords as semitones above the tonic. The tables have a row for each chord; the notes begin with the tonic.
    private init(chords: [(Int, Chord.Kind)], first: String, last: String, moves: String, notes: String) {
        steps = chords
        let moves = Chances.table(moves)
        self.moves = moves
        self.notes = Chances.table(notes)
        self.first = Chances.row(first)
        self.last = Chances.row(last)
        movesInBar = moves.indices.map { a -> [Double] in
            let row = moves[a].indices.map { b -> Double in moves[a][b] + (a == b ? 1 : 0) }
            let sum = log(row.reduce(0) { $0 + exp($1) })
            return row.map { $0 - sum }
        }
    }

    func chords(_ key: Key) -> [Chord] { steps.map { Chord(key.tonic + $0.0, $0.1) } }

    /// How well the notes of a stretch suit each chord.
    func fits(_ weights: [Double], _ key: Key) -> [Double] {
        notes.map { row -> Double in
            var sum = 0.0
            for step in 0..<12 { sum += weights[PitchClass.of(key.tonic + step)] * row[step] }
            return Songbook.trust * sum
        }
    }

    static let major = Songbook(
        chords: [(0, .major), (7, .major), (5, .major), (2, .major), (2, .minor), (9, .minor), (10, .major), (9, .major), (4, .major), (4, .minor), (3, .major), (8, .major)],
        first: "737 79 84 13 19 22 11 13 9 6 3 4",
        last: "689 112 103 25 13 2 14 14 9 3 11 6",
        // from \ to     I    V   IV   II   ii   vi ♭VII   VI  III  iii ♭III  ♭VI
        moves: """
             531  141  189   24   36   34   11    8    9   13    3    3
             472  320   66   30   25   40    8   11   11   10    2    4
             373  136  335   20   37   17   50    7    9   10    3    3
              74  408   50  302   25   17   14   69   21    8   10    2
             206  344   67    6  265   26   20   13   19   23    2    7
             128   87  247   71  143  217   11    1   35   55    1    3
             179   57  239   15   18    9  340   18    3    1  104   18
              47   75   48  288  155    5   31  280   64    5    1    1
              64   46  126   53   11  192    4  212  279    8    1    3
             126   71  293   31  111  160    2   33    5  165    2    1
              83   59   73   33   21    5  160    5   13    1  406  141
             147   97   81   17   16    4   85   21    4    1  188  340
            """,
        // notes        do        re        mi   fa       sol        la        ti
        notes: """
             350    1   51    6  242   25    3  247    1   46    9   19
              63    3  288    4   89   82    7  239    2   60    9  156
             277    1   80   11   54  206    1   66    9  260    8   27
             102    7  297    4   87   32  102   47    5  245    6   64
             106    3  268    1   96  235    2   80    3  177    2   27
             343    1   71    3  233   20    3   66    3  203    2   52
              84   12  258   22   28  221    2   95   26   46  196   11
              88   81   47    5  258   24   41  103   14  258    9   71
              44   18  123    7  344   18   30   63   80   39    7  227
              40    2   52    3  232   19   12  385    1   56    2  195
              71   20   55  255    8   54   49  225   15   29  189   30
             245   23   32  220   40   69   37   55  158   35   70   16
            """)

    static let minor = Songbook(
        chords: [(0, .minor), (10, .major), (7, .major), (5, .minor), (8, .major), (3, .major), (0, .major), (5, .major), (7, .minor), (2, .minor), (1, .major), (2, .major)],
        first: "762 48 23 35 23 76 6 2 14 6 2 2",
        last: "627 94 117 18 28 2 67 28 8 5 5 2",
        // from \ to     i  VII    V   iv   VI  III    I   IV    v   ii  ♭II   II
        moves: """
             527   66   82  116   90   44   10   31   14    8    5    6
             308  299   12   49   93  169    6   24   33    2    1    5
             441    4  370   39   17   18   86   11    3    4    1    6
             321   94  132  333   40   35    8    1   20    1   14    2
             196  192  102   75  229  154    6   12    9    1   22    2
             206  190   36   67  117  302    5   27   36    2   10    2
              35    8   62  116   15    2  581  118    4   52    2    4
             145  206   90   39   68   27   94  281   27   17    1    7
             406   19   16   44  155   56   37   16  226    1    3   22
             262    8  226   22    1   15  109    1  102  247    1    8
             156    1   48   84  108   60   84    1    1   36  419    1
              35    1  405   12    1    1   24   24  208   12    1  278
            """,
        // notes        la        ti   do        re        mi   fa       sol     
        notes: """
             369    2   54  216    2   53    6  228   18    5   41    5
              84    1  195   74    3  264    3   88   38    6  243    1
              72    3  220   72   12  121    9  312   32   15   33   97
             153    4   76  125    4  285    4  101  193    4   44    7
             286    5   49  212    1   93   11  109  144    2   82    5
              53    8   29  252    1   70    4  325   29    7  220    2
             240   13   50   92  131   42   11  264   25   47   57   28
             267    7   85  103   11  263    3   74   23  115   36   12
              61    4  285   51    4   66    4  276   16   22  200   10
             141   10  196   46   43  232   10   98   16  124   59   25
              64  207   17   61   24  310   35   52  164   12   45    9
             155   21  378   53   32   12  104   33   14  124   60   14
            """)
}
