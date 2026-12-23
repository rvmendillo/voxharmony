import SwiftUI
import VoxCore

/// The loudness outline of a take. Tap or drag to move the playhead.
struct WaveformView: View {
    let waveform: Waveform
    let position: Double
    let seek: (Double) -> Void

    var body: some View {
        GeometryReader { area in
            Canvas { context, size in
                let step: CGFloat = 4, count = max(1, Int(size.width / step))
                let top = max(0.05, waveform.levels.max() ?? 1), length = max(waveform.duration, 0.001)
                for i in 0..<count {
                    let from = length * Double(i) / Double(count), to = length * Double(i + 1) / Double(count)
                    let height = max(2, CGFloat(waveform.level(from: from, to: to) / top) * size.height)
                    let bar = CGRect(x: CGFloat(i) * step, y: (size.height - height) / 2, width: 2.5, height: height)
                    context.fill(Path(roundedRect: bar, cornerRadius: 1.25), with: .color(from < position ? Theme.lead : Theme.lead.opacity(0.4)))
                }
                let x = CGFloat(position / length) * size.width
                context.fill(Path(CGRect(x: x - 1, y: 0, width: 2, height: size.height)), with: .color(Theme.ink))
            }
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0).onChanged { seek(waveform.duration * $0.location.x / max(1, area.size.width)) })
        }
        .padding(12)
        .background(Theme.raised, in: RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous))
        .accessibilityElement()
        .accessibilityLabel("Waveform")
        .accessibilityValue("\(Format.spoken(position)) of \(Format.spoken(waveform.duration))")
        .accessibilityAdjustableAction { seek(position + ($0 == .increment ? 2 : -2)) }
    }
}
