import XCTest

/// Walks through the app as a singer would, and keeps a picture of every screen.
@MainActor
final class ScreenTests: XCTestCase {
    override func setUp() async throws { continueAfterFailure = false }

    override func tearDown() async throws { XCUIDevice.shared.orientation = .portrait }

    private func open(_ arguments: String...) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = arguments
        app.launch()
        return app
    }

    private func picture(_ name: String) {
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = "\(UIDevice.current.userInterfaceIdiom == .pad ? "ipad" : "iphone")-\(name)"
        shot.lifetime = .keepAlways
        add(shot)
    }

    func testFirstLaunch() {
        let app = open("-fresh")
        XCTAssertTrue(app.buttons["record"].waitForExistence(timeout: 20))
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'by Rey'")).firstMatch.exists
                      || app.otherElements.matching(NSPredicate(format: "label CONTAINS 'by Rey'")).firstMatch.exists)
        XCTAssertTrue(app.staticTexts["Sing something. Your takes appear here."].exists)
        picture("takes-empty")
    }

    func testTakesAndStudio() {
        let app = open("-demo")
        let take = app.staticTexts["Mary Had a Little Lamb"].firstMatch
        XCTAssertTrue(take.waitForExistence(timeout: 20))
        XCTAssertTrue(app.staticTexts["Earlier recording"].exists, "recordings of 0.3.0 are listed")
        picture("takes")
        take.tap()
        let play = app.buttons["play"]
        XCTAssertTrue(play.waitForExistence(timeout: 20))
        play.tap()
        XCTAssertTrue(app.buttons["Pause"].waitForExistence(timeout: 5))
        let time = app.staticTexts["time"]
        let start = time.value as? String
        let moved = expectation(for: NSPredicate { _, _ in (time.value as? String) != start }, evaluatedWith: nil)
        wait(for: [moved], timeout: 10)
        app.buttons["Pause"].tap()
        XCTAssertTrue(app.buttons["key"].waitForExistence(timeout: 60), "the app has listened to the take")
        picture("studio")
        XCUIDevice.shared.orientation = .landscapeLeft
        XCTAssertTrue(play.waitForExistence(timeout: 5))
        picture("studio-landscape")
    }

    private func value(_ element: XCUIElement) -> String { element.value as? String ?? "" }

    private func openDemo(_ app: XCUIApplication, _ name: String = "Mary Had a Little Lamb") {
        let take = app.staticTexts[name].firstMatch
        XCTAssertTrue(take.waitForExistence(timeout: 30))
        take.tap()
    }

    /// The notes of the demo song are mi, re, do. In another key they get other names, and the choice stays.
    func testKeyAndSolfege() {
        let app = open("-demo")
        openDemo(app)
        let key = app.buttons["key"], notes = app.otherElements["notes"].firstMatch
        XCTAssertTrue(key.waitForExistence(timeout: 60))
        XCTAssertTrue(value(key).hasPrefix("Probably C major"), value(key))
        XCTAssertTrue(value(notes).hasPrefix("mi, E4"), value(notes))
        key.tap()
        let g = app.buttons["G major"].firstMatch
        XCTAssertTrue(g.waitForExistence(timeout: 10))
        picture("key")
        for _ in 0..<4 where !g.isHittable { app.swipeUp() }
        g.tap()
        app.buttons["Done"].firstMatch.tap()
        XCTAssertTrue(key.waitForExistence(timeout: 10))
        XCTAssertTrue(value(key).hasPrefix("G major"), value(key))
        XCTAssertTrue(value(notes).hasPrefix("la, E4"), value(notes))
        app.terminate()
        app.launchArguments = ["-keep"]
        app.launch()
        openDemo(app)
        XCTAssertTrue(key.waitForExistence(timeout: 60))
        XCTAssertTrue(value(key).hasPrefix("G major"), "the choice is still there after a restart: \(value(key))")
    }

    func testTempo() {
        let app = open("-demo")
        openDemo(app)
        let tempo = app.buttons["tempo"]
        XCTAssertTrue(tempo.waitForExistence(timeout: 60))
        XCTAssertTrue(value(tempo).contains("BPM"), value(tempo))
        tempo.tap()
        let number = app.staticTexts["tempo-value"]
        XCTAssertTrue(number.waitForExistence(timeout: 10))
        let heard = number.label
        app.buttons["Half"].firstMatch.tap()
        XCTAssertNotEqual(number.label, heard)
        picture("tempo")
        app.buttons["Done"].firstMatch.tap()
        XCTAssertTrue(tempo.waitForExistence(timeout: 10))
        XCTAssertTrue(value(tempo).contains("your choice"), value(tempo))
    }

    func testHardTakesAreExplained() {
        let app = open("-hard-takes")
        openDemo(app, "Three voices")
        XCTAssertTrue(app.staticTexts["This take already has several voices. Harmonies work best with one."].waitForExistence(timeout: 60))
        XCTAssertTrue(app.buttons["key"].exists, "nothing is blocked")
        picture("several-voices")
        if !app.staticTexts["Only noise"].exists { app.navigationBars.buttons.firstMatch.tap() }
        openDemo(app, "Only noise")
        XCTAssertTrue(app.staticTexts["No steady melody found. Try a take with one voice and little background sound."].waitForExistence(timeout: 60))
        picture("no-melody")
    }

    /// E03: tap a style and hear it, balance the voices, take the result out.
    func testStylesVoicesAndExport() {
        let app = open("-demo")
        openDemo(app)
        let solfege = app.buttons["style-pop-solfege"]
        XCTAssertTrue(app.buttons["style-pop-pentatonic"].waitForExistence(timeout: 60))
        XCTAssertTrue(app.buttons["style-pop-pentatonic"].isSelected, "a first style is chosen already")
        solfege.tap()
        XCTAssertTrue(app.buttons["Pause"].waitForExistence(timeout: 10), "a tap on a style plays it")
        XCTAssertTrue(solfege.isSelected)
        let made = expectation(for: NSPredicate(format: "value != 'Being made'"), evaluatedWith: solfege)
        wait(for: [made], timeout: 30)
        app.buttons["Pause"].tap()
        picture("styles")
        let mute = app.buttons["Mute High"]
        for _ in 0..<6 where !mute.isHittable { app.scrollViews.firstMatch.swipeUp(velocity: .slow) }
        XCTAssertTrue(mute.isHittable)
        mute.tap()
        XCTAssertTrue(mute.isSelected)
        picture("voices")
        app.buttons["share"].firstMatch.tap()
        app.buttons["Export"].firstMatch.tap()
        let m4a = app.buttons["export-m4a"]
        XCTAssertTrue(m4a.waitForExistence(timeout: 10))
        picture("export")
        m4a.tap()
        XCTAssertTrue(app.otherElements["ActivityListView"].waitForExistence(timeout: 60), "the file goes to the share sheet")
        picture("export-share")
    }

    func testRecording() {
        let app = open("-fresh", "-demo-microphone")
        app.buttons["record"].tap()
        let stop = app.buttons["stop"]
        XCTAssertTrue(stop.waitForExistence(timeout: 10))
        let ready = expectation(for: NSPredicate(format: "isEnabled == true"), evaluatedWith: stop)
        wait(for: [ready], timeout: 10)
        sleep(2)
        picture("recorder")
        stop.tap()
        XCTAssertTrue(app.buttons["play"].waitForExistence(timeout: 20), "a finished recording opens in the Studio")
    }

    func testARefusedMicrophoneOffersSettings() {
        let app = open("-fresh", "-refuse-microphone")
        app.buttons["record"].tap()
        XCTAssertTrue(app.alerts.buttons["Open Settings"].waitForExistence(timeout: 10))
        picture("microphone-refused")
        app.alerts.buttons["Cancel"].tap()
        XCTAssertTrue(app.buttons["import"].isEnabled)
    }

    func testARecordingThatACallEndsIsKeptAndExplained() {
        let app = open("-fresh", "-microphone-breaks")
        app.buttons["record"].tap()
        let news = app.alerts["Recording kept"]
        XCTAssertTrue(news.waitForExistence(timeout: 20))
        picture("recording-kept")
        news.buttons["OK"].tap()
        XCTAssertTrue(app.buttons["play"].waitForExistence(timeout: 20))
    }

    func testRenameAndDelete() {
        let app = open("-demo")
        let take = app.staticTexts["Mary Had a Little Lamb"].firstMatch
        XCTAssertTrue(take.waitForExistence(timeout: 20))
        take.swipeLeft()
        app.buttons["Rename"].tap()
        let field = app.textFields.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.typeText(" 2")
        app.buttons["Save"].tap()
        let renamed = app.staticTexts["Mary Had a Little Lamb 2"].firstMatch
        XCTAssertTrue(renamed.waitForExistence(timeout: 5))
        // After a restart the take is still there under its new name.
        app.terminate()
        app.launchArguments = ["-keep"]
        app.launch()
        XCTAssertTrue(renamed.waitForExistence(timeout: 20))
        renamed.swipeLeft()
        app.buttons["Delete"].tap()
        let confirm = app.buttons["Delete “Mary Had a Little Lamb 2”"]
        XCTAssertTrue(confirm.waitForExistence(timeout: 5))
        picture("delete")
        XCTAssertTrue(renamed.exists, "nothing is deleted before the singer confirms")
        confirm.tap()
        XCTAssertTrue(renamed.waitForNonExistence(timeout: 5))
    }
}
