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

    /// Without the model the melody is still found; only the warning about several voices is lost. For that, twenty seconds
    /// from all over the take are enough, so a long take costs no more than a short one.
    private static func modelNotes(_ x: [Float]) async -> [BasicPitch.NoteEvent] {
        (try? NoteModel().notes(in: x, mostWindows: 10)) ?? []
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
        let loudest = x.reduce(Float(0)) { max($0, abs($1)) }
        guard loudest > 0 else { return [] }
        var notes: [[Float]] = [], onsets: [[Float]] = []
        let all = BasicPitch.windows(x.map { $0 / loudest }), count = min(mostWindows, all.count)
        for window in (0..<count).map({ all[$0 * all.count / count] }) {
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
        let length = count == all.count ? x.count : count * BasicPitch.hopSamples
        let note = BasicPitch.unwrap(notes, bins: BasicPitch.noteBins, originalLength: length)
        let onset = BasicPitch.unwrap(onsets, bins: BasicPitch.noteBins, originalLength: length)
        return BasicPitch.notes(note: note, onset: onset, frameCount: note.count / BasicPitch.noteBins)
    }
}
