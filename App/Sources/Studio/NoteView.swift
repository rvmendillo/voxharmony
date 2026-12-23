import SwiftUI
import VoxCore

/// The sung notes against time, with the waveform, the pitch and the beats. Tap to move the playhead, drag to scroll,
/// pinch to zoom.
struct NoteView: View {
    let player: TakePlayer
    let waveform: Waveform
    let analysis: Analysis?
    let key: Key?
    let beats: BeatGrid?
    /// The harmony voices that can be heard, with their notes.
    let style: Style
    let voices: [[PlannedNote]]
    let leadLine: TuneLine
    let chords: [ChordRun]
    let chooseChord: (Double) -> Void
    @Binding var window: TimeWindow

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isFollowing = true
    @State private var dragged = 0.0
    @State private var pinched = 1.0
    /// Goes back by itself, also when the system takes the touch away and no gesture ends.
    @GestureState private var isTouched = false

    private var notes: [SungNote] { analysis?.notes ?? [] }

    var body: some View {
        GeometryReader { area in
            VStack(spacing: 0) {
                if !chords.isEmpty { ChordLane(runs: chords, key: key, window: window, choose: chooseChord) }
                NoteCanvas(window: window, waveform: waveform, notes: notes, syllables: key.map { Solfege.syllables(notes, in: $0) } ?? [],
                           voices: voices, symbols: style.voices.map(\.symbol), trace: analysis?.trace, leadLine: leadLine, tuning: analysis?.tuning ?? 0,
                           beats: beats, doClass: key?.doClass, position: player.position)
                    .contentShape(Rectangle())
                    .onTapGesture { place in
                        isFollowing = true
                        player.seek(to: window.time(place.x))
                    }
                    .accessibilityElement()
                    .accessibilityLabel("Notes")
                    .accessibilityValue(spokenNote)
                    .accessibilityHint(notes.isEmpty ? "" : "Swipe up or down to move note by note.")
                    .accessibilityAdjustableAction(step)
                    .accessibilityIdentifier("notes")
            }
            .gesture(scroll.simultaneously(with: zoom))
            .onChange(of: isTouched) { _, isTouched in if !isTouched { dragged = 0; pinched = 1 } }
            .onChange(of: area.size.width, initial: true) { _, width in window.fit(width: width, duration: waveform.duration) }
        }
        .background(Theme.raised)
        .clipShape(RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous))
        .onChange(of: player.position) { _, now in
            if player.isPlaying { if isFollowing { window.follow(now, byPage: reduceMotion) } } else { window.show(now) }
        }
        .onChange(of: player.isPlaying) { _, isPlaying in if isPlaying { isFollowing = true } }
    }

    private var scroll: some Gesture {
        DragGesture(minimumDistance: 8)
            .updating($isTouched) { _, isTouched, _ in isTouched = true }
            .onChanged { drag in
                isFollowing = false
                window.scroll(byPoints: dragged - drag.translation.width)
                dragged = drag.translation.width
            }
            .onEnded { drag in
                let rest = drag.translation.width - drag.predictedEndTranslation.width
                if reduceMotion { return }
                withAnimation(.easeOut(duration: 0.45)) { window.scroll(byPoints: rest) }
            }
    }

    private var zoom: some Gesture {
        MagnifyGesture()
            .updating($isTouched) { _, isTouched, _ in isTouched = true }
            .onChanged { pinch in
                window.zoom(by: pinch.magnification / pinched, around: pinch.startLocation.x)
                pinched = pinch.magnification
            }
    }

    // MARK: VoiceOver

    /// "mi, E4, 0.6 seconds"
    private var spokenNote: String {
        guard !notes.isEmpty else { return "\(Format.spoken(player.position)) of \(Format.spoken(waveform.duration))" }
        guard let i = notes.index(atOrAfter: player.position + 0.001) else { return "After the last note" }
        let length = notes[i].duration.formatted(.number.precision(.fractionLength(1)))
        let syllable = key.map { Solfege.syllables(notes, in: $0)[i] + ", " } ?? ""
        return "\(syllable)\(PitchClass.fullName(notes[i].midi, in: key)), \(length) seconds"
    }

    private func step(_ direction: AccessibilityAdjustmentDirection) {
        guard !notes.isEmpty else { return player.seek(to: player.position + (direction == .increment ? 2 : -2)) }
        let now = notes.index(atOrAfter: player.position + 0.001) ?? notes.count
        let next = direction == .increment ? (player.position + 0.001 < notes[min(now, notes.count - 1)].start ? now : now + 1) : now - 1
        guard notes.indices.contains(next) else { return }
        player.seek(to: notes[next].start)
    }
}

