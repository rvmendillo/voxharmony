import SwiftUI

/// A sound to choose, with a line that says how it sounds.
struct ChoiceCard: View {
    let symbol: String
    let name: String
    let hint: String
    let isSelected: Bool
    /// The app is still making it.
    var isBusy = false
    let choose: () -> Void

    /// As many cards side by side as fit.
    static let columns = [GridItem(.adaptive(minimum: 150), spacing: 12, alignment: .top)]

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous)
        Button(action: choose) {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Image(systemName: symbol).font(.title3).foregroundStyle(Theme.indigo)
                    Spacer()
                    if isSelected {
                        if isBusy { ProgressView() } else { Image(systemName: "checkmark.circle.fill").foregroundStyle(Theme.indigo) }
                    }
                }
                .frame(minHeight: 24)
                Text(name).font(.headline).foregroundStyle(Theme.ink)
                Text(hint).font(.caption).foregroundStyle(Theme.secondary)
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
        .accessibilityLabel(name)
        .accessibilityValue(isSelected && isBusy ? "Being made" : hint)
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
    }
}
