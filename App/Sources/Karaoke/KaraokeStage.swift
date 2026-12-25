import SwiftUI
import VoxCore

/// What the singer sees while singing: the words, the notes to hit, and the own picture when the camera runs.
struct KaraokeStage: View {
    @State private var session: KaraokeSession
    @State private var isReady: Bool
    /// Before this song. The page behind changes it as soon as the song has ended.
    @State private var best: Int?
    let keep: (Take, Int?) -> Void
    let open: (Take) -> Void
    @Environment(\.dismiss) private var dismiss

    init(session: KaraokeSession, best: Int?, keep: @escaping (Take, Int?) -> Void, open: @escaping (Take) -> Void) {
        _session = State(initialValue: session)
        _isReady = State(initialValue: session.camera == nil)
        _best = State(initialValue: best)
        self.keep = keep; self.open = open
    }

    var body: some View {
        if let camera = session.camera, !isReady {
            FramingView(camera: camera) { isReady = true }
        } else {
            ZStack {
                Theme.surface.ignoresSafeArea()
                switch session.phase {
                case .refused: message("mic.slash", "VoxHarmony cannot use the microphone.", "Allow it in Settings to record.")
                case .failed: message("mic.slash", "The song did not start.", "Another app may be using the sound. Close it and try again.")
                case .empty: message("mic.slash", "Nothing was recorded.", "The microphone gave no sound. Try again.")
                case .saving: ProgressView("Keeping your take")
                case .finished(let take, let score, let problems): result(take, score, problems)
                default: singing
                }
            }
            .task { await session.begin() }
            .onChange(of: session.phase) { _, phase in if case .finished(let take, let score, _) = phase { keep(take, score?.isWhole == true ? score?.points : nil) } }
            .interactiveDismissDisabled()
        }
    }

    private var singing: some View {
        VStack(spacing: 12) {
            // Each part looks at the session itself, so that only what has changed is drawn again.
            StageClock(session: session)
            if let guide = session.guide { StageLane(session: session, guide: guide).frame(minHeight: 90, maxHeight: 200) }
            if let camera = session.camera {
                CameraPreview(camera: camera)
                    .clipShape(RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous))
                    .accessibilityLabel("Camera picture")
            }
            if let words = session.song.lyrics, !words.isEmpty { WordsView(words: words, now: session.line).frame(maxHeight: session.camera == nil ? .infinity : 170) } else { Spacer() }
            if !session.hasHeadphones { Notice(symbol: "headphones", text: "Use headphones. Without them the music gets into your recording.") }
            if session.isFilmStopped { Notice(symbol: "video.slash", text: "The camera has stopped. Your voice is still being recorded.") }
            StageLevels(session: session).frame(height: 36).accessibilityHidden(true)
            Button { session.stop() } label: { Label("Stop", systemImage: "stop.fill") }
                .buttonStyle(MainButtonStyle(fill: Theme.stopButton))
                .disabled(session.phase != .singing)
                .accessibilityIdentifier("stop")
        }
        .padding(16)
        .frame(maxWidth: 900)
    }

    private func result(_ take: Take, _ score: KaraokeScore?, _ problems: [Problem]) -> some View {
        VStack(spacing: 16) {
            Image(systemName: "music.mic").font(.largeTitle).foregroundStyle(Theme.indigo).accessibilityHidden(true)
            if let score {
                Text("\(score.points) points").font(.system(.largeTitle, design: .rounded).bold()).foregroundStyle(Theme.ink).accessibilityIdentifier("result-points")
                Text(!score.isWhole ? "For the part that you sang. A best counts for the whole song." : score.points > best ?? -1 ? "Your best so far." : "Your best is \(best ?? 0).").foregroundStyle(Theme.secondary)
            } else {
                Text("That was “\(take.name)”.").font(.title2.bold()).foregroundStyle(Theme.ink)
            }
            ForEach(problems, id: \.message) { Notice(symbol: "exclamationmark.triangle", text: $0.message) }
            Text("Your take is kept. In the Studio you can tune it, add harmonies\(take.trackList.isEmpty ? "" : ", mix it with the song")\(take.footage == nil ? "" : " and make the video").")
                .foregroundStyle(Theme.secondary)
            Button { open(take) } label: { Label("Open in the Studio", systemImage: "slider.horizontal.3") }.buttonStyle(MainButtonStyle()).accessibilityIdentifier("open-in-studio")
            Button("Back to the song") { dismiss() }.buttonStyle(SecondButtonStyle())
        }
        .multilineTextAlignment(.center)
        .padding(16)
        .frame(maxWidth: 560)
    }

    private func message(_ symbol: String, _ title: String, _ text: String) -> some View {
        VStack(spacing: 16) {
            Image(systemName: symbol).font(.largeTitle).foregroundStyle(Theme.indigo).accessibilityHidden(true)
            Text(title).font(.title2.bold()).foregroundStyle(Theme.ink)
            Text(text).foregroundStyle(Theme.secondary)
            Button("Close") { dismiss() }.buttonStyle(SecondButtonStyle())
        }
        .multilineTextAlignment(.center)
        .padding(16)
        .frame(maxWidth: 560)
    }
}

