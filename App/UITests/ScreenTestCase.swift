import XCTest

/// Walks through the app as a singer would, and keeps a picture of every screen. The tests are split into classes, so that
/// the pipeline can run them side by side.
@MainActor
class ScreenTestCase: XCTestCase {
    override func setUp() async throws { continueAfterFailure = false }

    override func tearDown() async throws {
        // What was on the screen when a test failed says more than its line.
        if (testRun?.failureCount ?? 0) > 0 { picture("failed-" + name.filter { $0.isLetter }) }
        XCUIDevice.shared.orientation = .portrait
    }

    func open(_ arguments: String...) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = arguments
        app.launch()
        return app
    }

    func picture(_ name: String) {
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = "\(UIDevice.current.userInterfaceIdiom == .pad ? "ipad" : "iphone")-\(name)"
        shot.lifetime = .keepAlways
        add(shot)
    }

    /// Scrolls until the element can be tapped.
    func reach(_ app: XCUIApplication, _ element: XCUIElement) -> XCUIElement {
        XCTAssertTrue(element.waitForExistence(timeout: 10))
        let screen = app.windows.firstMatch.frame
        for _ in 0..<14 {
            // Small steps with a halt, because a swipe runs on and passes what it should reach.
            let place = element.frame
            if element.isHittable, place.midY < screen.maxY - 70 { break }
            // At the edge, where no slider is that would take the drag.
            let isBelow = place.midY > screen.minY + 0.6 * screen.height
            let from = app.coordinate(withNormalizedOffset: CGVector(dx: 0.055, dy: isBelow ? 0.82 : 0.64)), to = app.coordinate(withNormalizedOffset: CGVector(dx: 0.055, dy: isBelow ? 0.64 : 0.82))
            from.press(forDuration: 0.05, thenDragTo: to, withVelocity: .slow, thenHoldForDuration: 0.3)
        }
        return steady(element)
    }

    /// Waits until an element has stopped moving, so that a tap does not hit its neighbour.
    @discardableResult
    func steady(_ element: XCUIElement) -> XCUIElement {
        var last = element.frame
        for _ in 0..<20 {
            Thread.sleep(forTimeInterval: 0.25)
            let now = element.frame
            if now == last { break }
            last = now
        }
        return element
    }

    /// The system's sheet for sending a file. On a busy machine its service takes minutes to start. When it does not come, the
    /// message says what is on the screen instead.
    func waitForShareSheet(_ app: XCUIApplication) {
        if app.otherElements["ActivityListView"].waitForExistence(timeout: 180) { return }
        let lines: [String] = app.debugDescription.components(separatedBy: "\n").filter { $0.contains("label: ") }
        let screen: String = lines.map { $0.trimmingCharacters(in: .whitespaces) }.joined(separator: " | ")
        XCTFail("no share sheet, but: \(screen.prefix(6_000))")
    }

    func value(_ element: XCUIElement) -> String { element.value as? String ?? "" }

    /// Waits until the harmonies are made. Their notes can be opened from then on, and the song can be exported.
    func waitForVoices(_ app: XCUIApplication) {
        let notes = app.buttons["harmony-notes"].firstMatch
        XCTAssertTrue(notes.waitForExistence(timeout: 90))
        let ready = expectation(for: NSPredicate(format: "isEnabled == true"), evaluatedWith: notes)
        wait(for: [ready], timeout: 90)
    }

    func openDemo(_ app: XCUIApplication, _ name: String = "Mary Had a Little Lamb") {
        let take = app.staticTexts[name].firstMatch
        XCTAssertTrue(take.waitForExistence(timeout: 30))
        take.tap()
    }
}
