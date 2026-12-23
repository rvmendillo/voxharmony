import SwiftUI

/// A slider for changes that take a moment to become sound. It reports a value only when the finger lets go.
struct CalmSlider: View {
    let title: String
    let value: Double
    let range: ClosedRange<Double>
    var spoken: ((Double) -> String)?
    let commit: (Double) -> Void
    @State private var moving: Double?
    @State private var isHeld = false

    var body: some View {
        let shown = moving ?? value
        HStack(spacing: 12) {
            Slider(value: Binding { shown } set: { moving = $0 }, in: range) { isMoving in
                isHeld = isMoving
                if !isMoving { finish() }
            }
            .accessibilityLabel(title)
            .accessibilityValue(spoken?(shown) ?? shown.formatted(.percent.precision(.fractionLength(0))))
            if let spoken {
                Text(spoken(shown)).font(.caption.monospacedDigit()).foregroundStyle(Theme.secondary).frame(minWidth: 52, alignment: .trailing).accessibilityHidden(true)
            }
        }
        .frame(minHeight: 44)
        .task(id: moving) {
            // VoiceOver moves a slider without holding it.
            guard moving != nil, !isHeld else { return }
            try? await Task.sleep(for: .milliseconds(400))
            if !Task.isCancelled { finish() }
        }
    }

    private func finish() {
        guard let moving else { return }
        commit(moving)
        self.moving = nil
    }
}
