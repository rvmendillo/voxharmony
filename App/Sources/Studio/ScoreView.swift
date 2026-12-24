import CoreText
import SwiftUI
import UIKit
import VoxCore

/// Draws a laid out score, the same on the screen and in a PDF.
enum ScorePen {
    /// `space` is the distance between two staff lines in points. The origin is the top left corner.
    static func draw(_ page: ScoreLayout.Page, in context: CGContext, space: CGFloat, color: CGColor) {
        let music = CTFontCreateWithName("Bravura" as CFString, 4 * space, nil)
        context.setStrokeColor(color)
        context.setFillColor(color)
        // Text is drawn from below in Core Graphics, and the page goes down.
        context.textMatrix = CGAffineTransform(scaleX: 1, y: -1)
        func write(_ text: String, _ font: CTFont, _ x: CGFloat, _ y: CGFloat, isCentred: Bool) {
            let words = [kCTFontAttributeName: font, kCTForegroundColorAttributeName: color] as CFDictionary
            guard let string = CFAttributedStringCreate(nil, text as CFString, words) else { return }
            let line = CTLineCreateWithAttributedString(string), width = isCentred ? CTLineGetTypographicBounds(line, nil, nil, nil) : 0
            context.textPosition = CGPoint(x: x - width / 2, y: y)
            CTLineDraw(line, context)
        }
        for mark in page.marks {
            switch mark {
            case .line(let a, let b, let c, let d, let width):
                context.setLineWidth(width * space)
                context.move(to: CGPoint(x: a * space, y: b * space))
                context.addLine(to: CGPoint(x: c * space, y: d * space))
                context.strokePath()
            case .sign(let sign, let x, let y):
                write(sign, music, x * space, y * space, isCentred: false)
            case .text(let text, let x, let y, let height, let isCentred, let isBold):
                write(text, UIFont.systemFont(ofSize: height * space, weight: isBold ? .bold : .regular) as CTFont, x * space, y * space, isCentred: isCentred)
            case .tie(let a, let y, let b, let side):
                let from = CGPoint(x: a * space, y: y * space), to = CGPoint(x: b * space, y: y * space), middle = (a + b) / 2 * space
                context.move(to: from)
                context.addQuadCurve(to: to, control: CGPoint(x: middle, y: (y + side * 1.5) * space))
                context.addQuadCurve(to: from, control: CGPoint(x: middle, y: (y + side * 1.15) * space))
                context.fillPath()
            }
        }
    }

    /// A4 pages (E08-REQ-05).
    static func pdf(_ score: Score, to url: URL) throws {
        let paper = CGRect(x: 0, y: 0, width: 595, height: 842), edge: CGFloat = 36, space: CGFloat = 4.8
        let layout = ScoreLayout(score, width: Double((paper.width - 2 * edge) / space), height: Double((paper.height - 2 * edge) / space))
        let format = UIGraphicsPDFRendererFormat()
        format.documentInfo = [kCGPDFContextTitle as String: score.title, kCGPDFContextCreator as String: "VoxHarmony Studio"]
        try UIGraphicsPDFRenderer(bounds: paper, format: format).writePDF(to: url) { pdf in
            for page in layout.pages {
                pdf.beginPage()
                pdf.cgContext.translateBy(x: edge, y: edge)
                draw(page, in: pdf.cgContext, space: space, color: UIColor.black.cgColor)
            }
        }
    }
}

/// The score on the screen. The bar that sounds is marked, and a tap goes to a bar.
struct ScoreView: View {
    let score: Score
    let song: SongFrame
    let player: TakePlayer
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var layout: ScoreLayout?
    @State private var width: CGFloat = 0

    private var space: CGFloat { width >= 700 ? 7 : 6 }

    /// The bar at the playhead.
    private var now: Int {
        let beat = song.beat(at: player.position) - song.beat(at: score.firstBar)
        return Int((beat * 4 / Double(score.barLength)).rounded(.down)) + (score.firstNumber == 0 ? 1 : 0)
    }

    private func time(ofBar bar: Int) -> Double { max(0, song.time(ofBeat: song.beat(at: score.firstBar) + Double(score.start(ofBar: bar)) / 4)) }

    var body: some View {
        GeometryReader { area in
            ScrollViewReader { scroller in
                ScrollView {
                    if let layout, let page = layout.pages.first {
                        let bar = now
                        ZStack(alignment: .topLeading) {
                            Canvas { context, _ in
                                context.withCGContext { ScorePen.draw(page, in: $0, space: space, color: UIColor(Theme.ink).cgColor) }
                            }
                            ForEach(layout.bars.indices, id: \.self) { i in
                                let frame = layout.bars[i]
                                RoundedRectangle(cornerRadius: 6)
                                    .fill(i == bar ? Theme.indigo.opacity(0.16) : Color.clear)
                                    .contentShape(Rectangle())
                                    .frame(width: frame.width * space, height: frame.height * space)
                                    .onTapGesture { player.seek(to: time(ofBar: i)) }
                                    .accessibilityElement()
                                    .accessibilityLabel(spoken(i))
                                    .accessibilityAddTraits(i == bar ? [.isButton, .isSelected] : .isButton)
                                    .accessibilityAction { player.seek(to: time(ofBar: i)) }
                                    .id(i)
                                    .offset(x: frame.x * space, y: frame.y * space)
                            }
                        }
                        .frame(width: width, height: page.height * space)
                        .accessibilityIdentifier("score")
                        .onChange(of: bar) { _, bar in
                            guard player.isPlaying, layout.bars.indices.contains(bar) else { return }
                            // `id` does not know the offset, so this goes by the share of the height.
                            let share = layout.bars[bar].y / max(1, page.height)
                            if reduceMotion { scroller.scrollTo("score", anchor: UnitPoint(x: 0, y: share)) } else { withAnimation { scroller.scrollTo("score", anchor: UnitPoint(x: 0, y: share)) } }
                        }
                        .id("score")
                    }
                }
            }
            .onChange(of: area.size.width, initial: true) { _, new in width = new; arrange() }
            .onChange(of: score) { arrange() }
        }
        .background(Theme.raised)
        .clipShape(RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous))
    }

    private func arrange() { if width > 40 { layout = ScoreLayout(score, width: Double(width / space)) } }

    /// "Bar 3. You: mi, re, do."
    private func spoken(_ bar: Int) -> String {
        let words = score.parts.first.map { part in score.symbols(part, bar: bar).compactMap { $0.syllable ?? $0.midi.map { PitchClass.fullName($0, in: score.key) } } } ?? []
        return "Bar \(bar + score.firstNumber). " + (words.isEmpty ? "Rest" : words.joined(separator: ", "))
    }
}
