import SwiftUI
import VoxCore

/// Another chord for one place, or for every neighbour with the same chord.
struct ChordEditor: View {
    /// The moment that was tapped.
    let time: Double
    let chords: [ChordSpan]
    let runs: [ChordRun]
    /// The likeliest ones here.
    let options: [Chord]
    let key: Key?
    let put: (Chord?, Double, Double) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var isWhole = false
    @State private var kind = Chord.Kind.major

    private var span: ChordSpan? { chords.index(at: time).map { chords[$0] } }
    private var run: ChordRun? { runs.first { $0.start <= time && time < $0.end } }

    var body: some View {
        NavigationStack {
            List {
                if let span, let run {
                    Section {
                        HStack(alignment: .firstTextBaseline) {
                            Text(span.chord?.name(in: key) ?? "No chord").font(.largeTitle.bold()).foregroundStyle(Theme.ink)
                                .accessibilityLabel(span.chord?.spokenName(in: key) ?? "No chord")
                                .accessibilityIdentifier("chord-name")
                            Spacer()
                            Text(span.confidence >= 1 ? "" : "\(Wording.percent(span.confidence)) sure").foregroundStyle(Theme.secondary)
                        }
                        if run.spans.count > 1 {
                            Picker("Change", selection: $isWhole) {
                                Text("Only here").tag(false)
                                Text("All \(run.spans.count) in a row").tag(true)
                            }
                            .pickerStyle(.segmented)
                        }
                    }
                    .listRowBackground(Theme.raised)
                    if !options.isEmpty { grid("Likely here", options, span.chord) }
                    if let key { grid("In \(key.name)", Chord.family(of: key), span.chord) }
                    any(span.chord)
                    Section { Button("No chord here") { set(nil) } }.listRowBackground(Theme.raised)
                }
            }
            .scrollContentBackground(.hidden)
            .background(Theme.surface)
            .navigationTitle("Chord")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("Done") { dismiss() } }
        }
        .presentationDetents([.medium, .large])
    }

    private func grid(_ title: String, _ chords: [Chord], _ inUse: Chord?) -> some View {
        Section(titled: title) {
            LazyVGrid(columns: ChoiceCell.columns, spacing: 8) {
                ForEach(chords, id: \.self) { chord in
                    ChoiceCell(name: chord.name(in: key), spokenName: chord.spokenName(in: key), isSelected: chord == inUse) { set(chord) }
                }
            }
            .listRowBackground(Color.clear)
            .listRowInsets(EdgeInsets())
        }
    }

    /// Every root with every kind.
    private func any(_ inUse: Chord?) -> some View {
        Section(titled: "Any chord") {
            Picker("Kind", selection: $kind) {
                ForEach(Chord.Kind.allCases, id: \.self) { Text($0.spoken.capitalized).tag($0) }
            }
            .listRowBackground(Theme.raised)
            LazyVGrid(columns: ChoiceCell.columns, spacing: 8) {
                ForEach(0..<12, id: \.self) { root in
                    let chord = Chord(root, kind)
                    ChoiceCell(name: chord.name(in: key), spokenName: chord.spokenName(in: key), isSelected: chord == inUse) { set(chord) }
                }
            }
            .listRowBackground(Color.clear)
            .listRowInsets(EdgeInsets())
        }
    }

    private func set(_ chord: Chord?) {
        guard let span, let run else { return }
        put(chord, isWhole ? run.start : span.start, isWhole ? run.end : span.end)
    }
}
