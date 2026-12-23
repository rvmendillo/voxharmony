import SwiftUI

/// The work of others in this app, with its licences.
struct LicencesView: View {
    @Environment(\.dismiss) private var dismiss

    /// The text in its paragraphs, so that only what is on the screen has to be laid out.
    private static let parts: [String] = {
        guard let url = Bundle.main.url(forResource: "THIRD_PARTY_NOTICES", withExtension: "md"),
              let text = try? String(contentsOf: url, encoding: .utf8) else { return [] }
        return text.components(separatedBy: "\n\n").map { $0.replacingOccurrences(of: "```", with: "").trimmingCharacters(in: .newlines) }.filter { !$0.isEmpty }
    }()

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 12) {
                    ForEach(LicencesView.parts.indices, id: \.self) { i in part(LicencesView.parts[i]) }
                }
                .padding(16)
            }
            .background(Theme.surface)
            .navigationTitle("Licences")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("Done") { dismiss() } }
        }
    }

    @ViewBuilder
    private func part(_ text: String) -> some View {
        if text.hasPrefix("#") {
            Text(text.drop { $0 == "#" || $0 == " " }).font(.headline).foregroundStyle(Theme.ink).accessibilityAddTraits(.isHeader)
        } else {
            Text(text).font(.footnote).foregroundStyle(Theme.ink).textSelection(.enabled)
        }
    }
}
