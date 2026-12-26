import XCTest

/// The first screen, the recorder, and what can be done with a take.
final class TakeScreens: ScreenTestCase {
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
        let time = app.staticTexts["time"]
        let start = time.value as? String
        play.tap()
        let moved = expectation(for: NSPredicate { _, _ in (time.value as? String) != start }, evaluatedWith: nil)
        wait(for: [moved], timeout: 40)
        // On a slow machine the song can have ended by itself.
        if app.buttons["Pause"].exists { app.buttons["Pause"].tap() }
        XCTAssertTrue(app.buttons["key"].waitForExistence(timeout: 60), "the app has listened to the take")
        picture("studio")
        XCUIDevice.shared.orientation = .landscapeLeft
        XCTAssertTrue(play.waitForExistence(timeout: 40))
        picture("studio-landscape")
    }

    /// Chooses a real file in the system's window, as a singer does.
    func testImportingAFile() {
        let app = open("-fresh", "-file-to-import")
        let button = app.buttons["import"]
        XCTAssertTrue(button.waitForExistence(timeout: 20))
        button.tap()
        // The window belongs to a service of the system, which starts slowly on a busy machine.
        let file = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'My idea'")).firstMatch
        XCTAssertTrue(file.waitForExistence(timeout: 180), "the file window shows the folder of the app: \(app.debugDescription.suffix(6_000))")
        steady(file)
        picture("import-window")
        file.tap()
        let confirm = app.navigationBars.buttons["Open"].firstMatch
        if confirm.waitForExistence(timeout: 5), confirm.isEnabled { confirm.tap() }
        XCTAssertTrue(app.buttons["play"].waitForExistence(timeout: 90), "the new take opens in the Studio")
        XCTAssertTrue(app.staticTexts["My idea"].firstMatch.exists || app.navigationBars["My idea"].exists)
        picture("imported")
    }

    func testRecording() {
        let app = open("-fresh", "-demo-microphone")
        app.buttons["record"].tap()
        let stop = app.buttons["stop"]
        XCTAssertTrue(stop.waitForExistence(timeout: 40))
        let ready = expectation(for: NSPredicate(format: "isEnabled == true"), evaluatedWith: stop)
        wait(for: [ready], timeout: 40)
        sleep(2)
        picture("recorder")
        stop.tap()
        XCTAssertTrue(app.buttons["play"].waitForExistence(timeout: 20), "a finished recording opens in the Studio")
    }

    func testARefusedMicrophoneOffersSettings() {
        let app = open("-fresh", "-refuse-microphone")
        app.buttons["record"].tap()
        XCTAssertTrue(app.alerts.buttons["Open Settings"].waitForExistence(timeout: 40))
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
        XCTAssertTrue(field.waitForExistence(timeout: 20))
        field.typeText(" 2")
        app.buttons["Save"].tap()
        let renamed = app.staticTexts["Mary Had a Little Lamb 2"].firstMatch
        XCTAssertTrue(renamed.waitForExistence(timeout: 20))
        // After a restart the take is still there under its new name.
        app.terminate()
        app.launchArguments = ["-keep"]
        app.launch()
        XCTAssertTrue(renamed.waitForExistence(timeout: 20))
        renamed.swipeLeft()
        app.buttons["Delete"].tap()
        let confirm = app.buttons["Delete “Mary Had a Little Lamb 2”"]
        XCTAssertTrue(confirm.waitForExistence(timeout: 20))
        picture("delete")
        XCTAssertTrue(renamed.exists, "nothing is deleted before the singer confirms")
        confirm.tap()
        XCTAssertTrue(renamed.waitForNonExistence(timeout: 20))
    }

    /// E06-REQ-05 and 06: version, privacy, guide and licences, all without a network.
    func testAbout() {
        let app = open("-demo")
        let button = app.buttons["about"].firstMatch
        XCTAssertTrue(button.waitForExistence(timeout: 30))
        button.tap()
        XCTAssertTrue(app.staticTexts["version"].waitForExistence(timeout: 40))
        picture("about")
        reach(app, app.buttons["guide"].firstMatch).tap()
        XCTAssertTrue(app.staticTexts["VoxHarmony Studio: user guide"].waitForExistence(timeout: 40))
        picture("guide")
        app.navigationBars.buttons.firstMatch.tap()
        reach(app, app.buttons["licences"].firstMatch).tap()
        XCTAssertTrue(app.staticTexts["Basic Pitch"].waitForExistence(timeout: 40))
        picture("licences")
    }

    /// E06-REQ-02 and 04: the main actions stay in reach with the largest text and in landscape.
    func testLargestTextAndLandscape() {
        let app = XCUIApplication()
        app.launchArguments = ["-hard-takes", "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        app.launch()
        XCTAssertTrue(app.buttons["record"].waitForExistence(timeout: 30))
        picture("takes-largest-text")
        openDemo(app)
        let play = app.buttons["play"].firstMatch
        XCTAssertTrue(play.waitForExistence(timeout: 60))
        XCTAssertTrue(play.isHittable)
        XCTAssertTrue(app.buttons["key"].waitForExistence(timeout: 60))
        picture("studio-largest-text")
        XCUIDevice.shared.orientation = .landscapeLeft
        XCTAssertTrue(play.waitForExistence(timeout: 40))
        XCTAssertTrue(play.isHittable)
        picture("studio-landscape-largest-text")
        app.terminate()
        app.launchArguments = ["-keep"]
        app.launch()
        openDemo(app)
        XCTAssertTrue(app.buttons["key"].waitForExistence(timeout: 60))
        let notes = app.otherElements["notes"].firstMatch, key = app.buttons["key"].firstMatch
        XCTAssertLessThanOrEqual(notes.frame.maxX, key.frame.minX + 1, "the notes stand beside the controls")
        picture("studio-landscape")
        // The oldest take stands at the end of the list, below the screen of a phone held sideways.
        let last = app.staticTexts["Earlier recording"].firstMatch
        if !last.exists || !last.isHittable { app.navigationBars.buttons.firstMatch.tap() }
        XCTAssertTrue(app.staticTexts["Only noise"].firstMatch.waitForExistence(timeout: 40))
        picture("takes-landscape")
        openDemo(app, "Earlier recording")
        XCTAssertTrue(app.buttons["play"].waitForExistence(timeout: 60))
    }
}
