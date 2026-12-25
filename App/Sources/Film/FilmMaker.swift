import AVFoundation
import CoreImage
import UIKit
import VoxCore

/// Puts the filmed parts, the words and the finished mix into one video (E11-REQ-09 to 12).
enum FilmMaker {
    struct Job: Sendable {
        let plan: FilmPlan
        /// Where each film of the plan lies.
        let films: [String: URL]
        let shape: FilmFrame.Shape
        let lyrics: Lyrics?
        /// The mix as a file, from the same mixer as every export.
        let sound: URL
    }
    enum Failure: Error { case noPicture, notWritten }

    static func make(_ job: Job, to url: URL, stop: StopSign? = nil, progress: @escaping @Sendable (Double) -> Void = { _ in }) async throws {
        let song = AVMutableComposition(), sound = AVURLAsset(url: job.sound)
        guard let music = try await sound.loadTracks(withMediaType: .audio).first,
              let voice = song.addMutableTrack(withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid) else { throw Failure.notWritten }
        let whole = try await music.load(.timeRange)
        try voice.insertTimeRange(whole, of: music, at: .zero)
        func time(_ seconds: Double) -> CMTime { CMTime(seconds: seconds, preferredTimescale: 90_000) }

        var ids: [CMPersistentTrackID?] = []
        for tile in job.plan.tiles {
            guard let track = song.addMutableTrack(withMediaType: .video, preferredTrackID: kCMPersistentTrackID_Invalid) else { throw Failure.notWritten }
            var isSeen = false
            for piece in tile.pieces {
                guard let film = job.films[piece.file], let source = try? await AVURLAsset(url: film).loadTracks(withMediaType: .video).first,
                      let range = try? await source.load(.timeRange) else { continue }
                let from = max(piece.from, range.start.seconds), to = min(piece.from + piece.length, range.end.seconds), start = piece.start + from - piece.from
                guard to - from > 0.03, start < whole.duration.seconds else { continue }
                try track.insertTimeRange(CMTimeRange(start: time(from), end: time(min(to, from + whole.duration.seconds - start))), of: source, at: time(start))
                isSeen = true
            }
            // An empty track would stop the export. Its place in the grid stays dark.
            if !isSeen { song.removeTrack(track) }
            ids.append(isSeen ? track.trackID : nil)
        }
        guard ids.contains(where: { $0 != nil }) else { throw Failure.noPicture }

        let size = job.shape.size, boxes = FilmFrame.boxes(ids.count, width: Double(size.width), height: Double(size.height))
        let picture = AVMutableVideoComposition()
        picture.customVideoCompositorClass = Painter.self
        picture.frameDuration = CMTime(value: 1, timescale: 30)
        picture.renderSize = CGSize(width: size.width, height: size.height)
        let end = CMTimeMaximum(song.duration, whole.duration)
        picture.instructions = [Scene(CMTimeRange(start: .zero, duration: end), tiles: zip(ids, boxes).compactMap { id, box in id.map { ($0, box) } }, words: job.lyrics)]

        guard let export = AVAssetExportSession(asset: song, presetName: AVAssetExportPresetHighestQuality) else { throw Failure.notWritten }
        export.videoComposition = picture
        export.outputURL = url
        export.outputFileType = .mp4
        export.shouldOptimizeForNetworkUse = true
        export.timeRange = CMTimeRange(start: .zero, duration: whole.duration)
        let box = Exporting(export)
        let watch = Task.detached {
            while !Task.isCancelled {
                if stop?.isUp == true { box.session.cancelExport() }
                progress(Double(box.session.progress))
                try? await Task.sleep(for: .milliseconds(200))
            }
        }
        await export.export()
        watch.cancel()
        guard export.status == .completed else {
            try? FileManager.default.removeItem(at: url)
            if export.status == .cancelled { throw Exporter.Cancelled() }
            throw export.error ?? Failure.notWritten
        }
        progress(1)
    }

    private final class Exporting: @unchecked Sendable {
        let session: AVAssetExportSession
        init(_ session: AVAssetExportSession) { self.session = session }
    }

    /// Everything that the painter has to know. It does not change during the film.
    final class Scene: NSObject, AVVideoCompositionInstructionProtocol, @unchecked Sendable {
        let timeRange: CMTimeRange
        let enablePostProcessing = false
        let containsTweening = true
        let requiredSourceTrackIDs: [NSValue]?
        let passthroughTrackID = kCMPersistentTrackID_Invalid
        let tiles: [(id: CMPersistentTrackID, box: FilmFrame.Box)]
        let words: Lyrics?

        init(_ range: CMTimeRange, tiles: [(CMPersistentTrackID, FilmFrame.Box)], words: Lyrics?) {
            timeRange = range
            self.tiles = tiles.map { (id: $0.0, box: $0.1) }
            self.words = words?.isTimed == true ? words : nil
            requiredSourceTrackIDs = tiles.map { NSNumber(value: $0.0) }
        }
    }

