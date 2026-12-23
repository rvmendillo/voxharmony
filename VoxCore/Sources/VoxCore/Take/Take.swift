import Foundation

/// One sung recording or import, with everything the singer chose for it (AD-5).
/// New fields must be optional or have a default in `init(from:)`, so older takes keep opening.
public struct Take: Codable, Equatable, Identifiable, Sendable {
    public enum Origin: String, Codable, Sendable { case recorded, imported }

    public static let currentVersion = 1

    public var version: Int
    public let id: UUID
    public var name: String
    public var createdAt: Date
    public var origin: Origin
    /// Length in seconds. Nil until the recording has been opened once.
    public var duration: Double?
    /// Where the recording is, relative to the library folder.
    public var audioPath: String

    public init(id: UUID = UUID(), name: String, createdAt: Date, origin: Origin, duration: Double? = nil, audioPath: String) {
        version = Take.currentVersion
        self.id = id
        self.name = name
        self.createdAt = createdAt
        self.origin = origin
        self.duration = duration
        self.audioPath = audioPath
    }
}
