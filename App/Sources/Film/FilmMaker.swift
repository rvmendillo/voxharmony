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
        /// Seconds of the song that are left out at its beginning, such as the time to get ready.
        var from = 0.0
    }
    enum Failure: Error { case noPicture, noSound, notWritten }

    static let framesPerSecond = 30

    /// Reads every film from its beginning to its end, paints one picture after the other and writes them with the mix.
    static func make(_ job: Job, to url: URL, stop: StopSign? = nil, progress: @escaping @Sendable (Double) -> Void = { _ in }) async throws {
        let sound = AVURLAsset(url: job.sound)
        guard let music = try await sound.loadTracks(withMediaType: .audio).first else { throw Failure.noSound }
        let skipped = max(0, job.from), length = try await music.load(.timeRange).duration.seconds - skipped, count = Int((length * Double(framesPerSecond)).rounded(.up))
        var tiles: [Tile] = []
        for tile in job.plan.tiles { tiles.append(await Tile(tile, job.films)) }
        guard count > 0, tiles.contains(where: { !$0.isEmpty }) else { throw Failure.noPicture }

        let size = job.shape.size, boxes = FilmFrame.boxes(tiles.count, width: Double(size.width), height: Double(size.height))
        let painter = Painter(CGSize(width: size.width, height: size.height), words: job.lyrics?.isTimed == true ? job.lyrics : nil)
        try? FileManager.default.removeItem(at: url)
        let writer = try AVAssetWriter(outputURL: url, fileType: .mp4)
        writer.shouldOptimizeForNetworkUse = true
        let pictures = AVAssetWriterInput(mediaType: .video, outputSettings: [
            AVVideoCodecKey: AVVideoCodecType.h264, AVVideoWidthKey: size.width, AVVideoHeightKey: size.height,
            AVVideoCompressionPropertiesKey: [AVVideoAverageBitRateKey: size.width * size.height * 5, AVVideoExpectedSourceFrameRateKey: framesPerSecond],
        ])
        pictures.expectsMediaDataInRealTime = false
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: pictures, sourcePixelBufferAttributes: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA, kCVPixelBufferWidthKey as String: size.width, kCVPixelBufferHeightKey as String: size.height,
            kCVPixelBufferIOSurfacePropertiesKey as String: [String: Any](),
        ])
        let mix = try await Mix(sound, music, from: skipped)
        guard writer.canAdd(pictures), writer.canAdd(mix.input) else { throw Failure.notWritten }
        writer.add(pictures); writer.add(mix.input)
        guard writer.startWriting() else { throw writer.error ?? Failure.notWritten }
        // The sound keeps its own times, so the film begins where the sound does.
        let begin = CMTime(value: CMTimeValue((skipped * 600).rounded()), timescale: 600)
        writer.startSession(atSourceTime: begin)
        do {
            for n in 0..<count {
                let time = skipped + Double(n) / Double(framesPerSecond)
                // The writer takes sound and pictures side by side, and waits for the one that is behind.
                while !pictures.isReadyForMoreMediaData {
                    if stop?.isUp == true { throw Exporter.Cancelled() }
                    guard writer.status == .writing else { throw writer.error ?? Failure.notWritten }
                    try mix.write()
                    try await Task.sleep(for: .milliseconds(3))
                }
                if stop?.isUp == true { throw Exporter.Cancelled() }
                try mix.write()
                try autoreleasepool {
                    var made: CVPixelBuffer?
                    if let pool = adaptor.pixelBufferPool { CVPixelBufferPoolCreatePixelBuffer(nil, pool, &made) }
                    guard let made else { throw writer.error ?? Failure.notWritten }
                    painter.paint(try zip(tiles, boxes).compactMap { tile, box in try tile.picture(at: time).map { ($0, box) } }, at: time, into: made)
                    guard adaptor.append(made, withPresentationTime: begin + CMTime(value: CMTimeValue(n), timescale: CMTimeScale(framesPerSecond))) else { throw writer.error ?? Failure.notWritten }
                }
                if n % 15 == 0 { progress(Double(n) / Double(count)) }
            }
            pictures.markAsFinished()
            while !mix.isDone {
                if stop?.isUp == true { throw Exporter.Cancelled() }
                guard writer.status == .writing else { throw writer.error ?? Failure.notWritten }
                try mix.write()
                try await Task.sleep(for: .milliseconds(3))
            }
            await writer.finishWriting()
            guard writer.status == .completed else { throw writer.error ?? Failure.notWritten }
        } catch {
            if writer.status == .writing { writer.cancelWriting() }
            try? FileManager.default.removeItem(at: url)
            throw error
        }
        progress(1)
    }

    /// The finished mix on its way into the video.
    private final class Mix {
        let input: AVAssetWriterInput
        private let reader: AVAssetReader
        private let output: AVAssetReaderTrackOutput
        private(set) var isDone = false

        init(_ asset: AVAsset, _ track: AVAssetTrack, from: Double) async throws {
            let source = try await track.load(.formatDescriptions).first?.audioStreamBasicDescription, rate = source?.mSampleRate ?? 48_000
            reader = try AVAssetReader(asset: asset)
            output = AVAssetReaderTrackOutput(track: track, outputSettings: [
                AVFormatIDKey: kAudioFormatLinearPCM, AVLinearPCMBitDepthKey: 16, AVLinearPCMIsFloatKey: false, AVLinearPCMIsBigEndianKey: false, AVLinearPCMIsNonInterleaved: false,
            ])
            input = AVAssetWriterInput(mediaType: .audio, outputSettings: [AVFormatIDKey: kAudioFormatMPEG4AAC, AVSampleRateKey: rate, AVNumberOfChannelsKey: 2, AVEncoderBitRateKey: 192_000])
            input.expectsMediaDataInRealTime = false
            guard reader.canAdd(output) else { throw Failure.noSound }
            reader.add(output)
            reader.timeRange = CMTimeRange(start: CMTime(value: CMTimeValue((from * 600).rounded()), timescale: 600), duration: .positiveInfinity)
            guard reader.startReading() else { throw reader.error ?? Failure.noSound }
        }

        /// Hands over as much as the writer takes now.
        func write() throws {
            while !isDone, input.isReadyForMoreMediaData {
                if let part = output.copyNextSampleBuffer() {
                    guard input.append(part) else { return } // the writer says why
                } else {
                    guard reader.status == .completed else { throw reader.error ?? Failure.noSound }
                    input.markAsFinished()
                    isDone = true
                }
            }
        }
    }

    /// One part: its films one after the other, each read once from front to back.
    private final class Tile {
        private struct Film { let piece: FilmPlan.Piece, asset: AVURLAsset, track: AVAssetTrack }
        private var films: [Film] = []
        private var at = 0
        private var reader: AVAssetReader?
        private var output: AVAssetReaderTrackOutput?
        private var now: CVPixelBuffer?
        private var next: (picture: CVPixelBuffer, time: Double)?

        /// A film that is missing leaves its place dark.
        init(_ tile: FilmPlan.Tile, _ urls: [String: URL]) async {
            for piece in tile.pieces {
                guard let url = urls[piece.file] else { continue }
                let asset = AVURLAsset(url: url)
                if let track = try? await asset.loadTracks(withMediaType: .video).first { films.append(Film(piece: piece, asset: asset, track: track)) }
            }
        }

        var isEmpty: Bool { films.isEmpty }

        func picture(at time: Double) throws -> CVPixelBuffer? {
            while at < films.count, time >= films[at].piece.start + films[at].piece.length { at += 1; close() }
            // A camera begins a moment after the microphone. Until then its first picture is shown, so that no video begins dark.
            guard at < films.count, time >= films[at].piece.start - 0.5 else { return nil }
            let film = films[at], wanted = film.piece.from + max(0, time - film.piece.start)
            if reader == nil { try open(film, from: wanted) }
            if now == nil, let ready = next { now = ready.picture; try read() }
            while let ready = next, ready.time <= wanted + 0.001 { now = ready.picture; try read() }
            return now
        }

        private func open(_ film: Film, from time: Double) throws {
            let reader = try AVAssetReader(asset: film.asset)
            let output = AVAssetReaderTrackOutput(track: film.track, outputSettings: [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA])
            output.alwaysCopiesSampleData = false
            guard reader.canAdd(output) else { throw Failure.noPicture }
            reader.add(output)
            // A little earlier, so that a picture is there for the first moment.
            reader.timeRange = CMTimeRange(start: CMTime(seconds: max(0, time - 0.2), preferredTimescale: 90_000), duration: .positiveInfinity)
            guard reader.startReading() else { throw reader.error ?? Failure.noPicture }
            self.reader = reader; self.output = output
            try read()
        }

        private func read() throws {
            next = nil
            while let sample = output?.copyNextSampleBuffer() {
                guard let picture = CMSampleBufferGetImageBuffer(sample) else { continue }
                next = (picture, CMSampleBufferGetPresentationTimeStamp(sample).seconds)
                return
            }
            // The end of a film is no failure, but a film that breaks off must not leave a dark place without a word.
            if reader?.status == .failed { throw reader?.error ?? Failure.noPicture }
        }

        private func close() { reader?.cancelReading(); reader = nil; output = nil; now = nil; next = nil }
    }

    /// Paints one picture after the other.
    private final class Painter {
        private let size: CGSize
        private let words: Lyrics?
        private let context = CIContext(options: [.cacheIntermediates: false])
        /// The line that is on the picture. Drawing letters thirty times a second would be slow.
        private var line: (index: Int, picture: CIImage?)?

        init(_ size: CGSize, words: Lyrics?) { self.size = size; self.words = words }

        func paint(_ tiles: [(CVPixelBuffer, FilmFrame.Box)], at time: Double, into out: CVPixelBuffer) {
            let all = CGRect(origin: .zero, size: size)
            var picture = CIImage(color: CIColor(color: UIColor(rgb: 0x17151F))).cropped(to: all)
            for (frame, box) in tiles { picture = Self.place(CIImage(cvPixelBuffer: frame), in: box, of: size).composited(over: picture) }
            if let words, let text = text(words, at: time, size) { picture = text.composited(over: picture) }
            context.render(picture, to: out, bounds: all, colorSpace: CGColorSpace(name: CGColorSpace.sRGB))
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
