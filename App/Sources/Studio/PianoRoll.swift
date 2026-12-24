import SwiftUI
import VoxCore

/// A note in the piano roll, whatever it belongs to.
struct RollNote: Identifiable, Equatable {
    var id: String
    var start: Double
    var end: Double
    var midi: Int
}

/// Notes against time, one row for each key. Tap an empty place to add a note, tap a note to choose it, drag it to move it.
/// Every gesture has a button below.
struct PianoRoll: View {
    let title: String
    let notes: [RollNote]
    /// The sung notes, faint in the background.
    let shadow: [SungNote]
    let key: Key?
    let song: SongFrame
    let player: TakePlayer
    /// False for harmony notes: their times come from the singer.
    let canChangeTime: Bool
    var add: (Int, Double) -> Void = { _, _ in }
    /// The note, its new pitch, and its new start and end in seconds.
    let move: (RollNote, Int, Double, Double) -> Void
    var remove: (RollNote) -> Void = { _ in }
    /// Gives a harmony note back to the app.
    var reset: ((RollNote) -> Void)?
    @Environment(\.dismiss) private var dismiss
    @State private var window = TimeWindow()
    @State private var top = 79
    @State private var chosen: String?
    @State private var hasSettled = false
    @GestureState private var dragged: CGSize?
    @GestureState private var origin: (start: Double, top: Int)?
    @State private var isMoving = false

    private static let keyWidth: CGFloat = 40, rowHeight: CGFloat = 20
    private var choice: RollNote? { notes.first { $0.id == chosen } }

