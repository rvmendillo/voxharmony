import SwiftUI
import UniformTypeIdentifiers
import VoxCore

/// The whole song: the lead, its harmonies and every added track against time. Everything that a finger can drag also has a
/// button, for VoiceOver and for exact work.
struct TracksView: View {
    let take: Take
    let model: StudioModel
    let beats: BeatGrid?
    @Binding var window: TimeWindow
    let record: () -> Void
    let film: () -> Void
    @Environment(TakeLibrary.self) private var library
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var clipID: UUID?
    @State private var trackID: UUID?
    @AppStorage("snap") private var isSnapping = true
    @State private var isChoosingFile = false
    @State private var isChoosingMIDI = false
    @State private var roll: Track?
    @State private var isFollowing = true
    @State private var naming: Track?
    @State private var newName = ""

    /// Left edge of the window when the finger went down.
    @GestureState private var dragStart: Double?

    static let headWidth: CGFloat = 104
    static let rowHeight: CGFloat = 56

    private var player: TakePlayer { model.player }
    private var snap: BeatGrid? { isSnapping ? beats : nil }
    private var clip: Clip? { clipID.flatMap(take.clip) }
    private var track: Track? { trackID.flatMap { id in take.trackList.first { $0.id == id } } }
    private var others: [Track] { take.trackList.filter { $0.id != take.leadTrack } }

