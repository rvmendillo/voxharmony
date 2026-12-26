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
        XCTAssertTrue(element.waitForExistence(timeout: 40))
        let screen = app.windows.firstMatch.frame, middle = element.frame.midX
        // The column or the sheet that holds it. On an iPad the takes stand beside the Studio, and a sheet floats above both.
        let bars: [CGRect] = app.navigationBars.allElementsBoundByIndex.map { $0.frame }
        let home = bars.last { $0.minX <= middle && middle <= $0.maxX } ?? screen
        let isFloating = home.minX > screen.minX + 1 && home.maxX < screen.maxX - 1
        let low = screen.minY + (isFloating ? 0.66 : 0.82) * screen.height, high = screen.minY + (isFloating ? 0.5 : 0.64) * screen.height
        // At its edge, where no slider is that would take the drag.
        let corner = app.coordinate(withNormalizedOffset: .zero)
        var edge = home.minX + 22
        // The bar of the Studio reaches under the takes, but its content begins after them.
        let takes = app.collectionViews["Sidebar"].firstMatch
        if !isFloating, takes.exists, middle > takes.frame.maxX { edge = max(edge, takes.frame.maxX + 22) }
        for _ in 0..<14 {
            // Small steps with a halt, because a swipe runs on and passes what it should reach.
            let place = element.frame
            if element.isHittable, place.midY < screen.maxY - 70 { break }
            let isBelow = place.midY > screen.minY + 0.6 * screen.height
            let from = corner.withOffset(CGVector(dx: edge, dy: isBelow ? low : high)), to = corner.withOffset(CGVector(dx: edge, dy: isBelow ? high : low))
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
        // The frame of the sheet belongs to the app, and what is in it comes from the service.
        let sheet = app.descendants(matching: .any).matching(NSPredicate(format: "identifier IN {'ActivityListView', 'UIActivityContentView'} OR identifier CONTAINS 'ShareSheet'")).firstMatch
        if sheet.waitForExistence(timeout: 180) { return }
        let lines: [String] = app.debugDescription.components(separatedBy: "\n").filter { $0.contains("label: ") }
        let screen: String = lines.map { $0.trimmingCharacters(in: .whitespaces) }.joined(separator: " | ")
        XCTFail("no share sheet, but: \(screen.suffix(6_000))")
    }

    /// Taps a file that `-file-to-import` puts into the folder of the app, in the system's file window.
    func choose(_ app: XCUIApplication, _ name: String = "My idea") {
        // The window belongs to a service of the system, which starts slowly on a busy machine.
        let file = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH %@", name)).firstMatch
        // When the service has only just started, it can show the folder of the app from outside. Then the folder is opened by hand.
        let folder = app.cells.matching(NSPredicate(format: "label BEGINSWITH 'VoxHarmony'")).firstMatch, end = Date(timeIntervalSinceNow: 180)
        while !file.waitForExistence(timeout: 5), Date() < end { if folder.exists, folder.isHittable { folder.tap() } }
        XCTAssertTrue(file.exists, "the file window does not show the file, but: \(app.debugDescription.suffix(6_000))")
        steady(file)
        picture("import-window")
        file.tap()
        let confirm = app.navigationBars.buttons["Open"].firstMatch
        if confirm.waitForExistence(timeout: 5), confirm.isEnabled { confirm.tap() }
    }

    /// Chooses the file without a sound, and expects to be told so.
    func chooseOnlyWords(_ app: XCUIApplication) {
        choose(app, "Only words")
        let news = app.alerts["Nothing imported"]
        XCTAssertTrue(news.waitForExistence(timeout: 60), "a failed import says so")
        picture("import-failed")
        news.buttons["OK"].tap()
        XCTAssertTrue(news.waitForNonExistence(timeout: 20))
    }

    func value(_ element: XCUIElement) -> String { element.value as? String ?? "" }

    /// The music plays, or on a slow machine it has played already: then the time has moved.
    func waitForMusic(_ app: XCUIApplication, since before: String, _ what: String) {
        let time = app.staticTexts["time"].firstMatch
        let moved = NSPredicate { _, _ in MainActor.assumeIsolated { app.buttons["Pause"].exists || self.value(time) != before } }
        XCTAssertEqual(XCTWaiter().wait(for: [expectation(for: moved, evaluatedWith: nil)], timeout: 30), .completed, what)
    }

    /// Stops the song first. While it plays, it takes everything in the note view along.
    func backToTheStart(_ app: XCUIApplication) {
        // The song can end right before a tap on Pause, and then that tap plays it again.
        for _ in 0..<5 {
            let pause = app.buttons["Pause"].firstMatch
            if pause.exists { pause.tap() }
            app.buttons["Back to the start"].firstMatch.tap()
            if app.buttons["Play"].firstMatch.waitForExistence(timeout: 2) { return }
        }
        XCTFail("the song does not stop")
    }

    /// Waits until the harmonies are made. Their notes can be opened from then on, and the song can be exported.
    func waitForVoices(_ app: XCUIApplication) {
        let notes = app.buttons["harmony-notes"].firstMatch
        XCTAssertTrue(notes.waitForExistence(timeout: 90))
        let ready = expectation(for: NSPredicate(format: "isEnabled == true"), evaluatedWith: notes)
        wait(for: [ready], timeout: 90)
    }

    func openDemo(_ app: XCUIApplication, _ name: String = "Mary Had a Little Lamb") {
        let take = app.staticTexts[name].firstMatch
        XCTAssertTrue(app.buttons["record"].waitForExistence(timeout: 30))
        // With large letters the list begins below the screen, and rows are only made when they come into sight.
        for round in 0..<10 {
            if take.waitForExistence(timeout: 2), take.isHittable { break }
            // Along the edge of the list, where no button takes the finger, and in its middle, where a singer would do it.
            let list = app.collectionViews.firstMatch, x = round % 2 == 0 ? 0.02 : 0.5
            list.coordinate(withNormalizedOffset: CGVector(dx: x, dy: 0.8)).press(forDuration: 0.05, thenDragTo: list.coordinate(withNormalizedOffset: CGVector(dx: x, dy: 0.35)), withVelocity: .slow, thenHoldForDuration: 0.3)
        }
        XCTAssertTrue(take.waitForExistence(timeout: 30))
        take.tap()
    }
}
