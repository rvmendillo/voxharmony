import SwiftUI
import VoxCore

/// The words of a song. First as text, then with a tap for each line while the song plays.
struct LyricsEditor: View {
    let song: KaraokeSong
    let songs: SongLibrary
    @Environment(\.dismiss) private var dismiss
    @State private var text = ""
    @State private var words = Lyrics(lines: [])
    @State private var isTapping = false
    /// The lines that were tapped, in this order.
    @State private var tapped: [Int] = []
    @State private var player = TakePlayer()
    @State private var isSilent = false

    var body: some View {
        NavigationStack {
            Group { if isTapping { tapping } else { writing } }
                .padding(16)
                .frame(maxWidth: 640, maxHeight: .infinity)
                .frame(maxWidth: .infinity)
                .background(Theme.surface)
                .navigationTitle("Lyrics")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Save") {
                            let words = isTapping ? words : current
                            songs.change(song.id) { $0.lyrics = words.isEmpty ? nil : words }
                            dismiss()
                        }
                        .accessibilityIdentifier("save-lyrics")
                    }
                }
        }
        .interactiveDismissDisabled()
        .onAppear { words = song.lyrics ?? Lyrics(lines: []); text = words.plainText }
        .task { if let sound = await songs.sound(of: song) { player.load(SongSound(sound), MixControls([.lead])) } else { isSilent = true } }
        .onDisappear { player.pause() }
    }

    private var current: Lyrics { words.rewritten(as: text) }

    private var writing: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("One line for each line that is sung.").font(.callout).foregroundStyle(Theme.secondary)
            TextEditor(text: $text)
                .font(.body)
                .scrollContentBackground(.hidden)
                .padding(8)
                .background(Theme.raised, in: RoundedRectangle(cornerRadius: Theme.controlRadius, style: .continuous))
                .accessibilityLabel("Lyrics")
                .accessibilityIdentifier("lyrics-text")
            Button { words = current; isTapping = true } label: { Label(current.isTimed ? "Change the times" : "Set the times", systemImage: "hand.tap") }
                .buttonStyle(MainButtonStyle())
                .disabled(current.isEmpty)
                .accessibilityIdentifier("set-times")
        }
    }

    private var tapping: some View {
        VStack(spacing: 12) {
            if isSilent { Notice(symbol: "speaker.slash", text: "The song cannot be played, so no line can get its time.") }
            ScrollViewReader { reader in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 8) {
                        ForEach(words.lines.indices, id: \.self) { i in
                            HStack(alignment: .firstTextBaseline) {
                                Text(words.lines[i].text.isEmpty ? "–" : words.lines[i].text).fontWeight(i == words.nextWithoutTime ? .bold : .regular)
                                Spacer()
                                Text(words.lines[i].start.map(Format.clock) ?? "").font(.callout.monospacedDigit()).foregroundStyle(Theme.secondary)
                            }
                            .foregroundStyle(Theme.ink)
                            .padding(10)
                            .background(i == words.nextWithoutTime ? Theme.raised : .clear, in: RoundedRectangle(cornerRadius: Theme.controlRadius, style: .continuous))
                            .accessibilityElement(children: .combine)
                            .id(i)
                        }
                    }
                }
                .onChange(of: words.nextWithoutTime) { _, next in if let next { withAnimation { reader.scrollTo(next, anchor: .center) } } }
            }
            TransportBar(player: player, notes: [], key: nil)
            Button { if let line = words.tap(at: player.heardPosition) { tapped.append(line) } } label: { Label(words.isTimed ? "Every line has its time" : "This line begins now", systemImage: "hand.tap.fill") }
                .buttonStyle(MainButtonStyle())
                .disabled(words.isTimed || !player.isPlaying)
                .accessibilityIdentifier("tap-line")
            HStack(spacing: 12) {
                Button("One line back") {
                    let before = words.untap(tapped.popLast())
                    player.seek(to: max(0, (before ?? 0) - 2))
                }
                .buttonStyle(SecondButtonStyle())
                Button("Start again") { words.clearTimes(); tapped = []; player.seek(to: 0) }.buttonStyle(SecondButtonStyle())
            }
            .disabled(words.lines.allSatisfy { $0.start == nil })
        }
    }
}