    var body: some View {
        VStack(spacing: 12) {
            tools
            timeline
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    if let clip { ClipControl(clip: clip, window: window, player: player, snap: snap, recording: model.tracks.length(of: clip.file), select: { clipID = $0 }, change: change) }
                    if let track {
                        if track.isPlayed { partControl(track) }
                        trackControl(track)
                    }
                    if take.trackList.isEmpty {
                        Text("Sing a second part over your music, or add a sound from a file. Every part gets a track of its own.")
                            .font(.callout).foregroundStyle(Theme.secondary)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        // Two importers on one view would hide each other.
        .background {
            Color.clear.fileImporter(isPresented: $isChoosingMIDI, allowedContentTypes: [.midi]) { result in
                if case .success(let url) = result { library.addMIDI(from: url, to: take.id) }
            }
        }
        .sheet(item: $roll) { opened in
            if let now = take.trackList.first(where: { $0.id == opened.id }) { InstrumentRoll(track: now, take: take, model: model) }
        }
        .fileImporter(isPresented: $isChoosingFile, allowedContentTypes: [.audio, .movie]) { result in
            if case .success(let url) = result { Task { await library.addTrack(from: url, to: take.id, at: player.position) } }
        }
        .alert("Rename track", isPresented: Binding { naming != nil } set: { if !$0 { naming = nil } }, presenting: naming) { track in
            TextField("Name", text: $newName)
            Button("Save") {
                let name = newName.trimmingCharacters(in: .whitespacesAndNewlines)
                if !name.isEmpty { change(true) { $0.edit(track.id) { $0.name = name } } }
            }
            Button("Cancel", role: .cancel) {}
        }
        .onChange(of: player.position) { _, now in
            if player.isPlaying { if isFollowing { window.follow(now, byPage: reduceMotion) } } else { window.show(now) }
        }
        .onChange(of: player.isPlaying) { _, isPlaying in if isPlaying { isFollowing = true } }
    }

    private func change(_ isDone: Bool, _ edit: (inout Take) -> Void) { library.change(take.id, isDone: isDone, edit) }

    // MARK: Tools

    private var tools: some View {
        FlowLayout(spacing: 8) {
            Menu {
                Button("Record", systemImage: "mic.fill") {
                    if take.trackList.count < Track.most { record() } else { library.problem = .tooManyTracks }
                }
                // The music under a recording has to be the song as it is now.
                .disabled(model.tracks.isWorking)
                Button("Film a part", systemImage: "video.fill") {
                    if take.trackList.count < Track.most { film() } else { library.problem = .tooManyTracks }
                }
                .disabled(model.tracks.isWorking)
                Button("Import a sound", systemImage: "square.and.arrow.down") { isChoosingFile = true }
                Divider()
                Button("Beat", systemImage: "square.grid.4x3.fill") { addTrack(Track(name: "Beat", strip: Strip(level: 0.9), drums: DrumPart())) }
                Menu("Instrument", systemImage: "pianokeys") {
                    ForEach(InstrumentPart.usual, id: \.program) { one in
                        Button(one.name) { addTrack(Track(name: one.name, strip: Strip(level: 0.7), part: InstrumentPart(program: one.program))) }
                    }
                }
                Menu("Backing from the chords", systemImage: "guitars") {
                    ForEach(Backing.all) { kind in Button(kind.name) { addTrack(Track(name: kind.name, strip: Strip(level: 0.6), backing: Backing(id: kind.id))) } }
                }
                Button("Import MIDI", systemImage: "music.note.list") { isChoosingMIDI = true }
                Divider()
                Button("Keep harmonies as tracks", systemImage: "square.on.square") { Task { await model.keepVoices(in: library) } }
                    .disabled(model.isSinging || model.soundingStyle.voices.isEmpty)
            } label: { tool("Add", library.isImporting ? "hourglass" : "plus", isOn: false) }
                .accessibilityIdentifier("add-track")
            Button { change(true) { $0.loop = nextLoop } } label: { tool("Loop", "repeat", isOn: take.loop?.isOn == true) }
                .accessibilityAddTraits(take.loop?.isOn == true ? .isSelected : [])
                .accessibilityIdentifier("loop")
            if let loop = take.loop, loop.isOn, let beats {
                let count = loop.barCount(beats)
                Menu {
                    ForEach([1, 2, 4, 8, 16], id: \.self) { bars in
                        Button(bars == 1 ? "1 bar" : "\(bars) bars") { change(true) { $0.loop = LoopRange(bars: bars, at: loop.start, beats: beats) } }
                    }
                } label: { tool(count == 1 ? "1 bar" : "\(count) bars", "arrow.left.and.right", isOn: false) }
                    .accessibilityLabel("Length of the loop")
                    .accessibilityValue(count == 1 ? "1 bar" : "\(count) bars")
                    .accessibilityIdentifier("loop-length")
            }
            Button { isSnapping.toggle() } label: { tool("Snap", "square.grid.3x1.below.line.grid.1x2", isOn: isSnapping && beats != nil) }
                .disabled(beats == nil)
                .accessibilityAddTraits(isSnapping ? .isSelected : [])
            Button { model.isClicking.toggle() } label: { tool("Click", "metronome", isOn: model.isClicking && beats != nil) }
                .disabled(beats == nil)
                .accessibilityAddTraits(model.isClicking ? .isSelected : [])
                .accessibilityIdentifier("metronome")
        }
        .buttonStyle(.plain)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func addTrack(_ track: Track) {
        guard take.trackList.count < Track.most else { library.problem = .tooManyTracks; return }
        change(true) { $0.addTrack(track) }
        (clipID, trackID) = (nil, track.id)
        player.play()
    }

    /// The editor for what the app plays on this track.
    @ViewBuilder
    private func partControl(_ track: Track) -> some View {
        if let drums = track.drums {
            BeatEditor(drums: drums, song: model.frame(take), player: player) { isDone, edit in
                change(isDone) { $0.edit(track.id) { track in if var drums = track.drums { edit(&drums); track.drums = drums } } }
            }
        } else if let part = track.part {
            VStack(alignment: .leading, spacing: 8) {
                if !part.isDrums {
                    Picker("Instrument", selection: Binding { part.program } set: { new in change(true) { $0.edit(track.id) { $0.part?.program = new } } }) {
                        ForEach(InstrumentPart.usual, id: \.program) { Text($0.name).tag($0.program) }
                        if !InstrumentPart.usual.contains(where: { $0.program == part.program }) { Text(InstrumentPart.name(part.program)).tag(part.program) }
                    }
                    .pickerStyle(.menu)
                }
                Button { roll = track } label: { Label("Piano roll", systemImage: "pianokeys") }.buttonStyle(SecondButtonStyle()).accessibilityIdentifier("open-roll")
            }
        } else if let backing = track.backing {
            VStack(alignment: .leading, spacing: 8) {
                if model.chords.chords(take.chordChoice).isEmpty { Notice(symbol: "pianokeys", text: "This song has no chords yet, so the backing is silent.") }
                LazyVGrid(columns: ChoiceCard.columns, spacing: 12) {
                    ForEach(Backing.all) { kind in
                        ChoiceCard(symbol: "guitars", name: kind.name, hint: kind.hint, isSelected: kind.id == backing.id, isBusy: model.tracks.isWorking) {
                            change(true) { $0.edit(track.id) { $0.backing = Backing(id: kind.id); $0.name = kind.name } }
                            player.play()
                        }
                    }
                }
            }
        }
    }

    private func tool(_ name: String, _ symbol: String, isOn: Bool) -> some View {
        Label(name, systemImage: symbol)
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(isOn ? Color.white : Theme.indigo)
            .padding(.horizontal, 12)
            .frame(minHeight: 44)
            .background(isOn ? Theme.button : Theme.raised, in: RoundedRectangle(cornerRadius: Theme.controlRadius, style: .continuous))
    }

    /// Off when it is on. Otherwise four bars around the playhead, or eight seconds of free singing.
    private var nextLoop: LoopRange? {
        if take.loop?.isOn == true { return nil }
        if let beats { return LoopRange(bars: 4, at: player.position, beats: beats) }
        // Not behind the end, where there would be nothing to hear.
        let length = model.songLength, start = min(player.position, max(0, length - 8))
        return LoopRange(start: start, end: min(length, start + 8))
    }

    // MARK: Timeline

    /// The place where the finger went down stays under it.
    private var timeDrag: some Gesture {
        DragGesture(minimumDistance: 10)
            .updating($dragStart) { [start = window.start] _, kept, _ in if kept == nil { kept = start } }
            .onChanged { drag in
                isFollowing = false
                guard let dragStart else { return }
                window.scroll(byPoints: (dragStart - window.start) * window.scale - drag.translation.width)
            }
    }

    private var timeline: some View {
        GeometryReader { area in
            let width = max(1, area.size.width - TracksView.headWidth)
            ScrollView(.vertical) {
                VStack(spacing: 4) {
                    HStack(spacing: 0) {
                        Color.clear.frame(width: TracksView.headWidth, height: 28)
                        ruler(width)
                    }
                    row("You", "person.fill", Theme.lead, isSelected: false, select: nil) {
                        LaneShape(window: window, start: 0, outline: model.waveform, from: 0, length: model.waveform.duration, color: Theme.lead)
                    }
                    if !model.soundingStyle.voices.isEmpty {
                        row("Harmonies", "person.3.fill", Theme.voice(0), isSelected: false, select: nil) {
                            LaneShape(window: window, start: 0, outline: model.waveform, from: 0, length: model.waveform.duration, color: Theme.voice(0))
                        }
                    }
                    ForEach(Array(others.enumerated()), id: \.element.id) { i, track in
                        let color = Theme.voice(i + 1)
                        row(track.name, track.strip.isMuted ? "speaker.slash.fill" : track.drums != nil ? "square.grid.4x3.fill" : track.part != nil ? "pianokeys" : track.backing != nil ? "guitars" : "waveform", color, isSelected: track.id == trackID,
                            select: { trackID = trackID == track.id ? nil : track.id }) {
                            if track.isPlayed { PartLane(track: track, song: model.frame(take), window: window, color: color) }
                            ForEach(track.clips) { clip in
                                ClipView(clip: clip, window: window, outline: model.tracks.outlines[clip.file], recording: model.tracks.length(of: clip.file), color: color,
                                         isSelected: clip.id == clipID, snap: snap, select: { clipID = clipID == clip.id ? nil : clip.id; trackID = track.id }, change: change)
                            }
                        }
                    }
                }
                .overlay(alignment: .topLeading) { playhead }
            }
            .onChange(of: width, initial: true) { _, width in window.fit(width: width, duration: model.songLength) }
            .onChange(of: model.songLength) { _, length in window.fit(width: width, duration: length) }
        }
        .frame(minHeight: 180)
        .clipped()
    }

    private var playhead: some View {
        let x = window.x(player.position)
        return Rectangle().fill(Theme.ink).frame(width: 2)
            .offset(x: TracksView.headWidth + x - 1)
            .opacity(x >= 0 && x <= window.width ? 1 : 0)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }

    private func ruler(_ width: CGFloat) -> some View {
        Canvas { context, size in
            if let loop = take.loop, loop.isOn {
                let from = window.x(loop.start), to = window.x(loop.end)
                context.fill(Path(roundedRect: CGRect(x: from, y: 0, width: max(2, to - from), height: size.height), cornerRadius: 6), with: .color(Theme.indigo.opacity(0.3)))
            }
            // Bars where a beat is known, otherwise seconds.
            var marks: [(Double, String)] = []
            if let beats {
                let first = Int(beats.beat(at: window.start).rounded(.down)), last = Int(beats.beat(at: window.end).rounded(.up))
                let bar = window.scale * 60 / max(1, beats.beatsPerMinute) * Double(beats.beatsPerBar), every = max(1, Int((44 / max(1, bar)).rounded(.up)))
                for beat in first...max(first, last) where beats.startsBar(beat) {
                    let number = (beat - beats.firstBar) / max(1, beats.beatsPerBar)
                    if number % every == 0 { marks.append((beats.time(ofBeat: Double(beat)), "\(number + 1)")) }
                }
            } else {
                let every = max(1, Int((56 / max(0.1, window.scale)).rounded(.up)))
                for second in Int(window.start)...max(Int(window.start), Int(window.end)) where second % every == 0 { marks.append((Double(second), Format.clock(Double(second)))) }
            }
            for (time, name) in marks {
                let x = window.x(time)
                context.fill(Path(CGRect(x: x, y: size.height - 8, width: 1, height: 8)), with: .color(Theme.secondary))
                context.draw(Text(name).font(.caption2).foregroundStyle(Theme.secondary), at: CGPoint(x: x + 3, y: 8), anchor: .leading)
            }
        }
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        .frame(width: width, height: 28)
        .contentShape(Rectangle())
        .onTapGesture { place in isFollowing = true; player.seek(to: window.time(place.x)) }
        .gesture(timeDrag)
        .accessibilityElement()
        .accessibilityLabel("Timeline")
        .accessibilityValue(Format.spoken(player.position))
        .accessibilityAdjustableAction { way in player.seek(to: player.position + (way == .increment ? 2 : -2)) }
        .accessibilityIdentifier("ruler")
    }

    private func row(_ name: String, _ symbol: String, _ color: Color, isSelected: Bool, select: (() -> Void)?, @ViewBuilder lane: () -> some View) -> some View {
        HStack(spacing: 0) {
            Button { select?() } label: {
                VStack(alignment: .leading, spacing: 2) {
                    Image(systemName: symbol).font(.caption).foregroundStyle(color)
                    Text(name).font(.caption.weight(.semibold)).foregroundStyle(Theme.ink).lineLimit(2).minimumScaleFactor(0.7)
                }
                // The rows keep their height, so the name stops growing where two lines no longer fit. VoiceOver reads all of it.
                .dynamicTypeSize(...DynamicTypeSize.xxLarge)
                .padding(.horizontal, 8)
                .frame(width: TracksView.headWidth, height: TracksView.rowHeight, alignment: .leading)
                .background(isSelected ? Theme.indigo.opacity(0.18) : Theme.raised)
            }
            .buttonStyle(.plain)
            // Not disabled, because that would grey out the name.
            .allowsHitTesting(select != nil)
            .accessibilityRemoveTraits(select == nil ? .isButton : [])
            .accessibilityLabel(name)
            .accessibilityHint(select == nil ? "" : "Shows level, place and effect")
            .accessibilityAddTraits(isSelected ? .isSelected : [])
            .accessibilityIdentifier("track-\(name)")
            ZStack(alignment: .topLeading) {
                Theme.raised.opacity(0.5)
                    .contentShape(Rectangle())
                    .onTapGesture { place in clipID = nil; isFollowing = true; player.seek(to: window.time(place.x)) }
                    .gesture(timeDrag)
                lane()
            }
            .frame(maxWidth: .infinity)
            .frame(height: TracksView.rowHeight)
            .clipped()
        }
    }

    // MARK: A track

    private func trackControl(_ track: Track) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            if track.clips.contains(where: { model.tracks.unreadable.contains($0.file) }) {
                Notice(symbol: "waveform.slash", text: "A sound on this track is missing or damaged, so it is silent.")
            }
            VoiceStrip(name: track.name, symbol: "waveform", color: Theme.voice(1), usual: .lead, strip: track.strip) { isDone, edit in
                change(isDone) { $0.edit(track.id) { edit(&$0.strip) } }
            }
            HStack {
                Text("Effect").font(.subheadline.weight(.semibold)).foregroundStyle(Theme.ink)
                Spacer()
                Picker("Effect", selection: Binding { track.effect?.id } set: { id in change(true) { $0.edit(track.id) { $0.effect = id.map { EffectChoice(id: $0) } } } }) {
                    Text("None").tag(String?.none)
                    // The others need the voice to be sung again, which only the lead can.
                    ForEach(EffectPreset.all.filter { !$0.singsAgain }) { Text($0.name).tag(String?.some($0.id)) }
                }
                .accessibilityIdentifier("track-effect")
            }
            if let effect = track.effect {
                Slider(value: Binding { effect.amount } set: { new in change(false) { $0.edit(track.id) { $0.effect?.amount = new } } }, in: 0...1) { isMoving in
                    if !isMoving { change(true) { _ in } }
                }
                .accessibilityLabel("Amount")
                .accessibilityValue(Wording.share(effect.amount))
            }
            FlowLayout(spacing: 8) {
                if !track.isPlayed { Button { library.lead(with: track.id, of: take.id) } label: { tool("Harmonise this", "person.wave.2", isOn: false) }
                    .accessibilityHint("The harmonies are made from this track.")
                    .accessibilityIdentifier("harmonise") }
                Button { newName = track.name; naming = track } label: { tool("Rename", "pencil", isOn: false) }
                Button { change(true) { $0.removeTrack(track.id) }; trackID = nil; clipID = nil } label: { tool("Remove", "trash", isOn: false) }
                    .accessibilityIdentifier("remove-track")
                if take.leadTrack != nil {
                    Button { library.lead(with: nil, of: take.id) } label: { tool("Harmonise the first take", "arrow.uturn.backward", isOn: false) }
                }
            }
            .buttonStyle(.plain)
        }
    }
}

/// The notes of a part as thin lines, or the bars of a beat.
struct PartLane: View {
    let track: Track
    let song: SongFrame
    let window: TimeWindow
    let color: Color

