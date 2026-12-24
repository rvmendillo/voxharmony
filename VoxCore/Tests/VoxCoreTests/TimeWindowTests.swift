import XCTest
@testable import VoxCore

final class TimeWindowTests: XCTestCase {
    private func window(_ width: Double = 400, _ duration: Double = 60) -> TimeWindow {
        var w = TimeWindow()
        w.fit(width: width, duration: duration)
        return w
    }

    func testPointsAndSecondsMatch() {
        var w = window()
        w.scroll(byPoints: 200)
        for t in [0, 3.3, 59] { XCTAssertEqual(w.time(w.x(t)), t, accuracy: 1e-9) }
        XCTAssertEqual(w.x(w.end), 400, accuracy: 1e-9)
    }

    func testItNeverLeavesTheTake() {
        var w = window()
        w.scroll(byPoints: -500); XCTAssertEqual(w.start, 0)
        w.scroll(byPoints: 1e6); XCTAssertEqual(w.end, 60, accuracy: 1e-9)
        w.zoom(by: 1e-6, around: 10)
        XCTAssertEqual(w.start, 0); XCTAssertEqual(w.end, 60, accuracy: 1e-9, "zoomed out, the whole take fits")
        w.zoom(by: 1e6, around: 200); XCTAssertEqual(w.scale, TimeWindow.closest)
        XCTAssertEqual(window(400, 2).end, 2, accuracy: 1e-9, "a short take fills the view")
    }

    func testZoomingKeepsTheMomentUnderTheFingers() {
        var w = window()
        w.scroll(byPoints: 700)
        let t = w.time(150)
        w.zoom(by: 1.7, around: 150); XCTAssertEqual(w.time(150), t, accuracy: 1e-9)
        w.zoom(by: 0.8, around: 150); XCTAssertEqual(w.time(150), t, accuracy: 1e-9)
    }

    func testItFollowsThePlayhead() {
        var w = window()
        w.follow(30); XCTAssertEqual(w.x(30), 400 * TimeWindow.playheadPlace, accuracy: 1e-9)
        w.follow(0.1); XCTAssertEqual(w.start, 0)
        w.follow(60); XCTAssertEqual(w.end, 60, accuracy: 1e-9)
        var pages = window(), moves = 0
        for k in 0...600 { let before = pages.start; pages.follow(Double(k) / 10, byPage: true); if pages.start != before { moves += 1 } }
        XCTAssertLessThan(moves, 12, "less motion means few jumps")
        XCTAssertGreaterThan(moves, 6)
        var shown = window(); shown.show(3); XCTAssertEqual(shown.start, 0); shown.show(40); XCTAssertNotEqual(shown.start, 0)
    }

    func testAChangeOfSizeKeepsTheZoom() {
        var w = window()
        w.zoom(by: 2, around: 0); w.follow(30)
        let scale = w.scale
        w.fit(width: 700, duration: 60); XCTAssertEqual(w.scale, scale)
        w.fit(width: 0, duration: 60); XCTAssertEqual(w.width, 700, "a view without a size yet changes nothing")
        XCTAssertEqual(TimeWindow().time(10), 0)
        w.fit(width: 700, duration: 75); XCTAssertEqual(w.scale, scale, "a song that grows by an edit keeps the zoom")
        var short = window(400, 2)
        short.fit(width: 400, duration: 60); XCTAssertEqual(short.scale, TimeWindow.usualScale, "a zoom that nobody chose follows the length")
    }
}
