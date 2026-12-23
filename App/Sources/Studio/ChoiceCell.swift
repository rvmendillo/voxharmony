import SwiftUI

/// A small name to choose from a grid, such as a key or a chord.
struct ChoiceCell: View {
    let name: String
    let spokenName: String
    let isSelected: Bool
    let choose: () -> Void

    static let columns = [GridItem(.adaptive(minimum: 72), spacing: 8)]

    var body: some View {
        Button(action: choose) {
            Text(name)
                .font(.body.weight(.semibold))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .foregroundStyle(isSelected ? Color.white : Theme.ink)
                .frame(maxWidth: .infinity, minHeight: 44)
                .background(isSelected ? Theme.button : Theme.raised, in: RoundedRectangle(cornerRadius: Theme.controlRadius, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(spokenName)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}