    var body: some View {
        Canvas { context, size in
            if let part = track.part {
                let low = part.notes.map(\.midi).min() ?? 60, high = max(low + 12, part.notes.map(\.midi).max() ?? 72)
                for note in part.notes {
                    let from = window.x(song.time(ofBeat: note.beat)), to = window.x(song.time(ofBeat: note.beat + note.length))
                    guard to > 0, from < size.width else { continue }
                    let y = 4 + (size.height - 12) * Double(high - note.midi) / Double(high - low)
                    context.fill(Path(roundedRect: CGRect(x: from, y: y, width: max(2, to - from - 1), height: 4), cornerRadius: 2), with: .color(color))
                }
                return
            }
            let bar = max(1, song.beats.beatsPerBar)
            for k in 0..<song.barCount {
                let from = window.x(song.time(ofBeat: Double(k * bar))), to = min(window.x(song.length), window.x(song.time(ofBeat: Double((k + 1) * bar))))
                guard to > 0, from < size.width, track.backing != nil || track.drums?.pattern(ofBar: k) != nil else { continue }
                context.fill(Path(roundedRect: CGRect(x: from + 1, y: 6, width: max(2, to - from - 2), height: size.height - 12), cornerRadius: 6), with: .color(color.opacity(0.35)))
                if let p = track.drums?.pattern(ofBar: k), to - from > 16 { context.draw(Text(["A", "B", "C", "D"][p % 4]).font(.caption2.weight(.semibold)).foregroundStyle(Theme.ink), at: CGPoint(x: from + 10, y: size.height / 2)) }
            }
        }
        // The letter has the room of a small letter.
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// The piano roll of an instrument track.
struct InstrumentRoll: View {
    let track: Track
    let take: Take
    let model: StudioModel
    @Environment(TakeLibrary.self) private var library

    var body: some View {
        let song = model.frame(take), part = track.part ?? InstrumentPart(program: 0)
        PianoRoll(title: track.name, notes: part.notes.map { RollNote(id: $0.id.uuidString, start: song.time(ofBeat: $0.beat), end: song.time(ofBeat: $0.beat + $0.length), midi: $0.midi) },
                  shadow: model.analysis?.notes ?? [], key: take.key(model.analysis), song: song, player: model.player, canChangeTime: true,
                  add: { midi, time in edit { $0.add(midi, at: song.beat(at: time)) } },
                  move: { note, midi, start, end in
                      let from = song.beat(at: start), to = song.beat(at: end)
                      edit { part in if let id = UUID(uuidString: note.id) { part.edit(id) { $0.midi = midi; $0.beat = from; $0.length = to - from } } }
                  },
                  remove: { note in edit { part in if let id = UUID(uuidString: note.id) { part.remove(id) } } })
    }

    private func edit(_ change: (inout InstrumentPart) -> Void) {
        library.change(take.id) { $0.edit(track.id) { track in if var part = track.part { change(&part); track.part = part } } }
    }
}

/// The piano roll of a harmony voice. Its times are those of the singer, so only the pitch can change (E10-REQ-10).
struct HarmonyRoll: View {
    let take: Take
    let model: StudioModel
    @Environment(TakeLibrary.self) private var library
    @State private var at = 0

    private var voices: [(index: Int, voice: Voice)] {
        take.style.voices.enumerated().filter { ![.improvised, .percussion].contains($0.element.rule) }.map { ($0.offset, $0.element) }
    }

    var body: some View {
        if voices.isEmpty {
            ContentUnavailableView("No harmony voices", systemImage: "pianokeys", description: Text("Choose a style first."))
        } else {
            let one = voices[min(at, voices.count - 1)], sung = model.voices.indices.contains(one.index) ? model.voices[one.index] : []
            // A moved note is seen at once, before it is sung.
            let line = take.edited(sung, voice: one.voice.name)
            VStack(spacing: 0) {
                Picker("Voice", selection: $at) { ForEach(voices.indices, id: \.self) { Text(voices[$0].voice.name).tag($0) } }
                    .pickerStyle(.segmented)
                    .padding([.horizontal, .top], 16)
                PianoRoll(title: one.voice.name, notes: line.map { RollNote(id: "\($0.start)", start: $0.start, end: $0.end, midi: $0.target) }, shadow: model.analysis?.notes ?? [],
                          key: take.key(model.analysis), song: model.frame(take), player: model.player, canChangeTime: false,
                          move: { note, midi, _, _ in library.change(take.id) { $0.moveHarmony(one.voice.name, noteAt: note.start, to: midi) } },
                          reset: { note in library.change(take.id) { $0.moveHarmony(one.voice.name, noteAt: note.start, to: nil) } })
                    .id(one.index)
            }
            .background(Theme.surface)
        }
    }
}

/// The outline of a recording at its place in the song.
struct LaneShape: View {
    let window: TimeWindow
    let start: Double
    let outline: Waveform?
    let from: Double
    let length: Double
    let color: Color

    var body: some View {
        Canvas { context, size in
            let left = max(0, window.x(start)), right = min(size.width, window.x(start + length))
            guard right > left else { return }
            context.fill(Path(roundedRect: CGRect(x: left, y: 2, width: right - left, height: size.height - 4), cornerRadius: 8), with: .color(color.opacity(0.2)))
            guard let outline else { return }
            let top = Double(max(0.05, outline.loudest)), step = 3.0
            var bars = Path(), x = left
            while x < right {
                let time = window.time(x) - start + from, level = Double(outline.level(from: time, to: time + step / max(1, window.scale))) / top
                let height = max(1, level * (size.height - 14))
                bars.addRect(CGRect(x: x, y: (size.height - height) / 2, width: 2, height: height))
                x += step
            }
            context.fill(bars, with: .color(color.opacity(0.75)))
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// A clip that can be chosen, and then moved and trimmed.
struct ClipView: View {
    private enum Part { case all, start, end }

    let clip: Clip
    let window: TimeWindow
    let outline: Waveform?
    let recording: Double
    let color: Color
    let isSelected: Bool
    let snap: BeatGrid?
    let select: () -> Void
    let change: (Bool, (inout Take) -> Void) -> Void
    /// Seconds that the finger has moved so far.
    @GestureState private var moved: (part: Part, by: Double)?

    /// The clip as it will be when the finger lifts.
    private var shown: Clip {
        guard let moved else { return clip }
        var song = Take(name: "", createdAt: .distantPast, origin: .imported, audioPath: "")
        song.addTrack(Track(name: "", clips: [clip]))
        apply(moved.part, moved.by, to: &song)
        return song.clip(clip.id) ?? clip
    }

    private func apply(_ part: Part, _ by: Double, to take: inout Take) {
        func snapped(_ time: Double) -> Double { snap.map { $0.time(ofBeat: $0.beat(at: time).rounded()) } ?? time }
        switch part {
        case .all: take.moveClip(clip.id, to: clip.start + by, beats: snap)
        case .start: take.trimStart(clip.id, to: snapped(clip.start + by))
        case .end: take.trimEnd(clip.id, to: snapped(clip.end + by), recording: recording)
        }
    }

    var body: some View {
        let shown = shown, left = window.x(shown.start), width = max(12, shown.length * window.scale)
        ZStack(alignment: .topLeading) {
            LaneShape(window: window, start: shown.start, outline: outline, from: shown.from, length: shown.length, color: color)
            RoundedRectangle(cornerRadius: 8)
                .strokeBorder(isSelected ? Theme.indigo : color.opacity(0.6), lineWidth: isSelected ? 3 : 1)
                .contentShape(Rectangle())
                .frame(width: width, height: TracksView.rowHeight - 4)
                .onTapGesture(perform: select)
                .gesture(isSelected ? drag(.all) : nil)
                .overlay(alignment: .leading) { if isSelected { handle(.start) } }
                .overlay(alignment: .trailing) { if isSelected { handle(.end) } }
                .offset(x: left, y: 2)
                .accessibilityElement()
                .accessibilityLabel("Clip at \(clip.start.formatted(.number.precision(.fractionLength(1)))) seconds, \(clip.length.formatted(.number.precision(.fractionLength(1)))) seconds long")
                .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
                .accessibilityAction(.default, select)
                .accessibilityIdentifier("clip")
        }
    }

    private func handle(_ part: Part) -> some View {
        Capsule().fill(Theme.indigo).frame(width: 5, height: 28)
            .frame(width: 24, height: TracksView.rowHeight - 4)
            .contentShape(Rectangle())
            .highPriorityGesture(drag(part))
    }

    private func drag(_ part: Part) -> some Gesture {
        // The clip moves with the finger, so the way of the finger is measured on the screen and not on the clip.
        DragGesture(minimumDistance: 4, coordinateSpace: .global)
            .updating($moved) { drag, moved, _ in moved = (part, drag.translation.width / max(1, window.scale)) }
            .onEnded { drag in
                let by = drag.translation.width / max(1, window.scale)
                change(true) { apply(part, by, to: &$0) }
            }
    }
}

/// Every edit of a clip as a button.
struct ClipControl: View {
    let clip: Clip
    let window: TimeWindow
    let player: TakePlayer
    let snap: BeatGrid?
    let recording: Double
    let select: (UUID?) -> Void
    let change: (Bool, (inout Take) -> Void) -> Void

    private var isInside: Bool { player.position > clip.start + Clip.shortest && player.position < clip.end - Clip.shortest }

    /// One beat, or a tenth of a second.
    private var step: Double {
        guard let snap else { return 0.1 }
        let beat = snap.beat(at: clip.start)
        return snap.time(ofBeat: beat + 1) - snap.time(ofBeat: beat)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Clip").font(.headline).foregroundStyle(Theme.ink).accessibilityAddTraits(.isHeader)
            FlowLayout(spacing: 8) {
                button("Split", "scissors", isInside) { take in let new = take.splitClip(clip.id, at: player.position); select(new) }
                button("Duplicate", "plus.square.on.square") { take in let new = take.duplicateClip(clip.id, beats: snap); select(new) }
                button("Earlier", "arrow.left") { $0.moveClip(clip.id, to: clip.start - step, beats: snap) }
                button("Later", "arrow.right") { $0.moveClip(clip.id, to: clip.start + step, beats: snap) }
                button("Start here", "arrow.right.to.line", isInside) { $0.trimStart(clip.id, to: player.position) }
                button("End here", "arrow.left.to.line", isInside) { $0.trimEnd(clip.id, to: player.position, recording: recording) }
                button("Remove", "trash") { take in take.removeClip(clip.id); select(nil) }
            }
            fade("Fade in", clip.fadeIn) { take, value in take.fadeClip(clip.id, in: value) }
            fade("Fade out", clip.fadeOut) { take, value in take.fadeClip(clip.id, out: value) }
        }
        .padding(12)
        .background(Theme.raised, in: RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous))
    }

    private func button(_ name: String, _ symbol: String, _ isPossible: Bool = true, _ edit: @escaping (inout Take) -> Void) -> some View {
        Button { change(true, edit) } label: {
            Label(name, systemImage: symbol).font(.subheadline.weight(.semibold)).padding(.horizontal, 12).frame(minHeight: 44)
                .background(Theme.surface, in: RoundedRectangle(cornerRadius: Theme.controlRadius, style: .continuous))
        }
        .buttonStyle(.plain)
        .foregroundStyle(Theme.indigo)
        .opacity(isPossible ? 1 : 0.45)
        .disabled(!isPossible)
        .accessibilityIdentifier("clip-\(name)")
    }

    private func fade(_ name: String, _ value: Double, _ edit: @escaping (inout Take, Double) -> Void) -> some View {
        HStack(spacing: 12) {
            Text(name).font(.caption).foregroundStyle(Theme.secondary).frame(minWidth: 64, alignment: .leading).accessibilityHidden(true)
            CalmSlider(title: name, value: min(value, 5), range: Clip.shortestFade...max(Clip.shortestFade * 2, min(5, clip.length)), spoken: Wording.seconds) { new in change(true) { edit(&$0, new) } }
        }
    }
}
