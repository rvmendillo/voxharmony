import Foundation
import Observation
import VoxCore

/// The added tracks of the open song as sound. A track is made again only when its clips change (AD-16).
@MainActor @Observable
final class TrackRoom {
    /// What the player has now, in the same order.
    private(set) var sounds: [TrackSound] = []
    @ObservationIgnored private(set) var order: [UUID] = []
    /// The recordings as pictures, by file.
    private(set) var outlines: [String: Waveform] = [:]
    private(set) var isWorking = false
    /// Recordings that are missing or damaged. Their clips are silent, and the singer has to know.
    private(set) var unreadable: Set<String> = []

    @ObservationIgnored private var recordings: [String: AudioSamples] = [:]
    @ObservationIgnored private var made: [UUID: (need: Need, sound: TrackSound)] = [:]
    @ObservationIgnored private var wanted: [UUID: Need] = [:]
    @ObservationIgnored private var wantedOrder: [UUID] = []
    @ObservationIgnored private var stop: StopSign?

    /// What the sound of a track is made from. Level, place and effect are the work of the mixer.
    private struct Need: Equatable, Sendable {
        var clips: [Clip], part: InstrumentPart?, drums: DrumPart?, backing: Backing?
        /// Only what the app plays itself follows tempo and chords, and only a backing needs the chords.
        var song: SongFrame?
        init(_ track: Track, _ frame: SongFrame) {
            clips = track.clips; part = track.part; drums = track.drums; backing = track.backing
            guard track.isPlayed else { return }
            var frame = frame
            if backing == nil { frame.chords = [] }
            if part != nil { frame.length = 0 }
            song = frame
        }
    }

    /// Calls `done` when other sounds are ready.
    func update(_ tracks: [Track], of take: Take, in store: TakeStore, song: SongFrame, sampleRate: Double, done: @escaping @MainActor () -> Void) {
        let needs = Dictionary(uniqueKeysWithValues: tracks.map { ($0.id, Need($0, song)) }), ids = tracks.map(\.id)
        guard needs != wanted || ids != wantedOrder else { return }
        wanted = needs
        wantedOrder = ids
        isWorking = true
        self.stop?.raise()
        let stop = StopSign(), known = recordings, old = made
        self.stop = stop
        Task {
            let result = await Task.detached(priority: .userInitiated) { () -> ([String: AudioSamples], [UUID: (need: Need, sound: TrackSound)], [String: Waveform]) in
                let changed = tracks.filter { old[$0.id]?.need != needs[$0.id] }
                let sounds = TrackRoom.recordings(of: changed, take, store, sampleRate: sampleRate, known: known)
                var new: [UUID: (need: Need, sound: TrackSound)] = [:]
                for track in tracks {
                    let need = needs[track.id]!
                    if let same = old[track.id], same.need == need { new[track.id] = same; continue }
                    let sound: TrackSound
                    if track.isPlayed {
                        // The mouth needs no sound bank, so that a beat for a cappella starts at once.
                        let font = track.drums?.kit == .mouth ? nil : SoundBank.font
                        sound = PartSound.make(track, song, font: font, sampleRate: sampleRate, stop: stop) ?? TrackSound(first: 0, left: [])
                    } else {
                        sound = TrackSound.make(track, recordings: sounds, sampleRate: sampleRate)
                    }
                    new[track.id] = (need, sound)
                }
                let fresh = sounds.filter { known[$0.key] == nil }.mapValues { Waveform($0.voice(), sampleRate: $0.sampleRate) }
                return (sounds, new, fresh)
            }.value
            recordings.merge(result.0) { _, new in new }
            outlines.merge(result.2) { _, new in new }
            // The singer went on editing meanwhile. The next result is on its way.
            guard self.stop === stop, !stop.isUp else { return }
            made = result.1
            // Only what the song uses stays in memory.
            let used = Set(tracks.flatMap(\.clips).map(\.file))
            recordings = recordings.filter { used.contains($0.key) }
            unreadable = used.subtracting(result.0.keys)
            order = tracks.map(\.id)
            sounds = tracks.compactMap { result.1[$0.id]?.sound }
            isWorking = false
            done()
        }
    }

    /// The singer has left. Nothing is made any longer.
    func close() {
        stop?.raise()
        stop = nil
        wanted = [:]
        wantedOrder = []
        isWorking = false
    }

    /// Length of a recording in seconds.
    func length(of file: String) -> Double { recordings[file]?.duration ?? outlines[file]?.duration ?? 0 }

    /// Reads the recordings that these tracks need, at the sample rate of the song. One that is missing or damaged is left out.
    nonisolated static func recordings(of tracks: [Track], _ take: Take, _ store: TakeStore, sampleRate: Double, known: [String: AudioSamples] = [:]) -> [String: AudioSamples] {
        var out = known
        for file in Set(tracks.flatMap(\.clips).map(\.file)) where out[file] == nil {
            guard let url = try? store.clipURL(file, of: take), var sound = try? AudioImporter.read(url) else { continue }
            if sound.sampleRate != sampleRate {
                sound = AudioSamples(sampleRate: sampleRate, channels: sound.channels.map { DSP.resample($0, from: sound.sampleRate, to: sampleRate) })
            }
            out[file] = sound
        }
        return out
    }
}
