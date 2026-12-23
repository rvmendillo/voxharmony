import Foundation

/// The likeliest row of chords through a piece, and how likely each chord is in its place (a hidden Markov model).
struct ChordPath {
    /// How well each chord fits each stretch of time, as a logarithm: `fits[stretch][chord]`.
    var fits: [[Double]]
    /// What it costs to go from one chord to another at the start of a stretch: `moves(stretch)[from][to]`.
    var moves: (Int) -> [[Double]]
    /// A liking for the chord that begins and for the one that ends.
    var first: [Double], last: [Double]

    /// `used` makes chords less welcome, so that the next path is another one.
    func best(avoiding used: [[Double]]? = nil) -> [Int] {
        guard var score = fits.first else { return [] }
        let n = score.count
        for s in 0..<n { score[s] += first[s] - (used?[0][s] ?? 0) }
        var back: [[Int]] = []
        for t in fits.indices.dropFirst() {
            let move = moves(t)
            var next = [Double](repeating: -.infinity, count: n), from = [Int](repeating: 0, count: n)
            for a in 0..<n {
                let row = move[a], base = score[a]
                for b in 0..<n where base + row[b] > next[b] { next[b] = base + row[b]; from[b] = a }
            }
            for b in 0..<n { next[b] += fits[t][b] - (used?[t][b] ?? 0) }
            score = next
            back.append(from)
        }
        for s in 0..<n { score[s] += last[s] }
        var s = score.indices.max { score[$0] < score[$1] }!, path = [s]
        for from in back.reversed() { s = from[s]; path.append(s) }
        return path.reversed()
    }

    func score(_ path: [Int]) -> Double {
        guard let begin = path.first, let end = path.last else { return 0 }
        var sum = first[begin] + last[end]
        for t in path.indices {
            sum += fits[t][path[t]]
            if t > 0 { sum += moves(t)[path[t - 1]][path[t]] }
        }
        return sum
    }

    /// The chance of each chord in each stretch, given everything before and after it.
    func chances() -> [[Double]] {
        guard let n = fits.first?.count else { return [] }
        /// Turns logarithms into shares that add up to one.
        func shares(_ v: [Double]) -> [Double] {
            let top = v.max()!, e = v.map { exp($0 - top) }, sum = e.reduce(0, +)
            return e.map { $0 / sum }
        }
        var forward = [shares((0..<n).map { fits[0][$0] + first[$0] })]
        for t in fits.indices.dropFirst() {
            let move = moves(t), before = forward[t - 1]
            var sum = [Double](repeating: 0, count: n)
            for a in 0..<n where before[a] > 1e-12 { for b in 0..<n { sum[b] += before[a] * exp(move[a][b]) } }
            forward.append(shares((0..<n).map { log(max(sum[$0], 1e-300)) + fits[t][$0] }))
        }
        var out = forward, after = shares(last)
        out[fits.count - 1] = shares((0..<n).map { log(max(forward[fits.count - 1][$0], 1e-300)) + last[$0] })
        for t in fits.indices.dropLast().reversed() {
            let move = moves(t + 1), next = shares((0..<n).map { fits[t + 1][$0] + log(max(after[$0], 1e-300)) })
            var sum = [Double](repeating: 0, count: n)
            for a in 0..<n { for b in 0..<n where next[b] > 1e-12 { sum[a] += exp(move[a][b]) * next[b] } }
            after = shares(sum.map { log(max($0, 1e-300)) })
            out[t] = shares((0..<n).map { log(max(forward[t][$0], 1e-300)) + log(max(after[$0], 1e-300)) })
        }
        return out
    }
}