    var body: some View {
        NavigationStack {
            VStack(spacing: 12) {
                GeometryReader { area in
                    let rows = max(8, Int(area.size.height / PianoRoll.rowHeight))
                    Canvas { context, size in draw(context, size, rows) }
                        .contentShape(Rectangle())
                        .onTapGesture { place in tap(place) }
                        .gesture(drag)
                        .onAppear { settle(area.size, rows) }
                        .onChange(of: area.size) { _, size in window.fit(width: size.width - PianoRoll.keyWidth, duration: max(1, song.length)) }
                }
                .background(Theme.raised)
                .clipShape(RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous))
                .accessibilityElement()
                .accessibilityLabel(title)
                .accessibilityValue(choice.map(spoken) ?? "\(notes.count) notes")
                .accessibilityHint("Swipe up or down to go from note to note.")
                .accessibilityAdjustableAction { way in step(way == .increment ? 1 : -1) }
                .accessibilityIdentifier("piano-roll")
                buttons
            }
            .padding(16)
            .background(Theme.surface)
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button { player.isPlaying ? player.pause() : player.play() } label: {
                        Label(player.isPlaying ? "Pause" : "Play", systemImage: player.isPlaying ? "pause.fill" : "play.fill")
                    }
                }
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
            .onChange(of: player.position) { _, now in if player.isPlaying { window.follow(now) } }
        }
    }

    private func spoken(_ note: RollNote) -> String { "\(PitchClass.fullName(note.midi, in: key)) at \(Format.spoken(note.start))" }

    private var buttons: some View {
        FlowLayout(spacing: 8) {
            button("Previous", "chevron.left", !notes.isEmpty) { step(-1) }
            button("Next", "chevron.right", !notes.isEmpty) { step(1) }
            button("Up", "arrow.up", choice != nil) { change(1, 0, 0) }
            button("Down", "arrow.down", choice != nil) { change(-1, 0, 0) }
            if canChangeTime {
                button("Earlier", "arrow.left", choice != nil) { change(0, -0.25, 0) }
                button("Later", "arrow.right", choice != nil) { change(0, 0.25, 0) }
                button("Longer", "plus", choice != nil) { change(0, 0, 0.25) }
                button("Shorter", "minus", choice != nil) { change(0, 0, -0.25) }
                button("Add at playhead", "plus.circle", true) { add(choice?.midi ?? 60, player.position) }
                button("Remove", "trash", choice != nil) { if let choice { remove(choice); chosen = nil } }
            }
            if let reset { button("As planned", "arrow.uturn.backward", choice != nil) { if let choice { reset(choice) } } }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func button(_ name: String, _ symbol: String, _ isPossible: Bool, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(name, systemImage: symbol).font(.subheadline.weight(.semibold)).padding(.horizontal, 12).frame(minHeight: 44)
                .background(Theme.raised, in: RoundedRectangle(cornerRadius: Theme.controlRadius, style: .continuous))
        }
        .buttonStyle(.plain)
        .foregroundStyle(Theme.indigo)
        .opacity(isPossible ? 1 : 0.45)
        .disabled(!isPossible)
        .accessibilityIdentifier("roll-\(name)")
    }

    // MARK: Changes

    private func step(_ by: Int) {
        let sorted = notes.sorted { ($0.start, $0.midi) < ($1.start, $1.midi) }
        guard !sorted.isEmpty else { return }
        let next: Int
        if let i = sorted.firstIndex(where: { $0.id == chosen }) { next = min(sorted.count - 1, max(0, i + by)) } else { next = sorted.firstIndex { $0.end > player.position } ?? 0 }
        chosen = sorted[next].id
        player.seek(to: sorted[next].start)
        window.show(sorted[next].start)
        show(sorted[next].midi)
    }

    private func show(_ midi: Int) { if midi > top - 1 || midi < top - 12 { top = min(108, midi + 6) } }

    /// `later` and `longer` are in beats.
    private func change(_ up: Int, _ later: Double, _ longer: Double) {
        guard let note = choice else { return }
        let start = song.beat(at: note.start), end = song.beat(at: note.end), from = max(0, start + later)
        let to = max(from + 0.25, end + (from - start) + longer)
        show(note.midi + up)
        if later == 0, longer == 0 { move(note, note.midi + up, note.start, note.end) } else { move(note, note.midi + up, song.time(ofBeat: from), song.time(ofBeat: to)) }
    }

    private func settle(_ size: CGSize, _ rows: Int) {
        window.fit(width: size.width - PianoRoll.keyWidth, duration: max(1, song.length))
        window.show(player.position)
        guard !hasSettled else { return }
        hasSettled = true
        let all = notes.map(\.midi) + shadow.map(\.midi)
        if let low = all.min(), let high = all.max() { top = min(108, (low + high + rows) / 2) }
    }

    // MARK: Touch

    private func midi(_ y: Double) -> Int { top - Int((y / PianoRoll.rowHeight).rounded(.down)) }
    private func time(_ x: Double) -> Double { window.time(x - PianoRoll.keyWidth) }

    private func note(at place: CGPoint) -> RollNote? {
        let slack = 8 / max(1, window.scale)
        return notes.filter { abs($0.midi - midi(place.y)) <= 1 && time(place.x) > $0.start - slack && time(place.x) < $0.end + slack }.min { abs($0.midi - midi(place.y)) < abs($1.midi - midi(place.y)) }
    }

    private func tap(_ place: CGPoint) {
        guard place.x > PianoRoll.keyWidth else { return }
        if let hit = note(at: place) { chosen = hit.id == chosen ? nil : hit.id; player.seek(to: hit.start); return }
        if chosen != nil { chosen = nil; return }
        guard canChangeTime else { player.seek(to: time(place.x)); return }
        // On the quarter of a beat that was tapped.
        let beat = max(0, (song.beat(at: time(place.x)) * 4).rounded(.down) / 4)
        add(midi(place.y), song.time(ofBeat: beat))
    }

    /// A chosen note moves with the finger. Everywhere else the finger moves the view.
    private var drag: some Gesture {
        DragGesture(minimumDistance: 8)
            .updating($origin) { [start = window.start, top] _, kept, _ in if kept == nil { kept = (start, top) } }
            .updating($dragged) { [chosen] drag, moved, _ in if chosen != nil { moved = drag.translation } }
            .onChanged { drag in
                if !isMoving { isMoving = note(at: drag.startLocation)?.id == chosen && chosen != nil }
                guard !isMoving, let origin else { return }
                window.scroll(byPoints: (origin.start - window.start) * window.scale - drag.translation.width)
                top = min(120, max(24, origin.top + Int((drag.translation.height / PianoRoll.rowHeight).rounded())))
            }
            .onEnded { drag in
                defer { isMoving = false }
                guard isMoving, let note = choice else { return }
                let new = moved(note, drag.translation)
                move(note, new.midi, new.start, new.end)
            }
    }

    private func moved(_ note: RollNote, _ by: CGSize) -> RollNote {
        var out = note
        out.midi -= Int((by.height / PianoRoll.rowHeight).rounded())
        guard canChangeTime else { return out }
        let start = song.beat(at: note.start), length = song.beat(at: note.end) - start
        let beat = max(0, (song.beat(at: note.start + by.width / max(1, window.scale)) * 4).rounded() / 4)
        out.start = song.time(ofBeat: beat); out.end = song.time(ofBeat: beat + length)
        return out
    }

    // MARK: Drawing

    private func draw(_ context: GraphicsContext, _ size: CGSize, _ rows: Int) {
        let left = PianoRoll.keyWidth, height = PianoRoll.rowHeight
        for row in 0...rows {
            let midi = top - row, y = Double(row) * height, isBlack = [1, 3, 6, 8, 10].contains(PitchClass.of(midi))
            // Notes of the key are tinted.
            if key?.contains(midi) == true { context.fill(Path(CGRect(x: left, y: y, width: size.width, height: height)), with: .color(Theme.indigo.opacity(PitchClass.of(midi) == key?.doClass ? 0.16 : 0.07))) }
            context.fill(Path(CGRect(x: 0, y: y, width: left - 2, height: height - 1)), with: .color(isBlack ? Theme.ink.opacity(0.8) : Color.white))
            if PitchClass.of(midi) == 0 { context.draw(Text(PitchClass.fullName(midi)).font(.system(size: 10, weight: .semibold)).foregroundStyle(Color.black), at: CGPoint(x: left / 2, y: y + height / 2)) }
        }
        var area = context
        area.clip(to: Path(CGRect(x: left, y: 0, width: size.width - left, height: size.height)))
        let from = Int(song.beat(at: window.start).rounded(.down)), to = Int(song.beat(at: window.end).rounded(.up))
        for beat in from...max(from, to) {
            let isBar = PitchClass.wrap(beat, max(1, song.beats.beatsPerBar)) == 0
            area.fill(Path(CGRect(x: left + window.x(song.time(ofBeat: Double(beat))), y: 0, width: 1, height: size.height)), with: .color(Theme.secondary.opacity(isBar ? 0.5 : 0.2)))
        }
        func block(_ start: Double, _ end: Double, _ midi: Int) -> Path {
            Path(roundedRect: CGRect(x: left + window.x(start), y: Double(top - midi) * height + 1, width: max(4, (end - start) * window.scale - 1), height: height - 2), cornerRadius: 5)
        }
        for sung in shadow where sung.end > window.start && sung.start < window.end { area.stroke(block(sung.start, sung.end, sung.midi), with: .color(Theme.lead.opacity(0.6)), lineWidth: 1) }
        for note in notes where note.end > window.start - 2 && note.start < window.end + 2 {
            let isChosen = note.id == chosen, shown = isChosen && isMoving ? dragged.map { moved(note, $0) } ?? note : note, shape = block(shown.start, shown.end, shown.midi)
            area.fill(shape, with: .color(Theme.voice(0).opacity(isChosen ? 1 : 0.7)))
            if isChosen { area.stroke(shape, with: .color(Theme.ink), lineWidth: 2) }
        }
        area.fill(Path(CGRect(x: left + window.x(player.position) - 1, y: 0, width: 2, height: size.height)), with: .color(Theme.ink))
    }
}
