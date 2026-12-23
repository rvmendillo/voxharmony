import Foundation

// Sounds and measures that several tests share. Short steps, because the compiler of the newest Xcode gives up on long
// expressions.

/// A steady tone.
func sine(_ hz: Double, level: Double = 1, count: Int, rate: Double = 44_100) -> [Float] {
    let step = 2 * Double.pi * hz / rate
    return (0..<count).map { i in Float(level * sin(step * Double(i))) }
}

/// The largest difference between two samples that follow each other. A click is much larger than the sound around it.
func largestStep(_ x: [Float]) -> Float {
    var out: Float = 0
    for i in x.indices.dropFirst() { out = max(out, abs(x[i] - x[i - 1])) }
    return out
}

/// The sharpest corner in a sound. Low tones have hardly any, however loud they are, and every click has one.
func sharpestCorner(_ x: ArraySlice<Float>) -> Float {
    var out: Float = 0
    for i in x.indices.dropFirst().dropLast() { out = max(out, abs(x[i + 1] - 2 * x[i] + x[i - 1])) }
    return out
}

/// The largest difference between two sounds.
func largestGap(_ a: [Float], _ b: [Float]) -> Float {
    var out: Float = 0
    for i in 0..<min(a.count, b.count) { out = max(out, abs(a[i] - b[i])) }
    return out
}
