import SwiftUI
import VoxCore

/// The harmony styles. Tap one to hear it.
struct StyleGrid: View {
    let selected: Style
    let isSinging: Bool
    let choose: (Style) -> Void

    var body: some View {
        LazyVGrid(columns: ChoiceCard.columns, spacing: 12) {
            ForEach(Style.all + [Style.solo]) { style in
                ChoiceCard(symbol: style.symbol, name: style.name, hint: style.hint, isSelected: style.id == selected.id, isBusy: isSinging) { choose(style) }
                    .accessibilityIdentifier("style-\(style.id)")
            }
        }
    }
}
