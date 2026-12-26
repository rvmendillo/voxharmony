import AVKit
import SwiftUI
import VoxCore

/// Makes a video of the filmed parts, shows it and hands it over.
struct VideoSheet: View {
    let take: Take
    let store: TakeStore
    let mixer: Mixer
    let controls: MixControls
    /// When the voice begins, in seconds.
    let firstNote: Double?
    @Environment(\.dismiss) private var dismiss
    @State private var shape = FilmFrame.Shape.tall
    @State private var hasWords = true
    /// Leaves out the time before the music and the voice.
    @State private var isCut = true
    @State private var progress: Double?
    @State private var stop: StopSign?
    @State private var film: URL?
    @State private var player: AVPlayer?
    @State private var isSharing = false
    @State private var problem: Problem?

    private var plan: FilmPlan { FilmPlan(take) }
    private var words: Lyrics? { take.lyricsInUse }
    private var canShowWords: Bool { words?.isTimed == true }
    /// A moment before the first thing that is heard. Under a second nobody would miss anything.
    private var beginning: Double {
        let first = min(firstNote ?? .infinity, take.trackList.filter { !$0.strip.isMuted }.flatMap(\.clips).map(\.start).min() ?? .infinity) - 0.7
        return first.isFinite && first > 0.3 ? first : 0
    }

    var body: some View {
        NavigationStack {
            Form {
                if let player {
                    Section {
                        VideoPlayer(player: player)
                            .aspectRatio(CGFloat(shape.size.width) / CGFloat(shape.size.height), contentMode: .fit)
                            .frame(maxWidth: .infinity, maxHeight: 420)
                            .accessibilityIdentifier("video")
                        Button { player.pause(); isSharing = true } label: { Label("Share the video", systemImage: "square.and.arrow.up") }
                            .buttonStyle(MainButtonStyle())
                            .accessibilityIdentifier("share-video")
                    }
                    .listRowBackground(Theme.raised)
                }
                Section {
                    Picker("Shape", selection: $shape) {
                        Text("Upright").tag(FilmFrame.Shape.tall); Text("Square").tag(FilmFrame.Shape.square); Text("Wide").tag(FilmFrame.Shape.wide)
                    }
                    .pickerStyle(.segmented)
                    Sketch(shape: shape, names: plan.tiles.map(\.name))
                    if !plan.leftOut.isEmpty { Notice(symbol: "rectangle.grid.3x2", text: "A video has room for \(FilmPlan.most) parts. Not in it: \(plan.leftOut.joined(separator: ", ")). Mute another part to make room.") }
                    if beginning > 0 { Toggle("Cut the silence at the start", isOn: $isCut).accessibilityIdentifier("video-cut") }
                    if canShowWords { Toggle("Show the lyrics", isOn: $hasWords).accessibilityIdentifier("video-words") }
                } footer: {
                    Quiet("Every part that you filmed is in the picture, up to \(FilmPlan.most), and the sound is your whole mix. A muted part is not seen. The video stays on this device until you share it.")
                }
                .disabled(progress != nil)
                .listRowBackground(Theme.raised)
                Section {
                    if let progress {
                        ProgressView(value: progress) { Text("Making the video. Keep VoxHarmony open.") }.accessibilityIdentifier("video-progress")
                    } else {
                        Button { make() } label: { Label(film == nil ? "Make the video" : "Make it again", systemImage: "film") }
                            .buttonStyle(MainButtonStyle())
                            .accessibilityIdentifier("make-video")
                    }
                }
                .listRowBackground(Color.clear)
            }
            .scrollContentBackground(.hidden)
            .background(Theme.surface)
            .navigationTitle("Video")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { Button(progress == nil ? "Done" : "Cancel") { if let stop { stop.raise() } else { dismiss() } } }
        }
        .interactiveDismissDisabled(progress != nil)
        .onChange(of: shape) { forget() }
        .onChange(of: hasWords) { forget() }
        .onChange(of: isCut) { forget() }
        .onDisappear { player?.pause(); Exporter.removeAll() }
        .sheet(isPresented: $isSharing) { if let film { ShareSheet(urls: [film]) } }
        .alert(problem?.title ?? "", isPresented: Binding { problem != nil } set: { if !$0 { problem = nil } }, presenting: problem) { _ in
            Button("OK", role: .cancel) {}
        } message: { Text($0.message) }
    }

    /// A film of another shape is no longer what the sheet shows.
    private func forget() { player?.pause(); player = nil; film = nil }

    private func make() {
        forget()
        let stop = StopSign(), plan = plan, shape = shape, words = canShowWords && hasWords ? words : nil, from = isCut ? beginning : 0, title = take.name, mixer = mixer, controls = controls
        let files = plan.tiles.flatMap(\.pieces).map(\.file), pairs = Set(files).compactMap { file in (try? store.clipURL(file, of: take)).map { (file, $0) } }
        self.stop = stop
        progress = 0
        // A locked screen would stop the work.
        UIApplication.shared.isIdleTimerDisabled = true
        Task {
            defer { UIApplication.shared.isIdleTimerDisabled = false }
            do {
                let made = try await Task.detached(priority: .userInitiated) { () async throws -> URL in
                    let folder = try Exporter.freshFolder()
                    let sound = try Exporter.export(.wav, mixer, controls, names: [], title: "Sound", to: folder, stop: stop)[0]
                    defer { try? FileManager.default.removeItem(at: sound) }
                    let url = folder.appendingPathComponent(FileName.safe(title) + ".mp4")
                    try await FilmMaker.make(.init(plan: plan, films: Dictionary(uniqueKeysWithValues: pairs), shape: shape, lyrics: words, sound: sound, from: from), to: url, stop: stop) { done in
                        Task { @MainActor in if progress != nil { progress = done } }
                    }
                    return url
                }.value
                film = made
                try? AudioSession.listen()
                player = AVPlayer(url: made)
            } catch is Exporter.Cancelled {
            } catch FilmMaker.Failure.noPicture {
                problem = .noPicture
            } catch let error as AVError where error.code == .operationInterrupted {
                problem = .filmInterrupted
            } catch { problem = UIApplication.shared.applicationState != .active ? .filmInterrupted : Exporter.isFull(error) ? .noSpace : .notExported }
            progress = nil
            self.stop = nil
        }
    }
}

/// Where each part will stand.
private struct Sketch: View {
    let shape: FilmFrame.Shape
    let names: [String]

    var body: some View {
        let width = Double(shape.size.width), height = Double(shape.size.height)
        GeometryReader { area in
            let scale = area.size.width / width
            ForEach(Array(FilmFrame.boxes(names.count, width: width, height: height, gap: 24).enumerated()), id: \.offset) { i, box in
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(Theme.button)
                    .overlay { Text(names[i]).font(.caption.bold()).foregroundStyle(.white).lineLimit(2).minimumScaleFactor(0.5).padding(4) }
                    .frame(width: box.width * scale, height: box.height * scale)
                    .position(x: (box.x + box.width / 2) * scale, y: (box.y + box.height / 2) * scale)
            }
        }
        .aspectRatio(width / height, contentMode: .fit)
        .frame(maxWidth: .infinity, maxHeight: 220)
        .accessibilityElement()
        .accessibilityLabel("In the picture")
        .accessibilityValue(names.joined(separator: ", "))
    }
}
