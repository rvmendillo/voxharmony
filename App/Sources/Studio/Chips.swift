import SwiftUI
import VoxCore

/// A small button that shows one fact about the take and opens its sheet.
struct Chip: View {
    let label: String
    let symbol: String
    let title: String
    var detail = ""
    /// The singer chose it.
    var isChosen = false
    /// The app is not sure.
    var isUnsure = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Image(systemName: isChosen ? "lock.fill" : symbol).font(.footnote).foregroundStyle(Theme.indigo)
                Text(title).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.ink)
                if !detail.isEmpty { Text(detail).font(.subheadline.monospacedDigit()).foregroundStyle(Theme.secondary) }
            }
            .multilineTextAlignment(.leading)
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .frame(minHeight: 44)
            .background(Theme.raised, in: shape)
            .overlay(shape.stroke(Theme.indigo.opacity(isUnsure ? 0.8 : 0.3), style: StrokeStyle(lineWidth: 1, dash: isUnsure ? [3, 3] : [])))
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
        .accessibilityValue([title, detail, isChosen ? "your choice" : ""].filter { !$0.isEmpty }.joined(separator: ", "))
        .accessibilityHint("Opens the choices.")
    }

    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: Theme.controlRadius, style: .continuous) }
}

/// The words for what the app heard and what the singer chose.
enum Wording {
    static func share(_ value: Double) -> String { value.formatted(.percent.precision(.fractionLength(0))) }

    static func speed(_ seconds: Double) -> String {
        let milliseconds = Int((seconds * 1_000).rounded())
        return milliseconds == 0 ? "At once" : "\(milliseconds) ms"
    }

    static func seconds(_ seconds: Double) -> String { seconds.formatted(.number.precision(.fractionLength(2))) + " s" }

    static func name(_ source: ChordSource) -> String {
        switch source {
        case .melody: "Melody"
        case .recording: "Recording"
        case .song: "Song"
        }
    }

    /// The one effect that is on, or how many are.
    static func effects(_ take: Take) -> String {
        var names = [take.leadEffect?.preset?.name, take.harmonyEffect?.preset?.name].compactMap(\.self)
        if take.tune?.isOff == false { names.insert("Tune", at: 0) }
        return names.count > 1 ? "\(names.count) on" : names.first ?? ""
    }

    /// Never 100 %: an estimate is not a fact.
    static func percent(_ confidence: Double) -> String { min(0.99, confidence).formatted(.percent.precision(.fractionLength(0))) }

    static func key(_ candidate: KeyCandidate) -> String { (candidate.confidence >= 0.5 ? "Probably " : "Maybe ") + candidate.key.name }

    static func beat(_ grid: BeatGrid?) -> String {
        guard let grid else { return "Free" }
        return "\(Int(grid.beatsPerMinute.rounded())) BPM · \(grid.beatsPerBar)/4"
    }
}

/// Puts its views side by side and begins a new line when one no longer fits.
struct FlowLayout: Layout {
    var spacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let places = arrange(subviews, in: proposal.width ?? .infinity)
        return CGSize(width: places.map(\.maxX).max() ?? 0, height: places.map(\.maxY).max() ?? 0)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (view, place) in zip(subviews, arrange(subviews, in: bounds.width)) {
            view.place(at: CGPoint(x: bounds.minX + place.minX, y: bounds.minY + place.minY), proposal: ProposedViewSize(place.size))
        }
    }

    private func arrange(_ subviews: Subviews, in width: CGFloat) -> [CGRect] {
        var x: CGFloat = 0, y: CGFloat = 0, line: CGFloat = 0
        return subviews.map { view in
            var size = view.sizeThatFits(.unspecified)
            if size.width > width { size = view.sizeThatFits(ProposedViewSize(width: width, height: nil)) }
            if x > 0, x + size.width > width { x = 0; y += line + spacing; line = 0 }
            defer { x += size.width + spacing; line = max(line, size.height) }
            return CGRect(origin: CGPoint(x: x, y: y), size: size)
        }
    }
}
