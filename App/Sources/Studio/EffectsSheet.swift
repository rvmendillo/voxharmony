import SwiftUI
import VoxCore

/// Tune for the lead, and a finished sound for the lead and for the harmonies.
struct EffectsSheet: View {
    private enum Part: String, CaseIterable, Identifiable {
        case lead = "You", harmonies = "Harmonies"
        var id: Self { self }
    }

    let take: Take
    let key: Key?
    /// Without a melody nothing can be sung again, so only the effects of the mixer are left.
    let hasMelody: Bool
    let isSinging: Bool
    let player: TakePlayer
    /// Changes the take, and says whether the finger has let go.
    let change: (Bool, (inout Take) -> Void) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var part = Part.lead

    private var choice: EffectChoice? { part == .lead ? take.leadEffect : take.harmonyEffect }

    private var presets: [EffectPreset] { EffectPreset.all.filter { hasMelody || !$0.singsAgain } }

    var body: some View {
        NavigationStack {
            ScrollViewReader { scroller in ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    // Tune belongs to the lead. The harmonies follow it.
                    if hasMelody, part == .lead, let key {
                        header("Tune")
                        TuneControl(tune: take.tuneInUse, key: key) { tune in change(true) { $0.tune = tune } }
                    }
                    header("Sound")
                    LazyVGrid(columns: ChoiceCard.columns, spacing: 12) {
                        ForEach(presets) { preset in
                            ChoiceCard(symbol: preset.symbol, name: preset.name, hint: preset.hint, isSelected: preset.id == choice?.id,
                                       isBusy: isSinging && preset.singsAgain) { choose(preset) }
                                .accessibilityIdentifier("effect-\(preset.id)")
                                .id(preset.id)
                        }
                    }
                }
                .padding(16)
            }
            // The sliders come in from below and would cover the card that was just tapped.
            .onChange(of: choice?.id) { _, id in
                guard let id else { return }
                Task { withAnimation { scroller.scrollTo(id, anchor: .center) } }
            } }
            .background(Theme.surface)
            .safeAreaInset(edge: .top, spacing: 0) { parts }
            .safeAreaInset(edge: .bottom, spacing: 0) { dials }
            .navigationTitle("Effects")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button { player.isPlaying ? player.pause() : player.play() } label: {
                        Label(player.isPlaying ? "Pause" : "Play", systemImage: player.isPlaying ? "pause.fill" : "play.fill")
                    }
                }
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
        }
        .presentationDetents([.medium, .large])
    }

    private func header(_ title: String) -> some View {
        Text(title).font(.headline).foregroundStyle(Theme.ink).accessibilityAddTraits(.isHeader)
    }

    /// Whose sound it is. Always in view, or nobody would know what the cards below change.
    @ViewBuilder
    private var parts: some View {
        if hasMelody, !take.style.voices.isEmpty {
            Picker("Sound of", selection: $part) {
                ForEach(Part.allCases) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(.segmented)
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .background(.bar)
        }
    }

    /// How much of the chosen sound, always in reach while the cards scroll.
    @ViewBuilder
    private var dials: some View {
        if let choice, let preset = choice.preset {
            VStack(alignment: .leading, spacing: 0) {
                Text(preset.name).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.ink)
                dial("Amount", choice.amount, \.amount)
                if preset.hasSize { dial("Size", choice.size, \.size) }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .background(.bar)
        }
    }

    /// Heard while the finger moves.
    private func dial(_ title: String, _ value: Double, _ field: WritableKeyPath<EffectChoice, Double>) -> some View {
        HStack(spacing: 12) {
            Text(title).font(.caption).foregroundStyle(Theme.secondary).frame(minWidth: 52, alignment: .leading).accessibilityHidden(true)
            Slider(value: Binding { value } set: { new in set(false) { $0[keyPath: field] = new } }, in: 0...1) { isMoving in
                if !isMoving { set(true) { _ in } }
            }
            .accessibilityLabel(title)
            Text(Wording.share(value)).font(.caption.monospacedDigit()).foregroundStyle(Theme.secondary).frame(minWidth: 44, alignment: .trailing).accessibilityHidden(true)
        }
        .frame(minHeight: 44)
    }

    private func choose(_ preset: EffectPreset) {
        let isOn = choice?.id == preset.id, new = isOn ? nil : EffectChoice(id: preset.id), part = part
        change(true) { take in
            if part == .lead { take.setLeadEffect(new) } else { take.harmonyEffect = new }
        }
        if !isOn { player.play() }
    }

    private func set(_ isDone: Bool, _ edit: (inout EffectChoice) -> Void) {
        let part = part
        change(isDone) { take in
            guard var new = part == .lead ? take.leadEffect : take.harmonyEffect else { return }
            edit(&new)
            if part == .lead { take.setLeadEffect(new) } else { take.harmonyEffect = new }
        }
    }
}

/// Off, three ready settings, and two sliders for what lies in between.
struct TuneControl: View {
    let tune: Tune
    let key: Key
    let change: (Tune) -> Void

    private static let ready: [(name: String, tune: Tune)] = [("Off", .off), ("Gentle", .gentle), ("Pop", .pop), ("Hard", .hard)]

    /// The place of the setting in use, or -1 when the singer made one of their own.
    private var place: Int { tune.isOff ? 0 : TuneControl.ready.firstIndex { $0.tune == tune } ?? -1 }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Picker("Tune", selection: Binding { place } set: { if $0 >= 0 { change(TuneControl.ready[$0].tune) } }) {
                ForEach(TuneControl.ready.indices, id: \.self) { Text(TuneControl.ready[$0].name).tag($0) }
            }
            .pickerStyle(.segmented)
            if tune.isOff {
                Text("Moves your notes to \(key.name). The harmonies follow, and your recording stays as it is. A stereo take is heard in mono.")
                    .font(.caption).foregroundStyle(Theme.secondary)
            } else {
                row("Strength", tune.strength, 0.05...1, Wording.share) { change(Tune(strength: $0, speed: tune.speed)) }
                row("Speed", tune.speed, Tune.speeds, Wording.speed) { change(Tune(strength: tune.strength, speed: $0)) }
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.raised, in: RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous))
    }

    private func row(_ title: String, _ value: Double, _ range: ClosedRange<Double>, _ spoken: @escaping (Double) -> String, _ commit: @escaping (Double) -> Void) -> some View {
        HStack(spacing: 12) {
            Text(title).font(.caption).foregroundStyle(Theme.secondary).frame(minWidth: 52, alignment: .leading).accessibilityHidden(true)
            CalmSlider(title: "Tune \(title.lowercased())", value: value, range: range, spoken: spoken, commit: commit)
        }
    }
}
