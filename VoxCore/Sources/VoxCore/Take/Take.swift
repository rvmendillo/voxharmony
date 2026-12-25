import Foundation

/// One sung recording or import, with everything the singer chose for it (AD-5).
/// New fields must be optional or have a default in `init(from:)`, so older takes keep opening.
public struct Take: Codable, Equatable, Identifiable, Sendable {
    public enum Origin: String, Codable, Sendable { case recorded, imported }

    /// Raised whenever a field is added. An older build then knows that it cannot read everything, and `TakeStore` keeps a copy.
    public static let currentVersion = 6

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
    /// The words of the song, on the timeline of the take.
    public var lyrics: Lyrics?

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
        tune = choice(.tune); ownTune = choice(.ownTune); adLibSeed = choice(.adLibSeed); beatbox = choice(.beatbox); leadTrack = choice(.leadTrack); loop = choice(.loop); harmonyEdits = choice(.harmonyEdits); leadEffect = choice(.leadEffect); harmonyEffect = choice(.harmonyEffect); footage = choice(.footage); lyrics = choice(.lyrics)
        // Before version 5, moved harmony notes did not say which lead they belong to: the one of that time.
        if version < 5, let leadTrack, let old = harmonyEdits { harmonyEdits = Dictionary(uniqueKeysWithValues: old.map { ($0.key.hasPrefix(leadTrack.uuidString) ? $0.key : leadTrack.uuidString + "/" + $0.key, $0.value) }) }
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
        let length = analysis.map(leadLength) ?? duration ?? 0
        if let chosenBeat { return chosenBeat.grid(heard: analysis?.beats, duration: length) }
        if let song, song.place.confidence >= SongAligner.Place.sure, let beats = song.beats(nudge: chordChoice?.nudge ?? 0, duration: length) { return beats }
        guard let heard = analysis?.beats, heard.confidence >= BeatGrid.sure else { return nil }
        return heard
    }
}