private struct StageClock: View {
    let session: KaraokeSession
    var body: some View {
        HStack {
            Text(session.time < 0 ? "Get ready" : Format.clock(session.time)).monospacedDigit().accessibilityIdentifier("karaoke-time")
            Spacer()
            if let points = session.points { Text("\(points) points").monospacedDigit().accessibilityIdentifier("points") }
        }
        .font(.headline)
        .foregroundStyle(Theme.ink)
    }
}

private struct StageLane: View {
    let session: KaraokeSession
    let guide: PitchGuide
    var body: some View { PitchLane(guide: guide, heard: session.heard, time: session.time) }
}

private struct StageLevels: View {
    let session: KaraokeSession
    var body: some View { LevelHistory(levels: session.levels) }
}

/// The lines of the song. The one that is sung stands out by size and weight, not only by its colour.
struct WordsView: View {
    let words: Lyrics
    let now: Int?

    var body: some View {
        ScrollViewReader { reader in
            ScrollView {
                VStack(spacing: 14) {
                    ForEach(words.lines.indices, id: \.self) { i in
                        Text(words.lines[i].text.isEmpty ? "♪" : words.lines[i].text)
                            .font(i == now ? .title.bold() : .title3)
                            .foregroundStyle(i == now ? Theme.indigo : Theme.secondary)
                            .multilineTextAlignment(.center)
                            .frame(maxWidth: .infinity)
                            .accessibilityAddTraits(i == now ? .isSelected : [])
                            .id(i)
                    }
                }
                .padding(.vertical, 20)
            }
            .onChange(of: now) { _, now in if let now { withAnimation(.easeOut(duration: 0.25)) { reader.scrollTo(now, anchor: .center) } } }
        }
        .accessibilityIdentifier("words")
    }
}

/// The notes to sing come from the right. The own voice is drawn where it is, moved by octaves next to the note.
struct PitchLane: View {
    let guide: PitchGuide
    let heard: [HeardPitch]
    let time: Double

    var body: some View {
        Canvas { context, size in
            let before = 1.5, span = 6.0, notes = guide.notes, low = Double(notes.map(\.midi).min() ?? 60) - 3, high = Double(notes.map(\.midi).max() ?? 72) + 3
            let row = size.height / (high - low)
            func x(_ t: Double) -> CGFloat { size.width * (t - time + before) / span }
            func y(_ midi: Double) -> CGFloat { size.height - (midi - low) * row }
            for note in notes where note.end > time - before && note.start < time - before + span {
                let bar = CGRect(x: x(note.start), y: y(Double(note.midi) + 0.5), width: max(3, x(note.end) - x(note.start) - 2), height: max(6, row))
                let isNow = note.start <= time && time < note.end
                context.fill(Path(roundedRect: bar, cornerRadius: min(6, bar.height / 2)), with: .color(isNow ? Theme.indigo : Theme.indigo.opacity(0.4)))
            }
            for one in heard.suffix(60) where one.time > time - before {
                guard let midi = one.midi else { continue }
                // Beside the note that is due, whatever octave the singer has.
                let target = notes.last { $0.start <= one.time + 0.1 }?.midi ?? notes.first?.midi ?? 60, shown = Double(target) + KaraokeScore.distance(midi, target)
                let spot = CGRect(x: x(one.time) - 4, y: y(min(high, max(low, shown))) - 4, width: 8, height: 8)
                context.fill(Path(ellipseIn: spot), with: .color(Theme.voices[0]))
            }
            context.fill(Path(CGRect(x: x(time) - 1, y: 0, width: 2, height: size.height)), with: .color(Theme.ink.opacity(0.5)))
        }
        .background(Theme.raised, in: RoundedRectangle(cornerRadius: Theme.controlRadius, style: .continuous))
        .accessibilityElement()
        .accessibilityLabel("Pitch guide")
        .accessibilityValue(guide.note(at: time).map { "Sing \(PitchClass.fullName($0.midi, in: nil))" } ?? "Rest")
        .accessibilityIdentifier("pitch-lane")
    }
}
