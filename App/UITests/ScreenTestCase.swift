import XCTest

/// Walks through the app as a singer would, and keeps a picture of every screen. The tests are split into classes, so that
/// the pipeline can run them side by side.
@MainActor
class ScreenTestCase: XCTestCase {
    override func setUp() async throws { continueAfterFailure = false }

    override func tearDown() async throws {
        // What was on the screen when a test failed says more than its line.
        if testRun?.hasSucceeded == false { picture("failed-" + name.filter { $0.isLetter }) }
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
        for _ in 0..<6 where !element.isHittable { app.swipeUp() }
        return element
    }

    func value(_ element: XCUIElement) -> String { element.value as? String ?? "" }

    func openDemo(_ app: XCUIApplication, _ name: String = "Mary Had a Little Lamb") {
        let take = app.staticTexts[name].firstMatch
        XCTAssertTrue(take.waitForExistence(timeout: 30))
        take.tap()
    }
}
