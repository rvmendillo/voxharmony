import Foundation

/// One sung recording or import, with everything the singer chose for it (AD-5).
/// New fields must be optional or have a default in `init(from:)`, so older takes keep opening.
public struct Take: Codable, Equatable, Identifiable, Sendable {
    public enum Origin: String, Codable, Sendable { case recorded, imported }

    /// Raised whenever a field is added. An older build then knows that it cannot read everything, and `TakeStore` keeps a copy.
    public static let currentVersion = 7

    public var version: Int
    public let id: UUID
    public var name: String
    public var createdAt: Date
    public var origin: Origin
    /// Length in seconds. Nil until the recording has been opened once.
    public var duration: Double?
    /// Where the recording is, relative to the library folder.
    public var audioPath: String
    /// What the singer chose. Nil means that the app's estimate counts (AD-7).
    public var chosenKey: Key?
    public var chosenBeat: BeatChoice?
    public var chordChoice: ChordChoice?
    /// The harmony style. Nil means the app's first one.
    public var styleID: String?
    public var leadStrip: Strip?
    /// The balance of every style that the singer has changed, so that going back to a style brings it back.
    public var voiceStrips: [String: [Strip]]?
    /// Set while an improvised line sings along. Another number gives another line (AD-8).
    public var adLibSeed: UInt64?
    /// The pattern of the beat made with the mouth. Nil for none.
    public var beatbox: String?
    /// Added tracks. Nil for a take that is only a melody with its harmonies (AD-15).
    public var tracks: [Track]?
    /// The added track that the harmonies are made from. Nil for the first recording.
    public var leadTrack: UUID?
    public var loop: LoopRange?
    /// Harmony notes that the singer moved, for every style and voice.
    public var harmonyEdits: [String: [HarmonyEdit]]?
    /// 0 for voices like a machine, 1 for a relaxed choir.
    public var looseness: Double?
    /// Where the small differences between voices come from (AD-8). Nil until the singer asks for others.
    public var seed: UInt64?
    /// How the lead is tuned. Nil means as the effect of the lead asks for, or not at all.
    public var tune: Tune?
    /// The Tune that the singer had before an effect brought its own.
    var ownTune: Tune?
    public var leadEffect: EffectChoice?
    /// One effect for all harmony voices together.
    public var harmonyEffect: EffectChoice?
    /// What was filmed while the first recording was sung.
    public var footage: Footage?
    /// The words of the song, on the timeline of the take as it was sung.
    public var lyrics: Lyrics?
    /// The clip of the song that the words belong to, and where on the timeline that song began then.
    public var lyricsSong: LyricsSong?
    public struct LyricsSong: Codable, Hashable, Sendable {
        public var clip: UUID, begin: Double
        public init(_ clip: Clip) { self.clip = clip.id; begin = clip.start - clip.from }
    }
    /// What a karaoke take was given, 0 to 100.
    public var points: Int?

    /// The words where the song is now: they move with it.
    public var lyricsInUse: Lyrics? {
        guard let lyrics, let lyricsSong, let clip = clip(lyricsSong.clip) else { return lyrics }
        return lyrics.moved(by: clip.start - clip.from - lyricsSong.begin)
    }

    public init(id: UUID = UUID(), name: String, createdAt: Date, origin: Origin, duration: Double? = nil, audioPath: String) {
        version = Take.currentVersion
        self.id = id
        self.name = name
        self.createdAt = createdAt
        self.origin = origin
        self.duration = duration
        self.audioPath = audioPath
    }

