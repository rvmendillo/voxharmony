import XCTest

/// E06-REQ-03 and 04: Apple's own audit of every screen, and the screens with much text at the largest size.
///
/// An audit does not stop at its first finding, so one run names everything.
///
/// What an element is and does must be right: its name, its size for the finger, its traits. Contrast, clipping and text sizes
/// are written to the log and not judged, because the audit also reports Apple's own bars, text that has scrolled half under a bar,
/// and the darkened screen behind a sheet. `ThemeTests` measures the contrast of the colors, and the pictures show the largest text.
final class AccessibilityScreens: ScreenTestCase {
    override func setUp() async throws { continueAfterFailure = true }

    private func audit(_ app: XCUIApplication, _ screen: String) {
        let judged: [XCUIAccessibilityAuditType] = [.sufficientElementDescription, .hitRegion, .trait]
        var found: [String] = [], noted: [String] = []
        do {
            try app.performAccessibilityAudit { issue in
                let element = issue.element, name = element.map { $0.exists ? "\($0.elementType.rawValue) “\($0.label)” \($0.identifier) \($0.frame)" : "gone" } ?? "?"
                let line = "\(issue.compactDescription) – \(name)"
                if judged.contains(issue.auditType) { found.append(line) } else { noted.append(line) }
                return true
            }
        } catch { found.append("the audit did not run: \(error)") }
        picture("audit-" + screen)
        for line in noted { print("NOTED \(screen): \(line)") }
        if !found.isEmpty { XCTFail("\(screen): " + found.joined(separator: " | ")) }
    }

    private func close(_ app: XCUIApplication) { app.buttons["Done"].firstMatch.tap() }

    func testTheStudioIsAccessible() {
        let app = open("-demo")
        XCTAssertTrue(app.buttons["record"].waitForExistence(timeout: 40))
        audit(app, "takes")
        openDemo(app)
        waitForVoices(app)
        audit(app, "voice")
        for (button, wait) in [("key", "Done"), ("tempo", "tempo-value"), ("chords", "progression-1"), ("effects", "effect-great-hall"), ("harmony-notes", "roll-Next")] {
            reach(app, app.buttons[button].firstMatch).tap()
            XCTAssertTrue(app.descendants(matching: .any)[wait].firstMatch.waitForExistence(timeout: 40), wait)
            audit(app, button)
            close(app)
        }
        app.buttons["share"].firstMatch.tap()
        app.buttons["Export"].firstMatch.tap()
        XCTAssertTrue(app.buttons["export-m4a"].waitForExistence(timeout: 40))
        audit(app, "export")
        close(app)
        app.buttons["Score"].firstMatch.tap()
        audit(app, "score")
    }

    func testTracksAreAccessible() {
        let app = open("-demo")
        openDemo(app)
        waitForVoices(app)
        app.buttons["Tracks"].firstMatch.tap()
        let add = app.buttons["add-track"].firstMatch
        XCTAssertTrue(add.waitForExistence(timeout: 40))
        add.tap()
        app.buttons["Beat"].firstMatch.tap()
        XCTAssertTrue(app.buttons["step-0-3"].waitForExistence(timeout: 40))
        // A new beat plays at once. The audit does not finish while the picture moves.
        let pause = app.buttons["Pause"].firstMatch
        if pause.exists { pause.tap() }
        XCTAssertTrue(app.buttons["Play"].firstMatch.waitForExistence(timeout: 40))
        audit(app, "beat")
        add.tap()
        app.buttons["Instrument"].firstMatch.tap()
        app.buttons["Piano"].firstMatch.tap()
        audit(app, "instrument")
    }

    func testKaraokeIsAccessible() {
        let app = open("-demo")
        XCTAssertTrue(app.buttons["karaoke"].waitForExistence(timeout: 40))
        app.buttons["karaoke"].firstMatch.tap()
        let song = app.staticTexts["Mary (karaoke)"].firstMatch
        XCTAssertTrue(song.waitForExistence(timeout: 40))
        audit(app, "songs")
        song.tap()
        XCTAssertTrue(app.buttons["sing"].waitForExistence(timeout: 40))
        audit(app, "song")
        app.buttons["lyrics"].firstMatch.tap()
        XCTAssertTrue(app.buttons["set-times"].waitForExistence(timeout: 40))
        app.buttons["set-times"].firstMatch.tap()
        XCTAssertTrue(app.buttons["tap-line"].waitForExistence(timeout: 40))
        audit(app, "lyrics")
    }

    /// Pictures of the screens with rows and labels, at the largest size.
    func testLabelsAtTheLargestSize() {
        let app = XCUIApplication()
        app.launchArguments = ["-demo", "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        app.launch()
        openDemo(app)
        waitForVoices(app)
        app.buttons["Tracks"].firstMatch.tap()
        let add = app.buttons["add-track"].firstMatch
        XCTAssertTrue(add.waitForExistence(timeout: 40))
        XCTAssertTrue(add.isHittable)
        add.tap()
        app.buttons["Beat"].firstMatch.tap()
        XCTAssertTrue(app.buttons["step-0-3"].waitForExistence(timeout: 40))
        picture("tracks-largest-text")
        app.buttons["Score"].firstMatch.tap()
        picture("score-largest-text")
        app.navigationBars.buttons.firstMatch.tap()
        reach(app, app.buttons["karaoke"].firstMatch).tap()
        let song = app.staticTexts["Mary (karaoke)"].firstMatch
        XCTAssertTrue(song.waitForExistence(timeout: 40))
        song.tap()
        XCTAssertTrue(app.buttons["sing"].waitForExistence(timeout: 40))
        picture("song-largest-text")
    }
}
