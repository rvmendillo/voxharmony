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

    @ObservationIgnored private var recordings: [String: AudioSamples] = [:]
    @ObservationIgnored private var made: [UUID: (clips: [Clip], sound: TrackSound)] = [:]
    @ObservationIgnored private var wanted: [Track] = []

    /// Calls `done` when other sounds are ready.
    func update(_ tracks: [Track], of take: Take, in store: TakeStore, sampleRate: Double, done: @escaping @MainActor () -> Void) {
        let isSame = tracks.map(\.id) == wanted.map(\.id) && tracks.map(\.clips) == wanted.map(\.clips)
        wanted = tracks
        guard !isSame else { return }
        isWorking = true
        let known = recordings, old = made
        Task {
            let result = await Task.detached(priority: .userInitiated) { () -> ([String: AudioSamples], [UUID: (clips: [Clip], sound: TrackSound)], [String: Waveform]) in
                let changed = tracks.filter { old[$0.id]?.clips != $0.clips }
                let sounds = TrackRoom.recordings(of: changed, take, store, sampleRate: sampleRate, known: known)
                var new: [UUID: (clips: [Clip], sound: TrackSound)] = [:]
                for track in tracks {
                    new[track.id] = old[track.id].flatMap { $0.clips == track.clips ? $0 : nil } ?? (track.clips, TrackSound.make(track, recordings: sounds, sampleRate: sampleRate))
                }
                let fresh = sounds.filter { known[$0.key] == nil }.mapValues { Waveform($0.voice(), sampleRate: $0.sampleRate) }
                return (sounds, new, fresh)
            }.value
            recordings.merge(result.0) { _, new in new }
            outlines.merge(result.2) { _, new in new }
            // The singer went on editing meanwhile. The next result is on its way.
            guard wanted.map(\.id) == tracks.map(\.id), wanted.map(\.clips) == tracks.map(\.clips) else { return }
            made = result.1
            // Only what the song uses stays in memory.
            let used = Set(tracks.flatMap(\.clips).map(\.file))
            recordings = recordings.filter { used.contains($0.key) }
            order = tracks.map(\.id)
            sounds = tracks.compactMap { result.1[$0.id]?.sound }
            isWorking = false
            done()
        }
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
