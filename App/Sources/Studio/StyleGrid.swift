import SwiftUI
import VoxCore

/// The harmony styles. Tap one to hear it.
struct StyleGrid: View {
    let selected: Style
    let isSinging: Bool
    let choose: (Style) -> Void

    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 12, alignment: .top)], spacing: 12) {
            ForEach(Style.all + [Style.solo]) { style in card(style) }
        }
    }

    private func card(_ style: Style) -> some View {
        let isSelected = style.id == selected.id, shape = RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous)
        return Button { choose(style) } label: {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Image(systemName: style.symbol).font(.title3).foregroundStyle(Theme.indigo)
                    Spacer()
                    if isSelected {
                        if isSinging { ProgressView() } else { Image(systemName: "checkmark.circle.fill").foregroundStyle(Theme.indigo) }
                    }
                }
                .frame(minHeight: 24)
                Text(style.name).font(.headline).foregroundStyle(Theme.ink)
                Text(style.hint).font(.caption).foregroundStyle(Theme.secondary)
            }
            .multilineTextAlignment(.leading)
            .padding(12)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(Theme.raised, in: shape)
            .overlay(shape.stroke(isSelected ? Theme.indigo : .clear, lineWidth: 2))
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(style.name)
        .accessibilityValue(isSelected && isSinging ? "Being made" : style.hint)
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
        .accessibilityIdentifier("style-\(style.id)")
    }
}