/// Draws only what is in the window.
private struct NoteCanvas: View, Animatable {
    var window: TimeWindow
    let waveform: Waveform
    let notes: [SungNote]
    let syllables: [String]
    let voices: [[PlannedNote]]
    let symbols: [String]
    let trace: PitchTrace?
    let leadLine: TuneLine
    let tuning: Double
    let beats: BeatGrid?
    let doClass: Int?
    let position: Double

    var animatableData: AnimatablePair<Double, Double> {
        get { AnimatablePair(window.start, window.scale) }
        set { window.start = newValue.first; window.scale = newValue.second }
    }

    var body: some View {
        Canvas { context, size in
            guard window.scale > 0 else { return }
            let rows = Rows(notes, voices, height: size.height - (notes.isEmpty ? 0 : 36))
            drawBeats(context, size)
            drawWaveform(context, size, isAlone: notes.isEmpty)
            if !notes.isEmpty {
                drawDo(context, size, rows)
                for i in voices.indices { drawVoice(context, rows, i) }
                drawNotes(context, rows)
                drawTrace(context, rows, isTuned: false)
                if !leadLine.isStill { drawTrace(context, rows, isTuned: true) }
            }
            let x = window.x(position)
            context.fill(Path(CGRect(x: x - 1, y: 0, width: 2, height: size.height)), with: .color(Theme.ink))
        }
        // Names inside the notes stop growing here. The transport shows the note in the full text size.
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
    }

    /// Where a pitch is drawn.
    private struct Rows {
        let top: Double, height: Double
        init(_ notes: [SungNote], _ voices: [[PlannedNote]], height: Double) {
            let all = notes.map(\.midi) + voices.flatMap { $0.map(\.target) }
            let low = Double(all.min() ?? 60) - 1, high = Double(all.max() ?? 72) + 2
            let count = max(13, high - low + 1)
            top = (low + high + count) / 2
            self.height = height / count
        }
        /// Middle of the row.
        func y(_ midi: Double) -> Double { (top - midi) * height }
    }

    private func drawBeats(_ context: GraphicsContext, _ size: CGSize) {
        guard let beats else { return }
        let from = Int(beats.beat(at: window.start).rounded(.down)), to = Int(beats.beat(at: window.end).rounded(.up))
        let beatWidth = window.scale * 60 / max(1, beats.beatsPerMinute)
        for beat in from...max(from, to) {
            let isBar = beats.startsBar(beat)
            guard isBar || beatWidth > 12 else { continue }
            let x = window.x(beats.time(ofBeat: Double(beat)))
            context.fill(Path(CGRect(x: x - 0.5, y: 0, width: 1, height: size.height)), with: .color(Theme.secondary.opacity(isBar ? 0.45 : 0.16)))
        }
    }

    private func drawWaveform(_ context: GraphicsContext, _ size: CGSize, isAlone: Bool) {
        let top = Double(max(0.05, waveform.loudest)), step = 4.0
        let height = isAlone ? size.height - 24 : 28, middle = isAlone ? size.height / 2 : size.height - 18
        var bars = Path()
        for i in 0..<max(1, Int(size.width / step)) {
            let from = window.time(Double(i) * step), to = window.time(Double(i + 1) * step)
            guard from < waveform.duration else { break }
            let bar = max(2, Double(waveform.level(from: from, to: to)) / top * height)
            bars.addRoundedRect(in: CGRect(x: Double(i) * step, y: middle - bar / 2, width: 2.5, height: bar), cornerSize: CGSize(width: 1.25, height: 1.25))
        }
        context.fill(bars, with: .color(Theme.lead.opacity(isAlone ? 0.6 : 0.3)))
    }

