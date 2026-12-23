import Foundation

public enum FileName {
    /// A name that every file system takes.
    public static func safe(_ name: String, otherwise: String = "VoxHarmony") -> String {
        let forbidden = CharacterSet(charactersIn: "/\\:?%*|\"<>").union(.controlCharacters).union(.newlines).union(.illegalCharacters)
        let parts = name.components(separatedBy: forbidden).map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        let clean = String(parts.joined(separator: "-").prefix(80)).trimmingCharacters(in: CharacterSet(charactersIn: ". "))
        return clean.isEmpty ? otherwise : clean
    }
}
