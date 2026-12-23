import XCTest
@testable import VoxCore

/// The note reader must agree with the reference implementation in Python, which produced the files in `Resources`.
final class BasicPitchTests: XCTestCase {
    private func data(_ name: String) throws -> Data {
        try Data(contentsOf: URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("Resources/\(name)"))
    }

    private func matrix(_ name: String) throws -> [Float] { try data(name).withUnsafeBytes { Array($0.bindMemory(to: Float.self)) } }

    func testNotesMatchTheReference() throws {
        let truth = try XCTUnwrap(JSONSerialization.jsonObject(with: data("bp_piano_notes.json")) as? [String: Any])
        let frames = try XCTUnwrap(truth["frames"] as? Int)
        let notes = BasicPitch.notes(note: try matrix("bp_piano_note.f32"), onset: try matrix("bp_piano_onset.f32"), frameCount: frames)
        let reference = try XCTUnwrap(truth["notes"] as? [[Any]]).map { r in
            BasicPitch.NoteEvent(startFrame: r[0] as! Int, endFrame: r[1] as! Int, pitch: r[2] as! Int, amplitude: (r[3] as! NSNumber).doubleValue)
        }
        func name(_ e: BasicPitch.NoteEvent) -> String { "\(e.startFrame)-\(e.endFrame)-\(e.pitch)" }
        XCTAssertEqual(notes.count, reference.count)
        XCTAssertEqual(Set(notes.map(name)), Set(reference.map(name)))
        let loudness = Dictionary(reference.map { (name($0), $0.amplitude) }, uniquingKeysWith: { a, _ in a })
        for e in notes { XCTAssertEqual(e.amplitude, loudness[name(e)] ?? -1, accuracy: 1e-4) }
        let times = try XCTUnwrap(truth["times"] as? [Double])
        for i in stride(from: 0, to: frames, by: 37) { XCTAssertEqual(BasicPitch.frameTime(i), times[i], accuracy: 1e-9) }
    }

    func testWindowsJoinWithoutAGap() {
        let audio = (0..<100_000).map { Float($0 % 97) }
        let windows = BasicPitch.windows(audio)
        XCTAssertTrue(windows.allSatisfy { $0.count == BasicPitch.windowSamples })
        // A stand-in for the model writes each frame's own number.
        let outputs = windows.indices.map { w -> [Float] in
            var out: [Float] = []
            for f in 0..<172 { out += [Float](repeating: Float(w * 1_000 + f), count: 2) }
            return out
        }
        let joined = BasicPitch.unwrap(outputs, bins: 2, originalLength: audio.count)
        XCTAssertEqual(joined.count / 2, Int(floor(Double(audio.count) * 86 / 22_050)))
        XCTAssertEqual(joined[0], 15)
        XCTAssertEqual(joined[2 * 142], 1_015)
    }
}