    /// A choice that this build does not understand counts as not made. The take itself always opens.
    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        func choice<T: Decodable>(_ key: CodingKeys) -> T? { try? c.decodeIfPresent(T.self, forKey: key) }
        version = try c.decode(Int.self, forKey: .version)
        id = try c.decode(UUID.self, forKey: .id)
        name = try c.decode(String.self, forKey: .name)
        createdAt = try c.decode(Date.self, forKey: .createdAt)
        origin = choice(.origin) ?? .imported
        duration = choice(.duration)
        audioPath = try c.decode(String.self, forKey: .audioPath)
        chosenKey = choice(.chosenKey); chosenBeat = choice(.chosenBeat); chordChoice = choice(.chordChoice); styleID = choice(.styleID)
        leadStrip = choice(.leadStrip); voiceStrips = choice(.voiceStrips); looseness = choice(.looseness); seed = choice(.seed)
        tune = choice(.tune); ownTune = choice(.ownTune); adLibSeed = choice(.adLibSeed); beatbox = choice(.beatbox); leadTrack = choice(.leadTrack); loop = choice(.loop); harmonyEdits = choice(.harmonyEdits); leadEffect = choice(.leadEffect); harmonyEffect = choice(.harmonyEffect); footage = choice(.footage); lyrics = choice(.lyrics); lyricsSong = choice(.lyricsSong); points = choice(.points)
        // Before version 5, moved harmony notes did not say which lead they belong to: the one of that time.
        if version < 5, let leadTrack, let old = harmonyEdits { harmonyEdits = Dictionary(old.map { ($0.key.hasPrefix(leadTrack.uuidString) ? $0.key : leadTrack.uuidString + "/" + $0.key, $0.value) }, uniquingKeysWith: { one, _ in one }) }
        // One track that cannot be read must not take the others with it.
        let list: [Readable<Track>]? = choice(.tracks), read = list?.compactMap(\.value) ?? []
        tracks = read.isEmpty ? nil : read
    }

    private struct Readable<Value: Decodable>: Decodable {
        let value: Value?
        init(from decoder: any Decoder) throws { value = try? Value(from: decoder) }
    }

    public static let usualLooseness = 0.5

    /// The style in use, with the improvised voice and the beatbox when the singer wants them.
    public var style: Style {
        var style = Style.with(id: styleID)
        if adLibSeed != nil { style.voices.append(Style.adLib) }
        if beatbox != nil { style.voices.append(Style.beatbox) }
        return style
    }

    /// Asks for an improvised line, or for another one.
    public mutating func rollAdLib() {
        var random = SeededRandom(seed: adLibSeed ?? seedInUse)
        adLibSeed = random.next()
    }
    public var loosenessInUse: Double { looseness ?? Take.usualLooseness }
    public var seedInUse: UInt64 { seed ?? SeededRandom.hash(id.uuidString) }

    /// An effect that needs a tuned voice brings its own Tune, which the singer can change afterwards. When the effect goes,
    /// the Tune from before comes back.
    public mutating func setLeadEffect(_ effect: EffectChoice?) {
        let brings = effect?.preset?.tune != nil, brought = leadEffect?.preset?.tune != nil
        if brings, effect?.id != leadEffect?.id {
            if !brought { ownTune = tune }
            tune = nil
        } else if !brings, brought {
            if tune == nil { tune = ownTune }
            ownTune = nil
        }
        leadEffect = effect
    }

    public var tuneInUse: Tune { tune ?? leadEffect?.tune ?? .off }
    public var controls: MixControls { MixControls(strips, effects: [leadEffect, harmonyEffect], tracks: trackList) }

    /// The lead first, then the voices of the style in use.
    public var strips: [Strip] {
        get {
            let voices = style.voices, own = voiceStrips?[style.id] ?? []
            return [leadStrip ?? .lead] + voices.indices.map { i in
                if let extra = Take.stripName(voices[i]) { return voiceStrips?[extra]?.first ?? voices[i].strip }
                return own.indices.contains(i) ? own[i] : voices[i].strip
            }
        }
        set {
            guard newValue.count == style.voices.count + 1 else { return }
            leadStrip = newValue[0]
            var all = voiceStrips ?? [:], own: [Strip] = []
            for (voice, strip) in zip(style.voices, newValue.dropFirst()) {
                if let extra = Take.stripName(voice) { all[extra] = [strip] } else { own.append(strip) }
            }
            all[style.id] = own
            voiceStrips = all
        }
    }

    /// The improvised voice and the beatbox join every style and keep their balance, so they have strips of their own.
    private static func stripName(_ voice: Voice) -> String? {
        switch voice.rule {
        case .improvised: "+ad-lib"
        case .percussion: "+beatbox"
        default: nil
        }
    }

    /// The key in use: the singer's choice, or else the likeliest one.
    public func key(_ analysis: Analysis?) -> Key? { chosenKey ?? analysis?.keys.first?.key }

    /// Seconds of what leads: the first recording, or an added track up to its end. The first recording stays in the song when
    /// another track leads, so its length counts too.
    func leadLength(_ analysis: Analysis) -> Double { leadTrack == nil ? duration ?? analysis.duration : max(duration ?? 0, analysis.duration) }

    /// The beats in use, or nil when the singing is free. Players keep the beat better than a singer, so those of a song that
    /// surely belongs to the take count more than what was heard in the singing.
    public func beats(_ analysis: Analysis?, song: SongReading? = nil) -> BeatGrid? {
        let heard = heardBeats(analysis, song: song)
        guard let chosenBeat else { return heard?.ifSure }
        return chosenBeat.grid(heard: heard, duration: analysis.map(leadLength) ?? duration ?? 0, strokes: strokes(analysis, song: song))
    }

    /// The strokes of the players that a chosen tempo is kept on, in the time of the take.
    private func strokes(_ analysis: Analysis?, song: SongReading?) -> [(time: Double, weight: Double)] {
        let place = surePlace(song), offset = place.map { $0.offset + (chordChoice?.nudge ?? 0) } ?? 0
        return (place == nil ? analysis?.chordEvidence : song?.evidence)?.strokes.map { (time: $0.time - offset, weight: $0.weight) } ?? []
    }

    /// False when a chosen tempo gives even beats, because there is nobody to follow.
    public func hasPlayers(_ analysis: Analysis?, song: SongReading? = nil) -> Bool { strokes(analysis, song: song).count >= BeatChoice.fewestStrokes }

    private func surePlace(_ song: SongReading?) -> SongAligner.Place? { song.flatMap { $0.place.confidence >= SongAligner.Place.sure ? $0.place : nil } }

    /// What the app heard, sure or not, and what every change of the singer starts from: the beats of the song in use, or else
    /// those of the take.
    public func heardBeats(_ analysis: Analysis?, song: SongReading? = nil) -> BeatGrid? {
        let length = analysis.map(leadLength) ?? duration ?? 0
        if surePlace(song) != nil, let beats = song?.beats(nudge: chordChoice?.nudge ?? 0, duration: length) { return beats }
        return analysis?.beats
    }
}
