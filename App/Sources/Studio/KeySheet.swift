import SwiftUI
import VoxCore

/// The three likeliest keys, and all 24.
struct KeySheet: View {
    let candidates: [KeyCandidate]
    let inUse: Key?
    let isChosen: Bool
    let choose: (Key?) -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                if !candidates.isEmpty {
                    Section("What the melody says") {
                        ForEach(candidates, id: \.key) { candidate in
                            row(candidate.key, detail: Wording.percent(candidate.confidence))
                        }
                    }
                }
                ForEach(Key.Mode.allCases, id: \.self) { mode in
                    Section(mode == .major ? "Major" : "Minor") {
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 72), spacing: 8)], spacing: 8) {
                            ForEach(Key.all.filter { $0.mode == mode }, id: \.self, content: cell)
                        }
                        .listRowBackground(Color.clear)
                        .listRowInsets(EdgeInsets())
                    }
                }
                if isChosen {
                    Button("Use what the melody says") { choose(nil) }
                }
            }
            .scrollContentBackground(.hidden)
            .background(Theme.surface)
            .navigationTitle("Key")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("Done") { dismiss() } }
        }
        .presentationDetents([.medium, .large])
    }

    private func row(_ key: Key, detail: String) -> some View {
        Button { choose(key) } label: {
            HStack {
                Text(key.name).foregroundStyle(Theme.ink)
                Spacer()
                Text(detail).foregroundStyle(Theme.secondary).monospacedDigit()
                Image(systemName: "checkmark").foregroundStyle(Theme.indigo).opacity(key == inUse ? 1 : 0)
            }
            .frame(minHeight: 28)
        }
        .listRowBackground(Theme.raised)
        .accessibilityAddTraits(key == inUse ? .isSelected : [])
    }

    private func cell(_ key: Key) -> some View {
        let isInUse = key == inUse, shape = RoundedRectangle(cornerRadius: Theme.controlRadius, style: .continuous)
        return Button { choose(key) } label: {
            Text(key.shortName)
                .font(.body.weight(.semibold))
                .foregroundStyle(isInUse ? Color.white : Theme.ink)
                .frame(maxWidth: .infinity, minHeight: 44)
                .background(isInUse ? Theme.button : Theme.raised, in: shape)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(key.name)
        .accessibilityAddTraits(isInUse ? .isSelected : [])
    }
}
