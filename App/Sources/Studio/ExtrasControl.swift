import SwiftUI
import VoxCore

/// What can join every style: an improvised voice and a beat made with the mouth.
struct ExtrasControl: View {
    let take: Take
    /// False when the singing is free, so that a beatbox can only follow a guess.
    let hasBeat: Bool
    let player: TakePlayer
    let setTempo: () -> Void
    @Environment(TakeLibrary.self) private var library

    private var pattern: Beatbox.Pattern? { Beatbox.all.first { $0.id == take.beatbox } }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 8) {
                Toggle(isOn: Binding(get: { take.adLibSeed != nil }, set: setAdLib)) {
                    label("Ad-lib", "scribble.variable", "Runs under your long notes")
                }
                .accessibilityIdentifier("ad-lib")
                if take.adLibSeed != nil {
                    Button { change { $0.rollAdLib() } } label: { Label("Re-roll", systemImage: "dice") }
                        .buttonStyle(SecondButtonStyle())
                        .accessibilityHint("Sings another line")
                        .accessibilityIdentifier("re-roll")
                }
            }
            Divider()
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    label("Beatbox", "mouth.fill", pattern?.hint ?? "A beat made with the mouth")
                    Spacer()
                    Menu {
                        Picker("Beatbox", selection: Binding { take.beatbox } set: { id in change { $0.beatbox = id } }) {
                            Text("Off").tag(String?.none)
                            ForEach(Beatbox.all) { Text($0.name).tag(String?.some($0.id)) }
                        }
                    } label: {
                        HStack(spacing: 4) {
                            Text(pattern?.name ?? "Off")
                            Image(systemName: "chevron.up.chevron.down").font(.caption)
                        }
                        .frame(minHeight: 44)
                    }
                    .accessibilityLabel("Beatbox")
                    .accessibilityValue(pattern?.name ?? "Off")
                    .accessibilityIdentifier("beatbox")
                }
                if pattern != nil, !hasBeat {
                    Text("You sing freely, so this beat is a guess. Set a tempo if it does not fit.").font(.caption).foregroundStyle(Theme.secondary)
                    Button("Set a tempo", action: setTempo).buttonStyle(SecondButtonStyle())
                }
            }
        }
        .padding(12)
        .background(Theme.raised, in: RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous))
    }

    private func label(_ name: String, _ symbol: String, _ hint: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: symbol).foregroundStyle(Theme.indigo).frame(width: 28).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(name).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.ink)
                Text(hint).font(.caption).foregroundStyle(Theme.secondary)
            }
        }
    }

    private func setAdLib(_ isOn: Bool) { change { if isOn { $0.rollAdLib() } else { $0.adLibSeed = nil } } }

    /// The music starts, so that the singer hears the change as soon as it is made.
    private func change(_ edit: (inout Take) -> Void) {
        library.change(take.id, edit)
        player.play()
    }
}
