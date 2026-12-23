import SwiftUI
import VoxCore

/// The chords above the notes. It shares the time window with the note view, so both stay in line.
struct ChordLane: View {
    let runs: [ChordRun]
    let key: Key?
    let window: TimeWindow
    /// The moment that was tapped.
    let choose: (Double) -> Void

    static let height: CGFloat = 44

    var body: some View {
        ZStack(alignment: .topLeading) {
            Color.clear
            ForEach(runs.filter { $0.end > window.start && $0.start < window.end }) { run in chip(run) }
        }
        .frame(height: ChordLane.height)
        .clipped()
    }

    private func chip(_ run: ChordRun) -> some View {
        let left = window.x(run.start), width = max(6, window.x(run.end) - left - 2), shape = RoundedRectangle(cornerRadius: 8, style: .continuous)
        // The name stays in view while the front of a long chord has scrolled out.
        let hidden = min(max(0, -left), max(0, width - 40))
        return Text(run.chord?.name(in: key) ?? "–")
            .font(.subheadline.weight(.semibold))
            .lineLimit(1)
            .minimumScaleFactor(0.6)
            .foregroundStyle(Theme.ink)
            .padding(.leading, hidden + 6)
            .padding(.trailing, 2)
            .frame(width: width, height: 32, alignment: .leading)
            .background(Theme.indigo.opacity(run.isChosen ? 0.24 : 0.1), in: shape)
            .overlay(shape.strokeBorder(Theme.indigo.opacity(0.75), style: StrokeStyle(lineWidth: 1, dash: run.isSure ? [] : [2, 3])))
            .frame(height: ChordLane.height)
            .contentShape(Rectangle())
            .onTapGesture { place in choose(window.time(left + place.x)) }
            .offset(x: left)
            // Names stop growing where they would no longer fit. The chord sheet shows them in the full text size.
            .dynamicTypeSize(...DynamicTypeSize.xLarge)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(run.chord?.spokenName(in: key) ?? "No chord")
            .accessibilityValue(run.isChosen ? "your choice" : run.isSure ? "" : "a guess")
            .accessibilityHint("Opens other chords for this place.")
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { choose(max(run.start, window.start) + 0.01) }
            .accessibilityIdentifier("chord-\(run.id)")
    }
}
