import Foundation

/// A key with how sure the app is of it.
public struct KeyCandidate: Codable, Equatable, Sendable {
    public var key: Key
    /// Share of the belief among all 24 keys, 0 to 1.
    public var confidence: Double

    public init(key: Key, confidence: Double) { self.key = key; self.confidence = confidence }
}

/// Ranks keys by how usual the melody would be in each of them.
///
/// A melody shows its key in the steps it takes: ti goes to do, fa to mi. The tables count which note follows which in
/// 4,560 songs from the WuYun song set (CC BY 4.0, see THIRD_PARTY_NOTICES). On 1,180 songs that were left out of the
/// count the first key is right for 82 %, and for 72 % when only 20 seconds are heard. Comparing how long each note
/// sounds, as before, gave 77 and 58 %.
public enum KeyFinder {
    /// What is usual in one mode, for steps above the tonic.
    private struct Tune {
        let first: [Double], last: [Double], pairs: [[Double]]
        init(first: String, last: String, pairs: String) {
            self.first = Chances.row(first); self.last = Chances.row(last); self.pairs = Chances.table(pairs)
        }
    }

    public static func rank(_ notes: [SungNote]) -> [KeyCandidate] {
        guard let first = notes.first, let last = notes.last else { return [] }
        // Notes that follow each other say much the same, so a long melody does not count as much as its length.
        let trust = 0.42 / pow(Double(notes.count) / 20, 0.87)
        let scores = Key.all.map { key -> Double in
            let usual = key.mode == .major ? major : minor
            func step(_ note: SungNote) -> Int { PitchClass.of(note.midi - key.tonic) }
            var pairs = 0.0
            for i in notes.indices.dropFirst() { pairs += usual.pairs[step(notes[i - 1])][step(notes[i])] }
            // Three songs of four are in major.
            return trust * pairs + 0.6 * usual.first[step(first)] + 0.3 * usual.last[step(last)] - (key.mode == .minor ? 1.1 : 0)
        }
        let top = scores.max()!, belief = scores.map { exp($0 - top) }, sum = belief.reduce(0, +)
        return zip(Key.all, belief).map { KeyCandidate(key: $0, confidence: $1 / sum) }.sorted { $0.confidence > $1.confidence }
    }

    private static let major = Tune(
        first: "222 2 37 10 236 22 8 355 6 65 5 31",
        last: "719 9 41 6 46 44 4 78 3 26 8 15",
        pairs: """
            274   7 195  17 112  32   3  85   7 118  25 126
            112 135 292  76  97  37  26  10  22  59  37  98
            320  19 181  21 228  56   7  64   3  42  10  51
            126  42 174 149 254 112  24  51  19  14  21  15
            116   6 250  24 220 139  18 157   4  42   2  22
             43   6  85  36 290 188  18 208  17  83  10  17
             14  11  50  20 163 113 130 306  45 104   8  36
            114   1  39   9 149 128  31 271  18 176  17  45
             58  20  12  19  52  70  51 183 148 263  78  45
            150   5  44   5  59  56  12 284  29 185  27 143
            159  17  51  23  15  35   9 121  83 227 173  86
            275  14  97   4  34  12   7  96  10 257  25 168
            """)

    private static let minor = Tune(
        first: "335 2 40 109 4 58 16 344 19 12 54 7",
        last: "589 11 65 68 12 61 4 116 11 5 53 5",
        pairs: """
            286  15 149 155   7  42   6 114  27  11 133  54
            308 126 126 148  56  34  18  38  37  13  43  54
            291  12 167 256  22  72   4  80  17  11  50  19
            164  10 223 208  10 181  10 125  24   2  34   8
             75  30 151 102 108 257  39 145  21  32   9  31
             50   5  60 305  33 203  22 232  43   9  31   6
             23  13  31  87  31 195  82 376  83  34  29  16
            125   2  35  92  15 200  36 275  98  31  70  21
             72  11  29  54   7  83  21 411 136  16 139  20
            133   8  36  13  22  55  11 225  83 113 153 147
            233   9  48  72   2  42  10 154 166  43 200  22
            346  29 138  36  14  23   7 114  41  79  59 114
            """)
}
