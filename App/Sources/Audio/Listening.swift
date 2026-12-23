import CoreML
import VoxCore

/// Listens to a take on this device: the core's own pitch tracker and the Basic Pitch model, side by side.
enum Listening {
    static func listen(to audio: AudioSamples) async -> Analysis {
        let x = Listener.analysisSound(audio)
        async let trace = PitchTracker.trace(x)
        async let events = modelNotes(x)
        return Listener.listen(to: x, trace: await trace, events: await events)
    }

    /// Without the model the melody is still found; only the warning about several voices is lost.
    private static func modelNotes(_ x: [Float]) async -> [BasicPitch.NoteEvent] {
        (try? NoteModel().notes(in: x)) ?? []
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

    /// `x` is what `Listener.analysisSound` returns.
    func notes(in x: [Float]) throws -> [BasicPitch.NoteEvent] {
        let loudest = x.reduce(Float(0)) { max($0, abs($1)) }
        guard loudest > 0 else { return [] }
        var notes: [[Float]] = [], onsets: [[Float]] = []
        for window in BasicPitch.windows(x.map { $0 / loudest }) {
            let input = try MLMultiArray(shape: [1, NSNumber(value: window.count), 1], dataType: .float32)
            input.withUnsafeMutableBufferPointer(ofType: Float.self) { buffer, _ in
                for i in window.indices { buffer[i] = window[i] }
            }
            let output = try model.prediction(from: MLDictionaryFeatureProvider(dictionary: ["input_2": MLFeatureValue(multiArray: input)]))
            guard let note = output.featureValue(for: "Identity_1")?.multiArrayValue,
                  let onset = output.featureValue(for: "Identity_2")?.multiArrayValue else { throw Failure.unexpectedOutput }
            notes.append(MLShapedArray<Float>(converting: note).scalars)
            onsets.append(MLShapedArray<Float>(converting: onset).scalars)
        }
        let note = BasicPitch.unwrap(notes, bins: BasicPitch.noteBins, originalLength: x.count)
        let onset = BasicPitch.unwrap(onsets, bins: BasicPitch.noteBins, originalLength: x.count)
        return BasicPitch.notes(note: note, onset: onset, frameCount: note.count / BasicPitch.noteBins)
    }
}
