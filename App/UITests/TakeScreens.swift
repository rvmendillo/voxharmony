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

    /// Constitution VIII: the licences of others are shown in the app.
    func testLicences() {
        let app = open("-demo")
        let button = app.buttons["licences"].firstMatch
        XCTAssertTrue(button.waitForExistence(timeout: 30))
        button.tap()
        XCTAssertTrue(app.staticTexts["Basic Pitch"].waitForExistence(timeout: 10))
        picture("licences")
        app.buttons["Done"].firstMatch.tap()
    }
}
