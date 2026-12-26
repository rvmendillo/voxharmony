import SwiftUI
import VoxCore

/// Patterns of a drum track, and the bars they play in.
struct BeatEditor: View {
    let drums: DrumPart
    let song: SongFrame
    let player: TakePlayer
    let change: (Bool, (inout DrumPart) -> Void) -> Void
    @State private var at = 0
    /// Both grow with the text.
    @ScaledMetric(relativeTo: .caption) private var nameWidth: CGFloat = 68
    @ScaledMetric(relativeTo: .subheadline) private var barHeight: CGFloat = 52

    private var place: Int { min(at, drums.patterns.count - 1) }
    /// Steps of one bar of this song.
    private var steps: Int { min(DrumPart.steps, 4 * max(1, song.beats.beatsPerBar)) }
    private static func letter(_ i: Int) -> String { ["A", "B", "C", "D"][i % 4] }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Picker("Kit", selection: Binding { drums.kit } set: { kit in change(true) { $0.kit = kit } }) {
                ForEach(DrumPart.Kit.allCases, id: \.self) { Text($0.name).tag($0) }
            }
            .pickerStyle(.segmented)
            HStack(spacing: 8) {
                ForEach(drums.patterns.indices, id: \.self) { i in
                    Button(BeatEditor.letter(i)) { at = i }
                        .buttonStyle(CellButton(isOn: i == place))
                        .accessibilityLabel("Pattern \(BeatEditor.letter(i))")
                        .accessibilityAddTraits(i == place ? .isSelected : [])
                }
                if drums.patterns.count < DrumPart.mostPatterns {
                    Button { change(true) { $0.patterns.append($0.patterns[place]) }; at = drums.patterns.count } label: { Image(systemName: "plus") }
                        .buttonStyle(CellButton(isOn: false))
                        .accessibilityLabel("New pattern")
                }
                Spacer()
                Menu("Fill in") {
                    ForEach(DrumPart.ready, id: \.name) { ready in Button(ready.name) { change(true) { $0.patterns[place] = ready.pattern } } }
                    Button("Empty", role: .destructive) { change(true) { $0.patterns[place] = DrumPart.Pattern() } }
                    if drums.patterns.count > 1 {
                        Button("Remove pattern \(BeatEditor.letter(place))", role: .destructive) { [place] in change(true) { $0.removePattern(place) }; at = max(0, place - 1) }
                    }
                }
                .frame(minHeight: 44)
            }
            ScrollView(.horizontal) { grid }.scrollIndicators(.hidden)
            Text("Tap once for a hit, twice for a soft one.").font(.caption).foregroundStyle(Theme.secondary)
            HStack(spacing: 12) {
                Text("Swing").font(.caption).foregroundStyle(Theme.secondary).accessibilityHidden(true)
                CalmSlider(title: "Swing", value: drums.swing, range: 0...1, spoken: Wording.share) { new in change(true) { $0.swing = new } }
            }
            Text("Bars").font(.subheadline.weight(.semibold)).foregroundStyle(Theme.ink).accessibilityAddTraits(.isHeader)
            ScrollView(.horizontal) {
                LazyHStack(spacing: 6) {
                    ForEach(0..<song.barCount, id: \.self) { bar in
                        let pattern = drums.pattern(ofBar: bar)
                        // A tap goes on to the next pattern, and after the last one to silence.
                        Button { next(bar, pattern) } label: {
                            VStack(spacing: 2) {
                                Text("\(bar + 1)").font(.caption2).foregroundStyle(Theme.secondary)
                                Text(pattern.map(BeatEditor.letter) ?? "–")
                            }
                        }
                        .buttonStyle(CellButton(isOn: false))
                        .accessibilityLabel("Bar \(bar + 1)")
                        .accessibilityValue(pattern.map { "Pattern \(BeatEditor.letter($0))" } ?? "Silent")
                    }
                }
            }
            .frame(height: max(52, barHeight))
            .scrollIndicators(.hidden)
        }
        .padding(12)
        .background(Theme.raised, in: RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous))
    }

    private func next(_ bar: Int, _ pattern: Int?) {
        let new: Int? = pattern == nil ? 0 : pattern! + 1 < drums.patterns.count ? pattern! + 1 : nil
        change(true) { $0.put(new, onBar: bar, of: song.barCount) }
    }

    /// The step that sounds now, when this pattern plays.
    private var now: Int? {
        guard player.isPlaying else { return nil }
        let beat = song.beat(at: player.position), bar = Int((beat / Double(max(1, song.beats.beatsPerBar))).rounded(.down))
        guard beat >= 0, drums.pattern(ofBar: bar) == place else { return nil }
        return Int((beat - Double(bar * song.beats.beatsPerBar)) * 4)
    }

    private var grid: some View {
        let now = now
        return Grid(horizontalSpacing: 4, verticalSpacing: 4) {
            ForEach(DrumPart.sounds.indices, id: \.self) { row in
                GridRow {
                    Text(DrumPart.sounds[row].name).font(.caption.weight(.semibold)).foregroundStyle(Theme.ink).fixedSize().frame(width: nameWidth, alignment: .leading)
                    ForEach(0..<steps, id: \.self) { step in
                        let level = drums.patterns[place].rows[row][step]
                        Button { change(true) { $0.patterns[place].tap(row, step) } } label: {
                            RoundedRectangle(cornerRadius: 6)
                                .fill(level > 0 ? Theme.button.opacity(level > 0.7 ? 1 : 0.5) : (step / 4) % 2 == 0 ? Theme.surface : Theme.surface.opacity(0.5))
                                .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(step == now ? Theme.ink : Theme.secondary.opacity(0.35), lineWidth: step == now ? 2 : 1))
                                .frame(width: 34, height: 38)
                                .frame(minHeight: 44)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("\(DrumPart.sounds[row].name), step \(step + 1)")
                        .accessibilityValue(level == 0 ? "Off" : level > 0.7 ? "On" : "Soft")
                        .accessibilityIdentifier("step-\(row)-\(step)")
                    }
                }
            }
        }
    }
}

/// A small square button.
struct CellButton: ButtonStyle {
    let isOn: Bool
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(isOn ? Color.white : Theme.indigo)
            .frame(minWidth: 44, minHeight: 44)
            .background(isOn ? Theme.button : Theme.surface, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            .opacity(configuration.isPressed ? 0.7 : 1)
    }
}