    /// Paints one picture after the other. The system makes it and calls it on a queue of its own.
    final class Painter: NSObject, AVVideoCompositing, @unchecked Sendable {
        let sourcePixelBufferAttributes: [String: any Sendable]? = [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA]
        let requiredPixelBufferAttributesForRenderContext: [String: any Sendable] = [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA]
        private let context = CIContext(options: [.cacheIntermediates: false])
        private let queue = DispatchQueue(label: "VoxHarmony.painter")
        /// The line that is on the picture. Drawing letters thirty times a second would be slow.
        private var line: (index: Int, picture: CIImage?)?
        private var isCancelled = false

        func renderContextChanged(_ new: AVVideoCompositionRenderContext) {}
        func cancelAllPendingVideoCompositionRequests() { queue.sync { isCancelled = true }; queue.async { self.isCancelled = false } }

        func startRequest(_ request: AVAsynchronousVideoCompositionRequest) {
            queue.async { [self] in
                if isCancelled { return request.finishCancelledRequest() }
                autoreleasepool {
                    guard let scene = request.videoCompositionInstruction as? Scene, let out = request.renderContext.newPixelBuffer() else {
                        return request.finish(with: Failure.notWritten)
                    }
                    let size = request.renderContext.size, all = CGRect(origin: .zero, size: size)
                    var picture = CIImage(color: CIColor(color: UIColor(rgb: 0x17151F))).cropped(to: all)
                    for tile in scene.tiles {
                        guard let frame = request.sourceFrame(byTrackID: tile.id) else { continue }
                        picture = Self.place(CIImage(cvPixelBuffer: frame), in: tile.box, of: size).composited(over: picture)
                    }
                    if let words = scene.words, let text = text(words, at: request.compositionTime.seconds, size) { picture = text.composited(over: picture) }
                    context.render(picture, to: out, bounds: all, colorSpace: CGColorSpaceCreateDeviceRGB())
                    request.finish(withComposedVideoFrame: out)
                }
            }
        }

        /// Fills the box and cuts off what stands over. Core Image counts from the bottom.
        private static func place(_ frame: CIImage, in box: FilmFrame.Box, of size: CGSize) -> CIImage {
            let part = FilmFrame.filling(box, pictureWidth: frame.extent.width, pictureHeight: frame.extent.height), scale = box.width / max(1, part.width)
            let target = CGRect(x: box.x, y: size.height - box.y - box.height, width: box.width, height: box.height)
            return frame.transformed(by: CGAffineTransform(translationX: -part.x, y: -part.y).concatenating(CGAffineTransform(scaleX: scale, y: scale)).concatenating(CGAffineTransform(translationX: target.minX, y: target.minY)))
                .cropped(to: target)
        }

        private func text(_ words: Lyrics, at time: Double, _ size: CGSize) -> CIImage? {
            guard let index = words.index(at: time) else { return nil }
            if let line, line.index == index { return line.picture }
            let now = words.lines[index].text, next = index + 1 < words.lines.count ? words.lines[index + 1].text : ""
            let picture = now.isEmpty && next.isEmpty ? nil : Self.draw(now, next, size)
            line = (index, picture)
            return picture
        }

        /// The line that is sung, large, and the next one under it, on a dark veil.
        private static func draw(_ now: String, _ next: String, _ size: CGSize) -> CIImage? {
            let format = UIGraphicsImageRendererFormat()
            format.scale = 1; format.opaque = false
            let unit = min(size.width, size.height), width = size.width - 0.12 * unit
            let middle = NSMutableParagraphStyle()
            middle.alignment = .center
            func words(_ text: String, _ height: CGFloat, _ weight: UIFont.Weight, _ alpha: CGFloat) -> NSAttributedString {
                NSAttributedString(string: text, attributes: [.font: UIFont.systemFont(ofSize: height, weight: weight), .foregroundColor: UIColor.white.withAlphaComponent(alpha), .paragraphStyle: middle])
            }
            let first = words(now, 0.062 * unit, .bold, 1), second = words(next, 0.042 * unit, .medium, 0.75), room = CGSize(width: width, height: size.height)
            let h1 = now.isEmpty ? 0 : first.boundingRect(with: room, options: .usesLineFragmentOrigin, context: nil).height
            let h2 = next.isEmpty ? 0 : second.boundingRect(with: room, options: .usesLineFragmentOrigin, context: nil).height
            let gap = 0.02 * unit, bottom = 0.07 * unit, height = min(size.height, h1 + h2 + gap + bottom + 0.09 * unit)
            let image = UIGraphicsImageRenderer(size: CGSize(width: size.width, height: height), format: format).image { drawing in
                let colors = [UIColor.black.withAlphaComponent(0).cgColor, UIColor.black.withAlphaComponent(0.72).cgColor] as CFArray
                if let veil = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0, 0.35]) {
                    drawing.cgContext.drawLinearGradient(veil, start: .zero, end: CGPoint(x: 0, y: height), options: .drawsAfterEndLocation)
                }
                let left = (size.width - width) / 2
                first.draw(with: CGRect(x: left, y: height - bottom - h2 - gap - h1, width: width, height: h1 + 2), options: .usesLineFragmentOrigin, context: nil)
                second.draw(with: CGRect(x: left, y: height - bottom - h2, width: width, height: h2 + 2), options: .usesLineFragmentOrigin, context: nil)
            }
            // The bottom of the drawing is the bottom of the film.
            return image.cgImage.map { CIImage(cgImage: $0) }
        }
    }
}
