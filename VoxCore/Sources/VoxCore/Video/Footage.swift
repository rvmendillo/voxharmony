import Foundation

/// The picture that was filmed while a recording was made (E11-REQ-08). It belongs to the sound: a clip that is moved, trimmed
/// or split takes its picture along.
public struct Footage: Codable, Hashable, Sendable {
    /// Name of the film in the folder `clips` of the take.
    public var file: String
    /// Seconds into the film at which the first sample of the recording was sung. Negative when the film began later.
    public var offset: Double
    public init(file: String, offset: Double) { self.file = file; self.offset = offset }

    /// Both began at times of the clock that the whole device shares. The microphone is late by `inputDelay`.
    public init(file: String, filmedFrom film: Double, recordedFrom sound: Double, inputDelay: Double = 0) {
        self.init(file: file, offset: sound - inputDelay - film)
    }
}

/// Every part that was filmed, with the times at which its picture is seen (E11-REQ-09).
public struct FilmPlan: Hashable, Sendable {
    public struct Piece: Hashable, Sendable {
        public var file: String
        /// Seconds into the film, seconds into the song, and how long.
        public var from: Double
        public var start: Double
        public var length: Double
    }
    public struct Tile: Hashable, Sendable {
        public var name: String
        public var pieces: [Piece]
    }
    public var tiles: [Tile]
    /// Parts that were filmed and are heard, but find no room.
    public var leftOut: [String]

    /// As many as can be told apart on a phone. It is also what the video decoder of a phone manages.
    public static let most = 9

    private static func isHeard(_ strip: Strip, in take: Take) -> Bool {
        let isSoloed = take.trackList.contains { $0.strip.isSoloed } || take.strips.contains { $0.isSoloed }
        return !strip.isMuted && strip.level > 0 && (!isSoloed || strip.isSoloed)
    }

    /// Where a video can begin so that only silence is left out: a moment before the first thing that is heard. `firstNote` is
    /// the first one of the lead. Under a second nobody would miss anything, and what the app plays itself may begin at once.
    public static func beginning(_ take: Take, firstNote: Double?) -> Double {
        let heard = take.trackList.filter { $0.id != take.leadTrack && isHeard($0.strip, in: take) }
        guard !heard.contains(where: \.isPlayed) else { return 0 }
        let first = min(firstNote ?? .infinity, heard.flatMap(\.clips).map(\.start).min() ?? .infinity) - 0.7
        return first.isFinite && first > 0.3 ? first : 0
    }

    /// What is muted is not seen either.
    public init(_ take: Take) {
        func isHeard(_ strip: Strip) -> Bool { FilmPlan.isHeard(strip, in: take) }
        var tiles: [Tile] = []
        if take.leadTrack == nil, let footage = take.footage, isHeard(take.strips[0]) {
            let whole = Clip(file: "", start: 0, length: take.duration ?? 0, footage: footage)
            tiles.append(Tile(name: "You", pieces: FilmPlan.pieces([whole])))
        }
        for track in take.trackList {
            // The track that leads is heard as the lead.
            guard isHeard(track.id == take.leadTrack ? take.strips[0] : track.strip) else { continue }
            tiles.append(Tile(name: track.name, pieces: FilmPlan.pieces(track.clips)))
        }
        let seen = tiles.filter { !$0.pieces.isEmpty }
        self.tiles = Array(seen.prefix(FilmPlan.most)); leftOut = seen.dropFirst(FilmPlan.most).map(\.name)
    }

    /// One after the other. Where two clips cross over, the second one is seen from the end of the first.
    private static func pieces(_ clips: [Clip]) -> [Piece] {
        var out: [Piece] = []
        for clip in clips.sorted(by: { $0.start < $1.start }) {
            guard let footage = clip.footage else { continue }
            var piece = Piece(file: footage.file, from: clip.from + footage.offset, start: clip.start, length: clip.length)
            let late = max(0, -piece.from, (out.last.map { $0.start + $0.length } ?? 0) - piece.start)
            piece.from += late; piece.start += late; piece.length -= late
            if piece.length > 0.02 { out.append(piece) }
        }
        return out
    }
}

/// Where the pictures stand (E11-REQ-10).
public struct FilmFrame: Hashable, Sendable {
    public enum Shape: String, CaseIterable, Identifiable, Sendable {
        case tall, square, wide
        public var id: Self { self }
        public var size: (width: Int, height: Int) {
            switch self {
            case .tall: (1_080, 1_920)
            case .square: (1_080, 1_080)
            case .wide: (1_920, 1_080)
            }
        }
    }
    /// From the top left.
    public struct Box: Hashable, Sendable {
        public var x: Double, y: Double, width: Double, height: Double
        public init(x: Double, y: Double, width: Double, height: Double) { self.x = x; self.y = y; self.width = width; self.height = height }
    }

    /// Rows and columns that keep every picture as close to upright 4:5 as possible. The last row shares its whole width.
    public static func boxes(_ count: Int, width: Double, height: Double, gap: Double = 8) -> [Box] {
        guard count > 0 else { return [] }
        if count == 1 { return [Box(x: 0, y: 0, width: width, height: height)] }
        func badness(_ columns: Int) -> Double {
            let rows = (count + columns - 1) / columns, missing = rows * columns - count
            let shape = (width / Double(columns)) / (height / Double(rows))
            return abs(log(shape / 0.8)) + 0.25 * Double(missing)
        }
        let columns = (1...count).min { badness($0) < badness($1) } ?? 1, rows = (count + columns - 1) / columns
        let h = (height - gap * Double(rows - 1)) / Double(rows)
        return (0..<count).map { i in
            let row = i / columns, inRow = row == rows - 1 ? count - row * columns : columns
            let w = (width - gap * Double(inRow - 1)) / Double(inRow)
            return Box(x: Double(i - row * columns) * (w + gap), y: Double(row) * (h + gap), width: w, height: h)
        }
    }

    /// The part of a picture that fills a box without bars and without distortion.
    public static func filling(_ box: Box, pictureWidth: Double, pictureHeight: Double) -> Box {
        guard pictureWidth > 0, pictureHeight > 0, box.width > 0, box.height > 0 else { return Box(x: 0, y: 0, width: 0, height: 0) }
        let scale = max(box.width / pictureWidth, box.height / pictureHeight), w = box.width / scale, h = box.height / scale
        return Box(x: (pictureWidth - w) / 2, y: (pictureHeight - h) / 2, width: w, height: h)
    }
}
