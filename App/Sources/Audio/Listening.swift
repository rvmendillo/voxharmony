import CoreML
import VoxCore

/// Listens to a take on this device: the core's own pitch tracker and the Basic Pitch model, side by side.
enum Listening {
    struct Result: Sendable {
        let analysis: Analysis
        /// False for one that is stored already, and when the model could not run: then the app tries again next time.
        let isWorthKeeping: Bool
    }

    static func listen(to audio: AudioSamples, model: @escaping @Sendable () throws -> NoteModel = { try NoteModel() }) async -> Result {
        let x = Listener.analysisSound(audio)
        async let trace = PitchTracker.trace(x)
        async let events = modelNotes(x, model)
        let notes = await events
        var heard = Listener.listen(to: x, trace: await trace, events: notes ?? [])
        // For chords the model hears every note of the take.
        if heard.hasSeveralVoices { heard.readChords(in: x, strengths: try? model().strengths(in: x)) }
        return Result(analysis: heard, isWorthKeeping: notes != nil)
    }

    /// Reads the chords and the beat of a song and finds the take in it.
    static func read(_ song: AudioSamples, name: String, for take: AudioSamples, notes: [SungNote]) -> SongReading {
        let x = Listener.analysisSound(song)
        return SongReading(name: name, song: x, strengths: try? NoteModel().strengths(in: x), take: Listener.analysisSound(take), notes: notes)
    }

    /// What a song needs so that its chords can be read again on another tempo.
    static func evidence(in url: URL) -> ChordEvidence? {
        guard let song = try? AudioImporter.read(url) else { return nil }
        let x = Listener.analysisSound(song)
        return ChordEvidence(x, notes: try? NoteModel().strengths(in: x))
    }

    /// Without the model the melody is still found; only the warning about several voices is lost. For that, twenty seconds
    /// from all over the take are enough, so a long take costs no more than a short one.
    private static func modelNotes(_ x: [Float], _ model: @Sendable () throws -> NoteModel) async -> [BasicPitch.NoteEvent]? {
        try? model().notes(in: x, mostWindows: 10)
    }
}

/// Spotify's Basic Pitch. It hears where notes begin and how many sound at once.
struct NoteModel {
    enum Failure: Error { case missing, unexpectedOutput }

    private let model: MLModel

    init() throws {
        guard let url = Bundle.main.url(forResource: "NMPModel", withExtension: "mlmodelc") else { throw Failure.missing }
        let configuration = MLModelConfiguration()
        #if targetEnvironment(simulator)
        configuration.computeUnits = .cpuOnly
        #else
        // Not the graphics processor: the system refuses it while the screen is locked.
        configuration.computeUnits = .cpuAndNeuralEngine
        #endif
        model = try MLModel(contentsOf: url, configuration: configuration)
    }

    /// `x` is what `Listener.analysisSound` returns. With fewer windows than the sound has, the model hears samples of it
    /// from everywhere, and the times of the notes mean nothing.
    func notes(in x: [Float], mostWindows: Int = .max) throws -> [BasicPitch.NoteEvent] {
        let (note, onset) = try hear(x, mostWindows)
        return BasicPitch.notes(note: note, onset: onset, frameCount: note.count / BasicPitch.noteBins)
    }

    /// How strongly each note sounds in every frame.
    func strengths(in x: [Float]) throws -> [Float] { try hear(x, .max).notes }

    private func hear(_ x: [Float], _ mostWindows: Int) throws -> (notes: [Float], onsets: [Float]) {
        let loudest = x.reduce(Float(0)) { max($0, abs($1)) }
        guard loudest > 0 else { return ([], []) }
        var notes: [[Float]] = [], onsets: [[Float]] = []
        let windows = BasicPitch.windows(x, most: mostWindows), hasAll = windows.count == BasicPitch.windowCount(x.count)
        for window in windows {
            let input = try MLMultiArray(shape: [1, NSNumber(value: window.count), 1], dataType: .float32)
            input.withUnsafeMutableBufferPointer(ofType: Float.self) { buffer, _ in
                for i in window.indices { buffer[i] = window[i] / loudest }
            }
            let output = try model.prediction(from: MLDictionaryFeatureProvider(dictionary: ["input_2": MLFeatureValue(multiArray: input)]))
            guard let note = output.featureValue(for: "Identity_1")?.multiArrayValue,
                  let onset = output.featureValue(for: "Identity_2")?.multiArrayValue else { throw Failure.unexpectedOutput }
            notes.append(MLShapedArray<Float>(converting: note).scalars)
            onsets.append(MLShapedArray<Float>(converting: onset).scalars)
        }
        let length = hasAll ? x.count : windows.count * BasicPitch.hopSamples
        return (BasicPitch.unwrap(notes, bins: BasicPitch.noteBins, originalLength: length),
                BasicPitch.unwrap(onsets, bins: BasicPitch.noteBins, originalLength: length))
    }
}
