import SwiftUI

/// Version, privacy, the user guide and the work of others. All of it is inside the app.
struct AboutView: View {
    @Environment(\.dismiss) private var dismiss

    private var version: String {
        let info = Bundle.main.infoDictionary
        return "Version \(info?["CFBundleShortVersionString"] as? String ?? "?") (\(info?["CFBundleVersion"] as? String ?? "?"))"
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    BrandHeader().listRowInsets(EdgeInsets())
                    Text(version).foregroundStyle(Theme.secondary).accessibilityIdentifier("version")
                }
                .listRowBackground(Theme.raised)
                Section(titled: "Privacy") {
                    Text("Your singing and your films stay on this device. The app has no account, no advertising and no analytics, and it never goes online. A sound or a video leaves it only when you share it.")
                        .foregroundStyle(Theme.ink)
                }
                .listRowBackground(Theme.raised)
                Section {
                    NavigationLink { TextPage(title: "Guide", file: "guide") } label: { Label("Guide", systemImage: "book") }.accessibilityIdentifier("guide")
                    NavigationLink { TextPage(title: "Licences", file: "THIRD_PARTY_NOTICES") } label: { Label("Licences", systemImage: "doc.text") }.accessibilityIdentifier("licences")
                }
                .listRowBackground(Theme.raised)
            }
            .scrollContentBackground(.hidden)
            .background(Theme.surface)
            .navigationTitle("About")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("Done") { dismiss() } }
        }
    }
}

/// A Markdown file of the app as text: headings, paragraphs, lists, tables and licence texts.
struct TextPage: View {
    enum Block: Equatable {
        case heading(String, Int), text(String), item(String), row([String], isHead: Bool), plain(String)
    }

    let title: String
    let file: String
    @State private var blocks: [Block] = []

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 10) {
                ForEach(blocks.indices, id: \.self) { i in view(blocks[i]) }
            }
            .padding(16)
            .frame(maxWidth: 720, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .background(Theme.surface)
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
        .task {
            guard blocks.isEmpty, let url = Bundle.main.url(forResource: file, withExtension: "md"), let text = try? String(contentsOf: url, encoding: .utf8) else { return }
            blocks = TextPage.blocks(text)
        }
    }

    @ViewBuilder
    private func view(_ block: Block) -> some View {
        switch block {
        case .heading(let text, let level):
            Text(text).font(level == 1 ? .title2.bold() : level == 2 ? .title3.bold() : .headline).foregroundStyle(Theme.ink).padding(.top, 8).accessibilityAddTraits(.isHeader)
        case .text(let text): words(text)
        case .item(let text):
            HStack(alignment: .firstTextBaseline, spacing: 8) { Text("•").foregroundStyle(Theme.indigo).accessibilityHidden(true); words(text) }
        case .row(let cells, let isHead):
            if !isHead {
                VStack(alignment: .leading, spacing: 2) {
                    words(cells.first ?? "").fontWeight(.semibold)
                    ForEach(cells.indices.dropFirst(), id: \.self) { i in words(cells[i]) }
                }
                .padding(.vertical, 2)
            }
        case .plain(let text): Text(text).font(.footnote).foregroundStyle(Theme.secondary).textSelection(.enabled)
        }
    }

    /// Bold and slanted words are kept. Addresses stay plain text: the app opens nothing.
    private func words(_ text: String) -> Text {
        var string = (try? AttributedString(markdown: text, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace))) ?? AttributedString(text)
        string.link = nil
        return Text(string).font(.body).foregroundStyle(Theme.ink)
    }

    static func blocks(_ text: String) -> [Block] {
        var out: [Block] = [], paragraph: [String] = [], plain: [String]?, isHead = true
        func close() { if !paragraph.isEmpty { out.append(.text(paragraph.joined(separator: " "))); paragraph = [] } }
        for line in text.components(separatedBy: "\n") {
            if line.hasPrefix("```") {
                close()
                if let lines = plain {
                    // In pieces, so that only what is on the screen has to be laid out.
                    out += lines.joined(separator: "\n").components(separatedBy: "\n\n").filter { !$0.isEmpty }.map { .plain($0) }
                    plain = nil
                } else { plain = [] }
                continue
            }
            if plain != nil { plain!.append(line); continue }
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed.hasPrefix("|") {
                close()
                let cells = trimmed.split(separator: "|").map { $0.trimmingCharacters(in: .whitespaces) }
                if cells.allSatisfy({ $0.allSatisfy { "-: ".contains($0) } }) { isHead = false } else { out.append(.row(cells, isHead: isHead)) }
                continue
            }
            isHead = true
            if trimmed.isEmpty { close() }
            else if trimmed.hasPrefix("#") { close(); let level = trimmed.prefix { $0 == "#" }.count; out.append(.heading(trimmed.dropFirst(level).trimmingCharacters(in: .whitespaces), level)) }
            else if trimmed.hasPrefix("- ") { close(); out.append(.item(String(trimmed.dropFirst(2)))) }
            else { paragraph.append(trimmed) }
        }
        close()
        return out
    }
}
