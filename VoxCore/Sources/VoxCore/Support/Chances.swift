import Foundation

/// Tables of what is usual in songs, written as chances out of a thousand and kept as logarithms.
enum Chances {
    static func row(_ text: some StringProtocol) -> [Double] { text.split(separator: " ").map { log(Double($0)! / 1_000) } }
    static func table(_ text: String) -> [[Double]] { text.split(separator: "\n").map { row($0) } }
}