    /// A thin line at every do, to read the steps from.
    private func drawDo(_ context: GraphicsContext, _ size: CGSize, _ rows: Rows) {
        guard let doClass else { return }
        for midi in Int(rows.top) - 60..<Int(rows.top) + 1 where PitchClass.of(midi) == doClass {
            let y = rows.y(Double(midi))
            guard y > 0, y < size.height - 36 else { continue }
            context.stroke(Path { $0.move(to: CGPoint(x: 0, y: y)); $0.addLine(to: CGPoint(x: size.width, y: y)) },
                           with: .color(Theme.secondary.opacity(0.35)), style: StrokeStyle(lineWidth: 1, dash: [2, 5]))
        }
    }

    private func drawNotes(_ context: GraphicsContext, _ rows: Rows) {
        let height = min(26, rows.height * 1.5)
        for (i, note) in notes.enumerated() where note.end > window.start && note.start < window.end {
            let left = window.x(note.start), width = max(3, note.duration * window.scale - 1)
            let block = Path(roundedRect: CGRect(x: left, y: rows.y(Double(note.midi)) - height / 2, width: width, height: height), cornerRadius: min(8, height / 2))
            context.fill(block, with: .color(Theme.lead.opacity(0.22)))
            context.stroke(block, with: .color(Theme.lead.opacity(0.7)), lineWidth: 1)
            guard syllables.indices.contains(i), window.scale > 24 else { continue }
            let name = context.resolve(Text(syllables[i]).font(.caption2.weight(.semibold)).foregroundStyle(Theme.ink))
            let size = name.measure(in: CGSize(width: 100, height: 40))
            // Above the note, so that the pitch line does not run through the letters.
            context.draw(name, at: CGPoint(x: left + max(width, size.width) / 2, y: rows.y(Double(note.midi)) - height / 2 - size.height / 2 - 1))
        }
    }

    private func drawVoice(_ context: GraphicsContext, _ rows: Rows, _ voice: Int) {
        let height = min(20, rows.height * 1.2), color = Theme.voice(voice)
        var isFirst = true
        for note in voices[voice] where note.end > window.start && note.start < window.end {
            let left = window.x(note.start), width = max(3, (note.end - note.start) * window.scale - 1), y = rows.y(Double(note.target))
            let block = Path(roundedRect: CGRect(x: left, y: y - height / 2, width: width, height: height), cornerRadius: min(8, height / 2))
            context.fill(block, with: .color(color.opacity(0.28)))
            context.stroke(block, with: .color(color.opacity(0.8)), lineWidth: 1)
            // The first note in view says which voice this is.
            if isFirst, width > 14, symbols.indices.contains(voice) {
                let symbol = context.resolve(Text(Image(systemName: symbols[voice])).font(.system(size: min(11, height * 0.7))).foregroundStyle(color))
                context.draw(symbol, at: CGPoint(x: max(left, 0) + 9, y: y))
                isFirst = false
            }
        }
    }

    /// What was sung, or over it the line that Tune makes of it.
    private func drawTrace(_ context: GraphicsContext, _ rows: Rows, isTuned: Bool) {
        guard let trace else { return }
        let step = max(1, Int(1 / (window.scale * trace.step)))
        let from = max(0, trace.index(at: window.start) - step), to = min(trace.count, trace.index(at: window.end) + step + 1)
        var line = Path(), isDown = false
        for i in stride(from: from, to: to, by: step) {
            guard trace.isVoiced(i) else { isDown = false; continue }
            let time = Double(i) * trace.step, midi = isTuned ? Double(trace.midi[i]) + leadLine.value(at: time) : Double(trace.midi[i]) - tuning / 100
            let point = CGPoint(x: window.x(time), y: rows.y(midi))
            if isDown { line.addLine(to: point) } else { line.move(to: point) }
            isDown = true
        }
        let isUnder = !isTuned && !leadLine.isStill
        context.stroke(line, with: .color(isTuned ? Theme.ink : Theme.lead.opacity(isUnder ? 0.5 : 1)), style: StrokeStyle(lineWidth: isUnder ? 1.5 : 2, lineCap: .round, lineJoin: .round))
    }
}
