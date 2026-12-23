import SwiftUI
import VoxCore

/// Level, place, mute and solo for the lead and every voice.
struct VoiceStrips: View {
    let style: Style
    let strips: [Strip]
    /// The new strips, and whether the finger has let go.
    let change: ([Strip], Bool) -> Void

    var body: some View {
        VStack(spacing: 12) {
            ForEach(Array(strips.enumerated()), id: \.offset) { i, strip in
                let voice = i > 0 && i <= style.voices.count ? style.voices[i - 1] : nil
                VoiceStrip(name: voice?.name ?? "You", symbol: voice?.symbol ?? "person.fill", color: i == 0 ? Theme.lead : Theme.voice(i - 1),
                           usual: voice?.strip ?? .lead, strip: strip) { new, isDone in
                    var all = strips
                    all[i] = new
                    change(all, isDone)
                }
            }
        }
    }
}

struct VoiceStrip: View {
    let name: String
    let symbol: String
    let color: Color
    let usual: Strip
    let strip: Strip
    let change: (Strip, Bool) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            FlowLayout(spacing: 8) {
                Label { Text(name).foregroundStyle(Theme.ink) } icon: { Image(systemName: symbol).foregroundStyle(color) }
                    .font(.headline)
                    .frame(minWidth: 96, minHeight: 44, alignment: .leading)
                toggle("Mute", strip.isMuted) { $0.isMuted.toggle() }
                toggle("Solo", strip.isSoloed) { $0.isSoloed.toggle() }
            }
            slider("Level", "speaker.wave.2", \.level, 0...Strip.loudest, spoken: percent(strip.level))
            slider("Place", "arrow.left.and.right", \.pan, -1...1, spoken: place)
        }
        .padding(12)
        .background(Theme.raised, in: RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous))
        .accessibilityElement(children: .contain)
        .accessibilityLabel(name)
    }

    private func toggle(_ title: String, _ isOn: Bool, _ flip: @escaping (inout Strip) -> Void) -> some View {
        Button {
            var new = strip
            flip(&new)
            change(new, true)
        } label: {
            Text(title)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(isOn ? Color.white : Theme.indigo)
                .padding(.horizontal, 12)
                .frame(minWidth: 64, minHeight: 44)
                .background(isOn ? Theme.button : Theme.surface, in: RoundedRectangle(cornerRadius: Theme.controlRadius, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(title) \(name)")
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }

    private func slider(_ title: String, _ symbol: String, _ field: WritableKeyPath<Strip, Double>, _ range: ClosedRange<Double>, spoken: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: symbol).font(.footnote).foregroundStyle(Theme.secondary).frame(width: 24).accessibilityHidden(true)
            Slider(value: Binding { strip[keyPath: field] } set: { set(field, $0, false) }, in: range) { isMoving in
                if !isMoving { change(strip, true) }
            }
            .tint(color)
            // Twice on the slider brings back the balance of the style.
            .simultaneousGesture(TapGesture(count: 2).onEnded { set(field, usual[keyPath: field], true) })
            .accessibilityLabel("\(title) of \(name)")
            .accessibilityValue(spoken)
            Text(spoken).font(.caption.monospacedDigit()).foregroundStyle(Theme.secondary).frame(minWidth: 52, alignment: .trailing).accessibilityHidden(true)
        }
        .frame(minHeight: 44)
    }

    private func set(_ field: WritableKeyPath<Strip, Double>, _ value: Double, _ isDone: Bool) {
        var new = strip
        new[keyPath: field] = value
        change(new, isDone)
    }

    private func percent(_ v: Double) -> String { v.formatted(.percent.precision(.fractionLength(0))) }

    private var place: String {
        let share = Int((abs(strip.pan) * 100).rounded())
        return share < 3 ? "Middle" : "\(strip.pan < 0 ? "Left" : "Right") \(share)"
    }
}
