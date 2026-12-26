import XCTest

/// E11: karaoke, filming, and the video.
final class KaraokeScreens: ScreenTestCase {
    func testKaraoke() {
        let app = open("-demo", "-demo-microphone")
        XCTAssertTrue(app.buttons["karaoke"].waitForExistence(timeout: 30))
        app.buttons["karaoke"].firstMatch.tap()
        let song = app.staticTexts["Mary (karaoke)"].firstMatch
        XCTAssertTrue(song.waitForExistence(timeout: 20))
        picture("karaoke-songs")
        song.tap()
        let sing = app.buttons["sing"].firstMatch
        XCTAssertTrue(sing.waitForExistence(timeout: 40))
        picture("karaoke-song")
        app.buttons["lyrics"].firstMatch.tap()
        XCTAssertTrue(app.buttons["set-times"].waitForExistence(timeout: 40))
        picture("karaoke-lyrics")
        app.buttons["set-times"].firstMatch.tap()
        XCTAssertTrue(app.buttons["tap-line"].waitForExistence(timeout: 40))
        picture("karaoke-times")
        app.buttons["Cancel"].firstMatch.tap()
        XCTAssertTrue(sing.waitForExistence(timeout: 40))
        sing.tap()
        let stop = app.buttons["stop"].firstMatch
        XCTAssertTrue(stop.waitForExistence(timeout: 60))
        XCTAssertTrue(app.descendants(matching: .any)["pitch-lane"].firstMatch.waitForExistence(timeout: 40))
        sleep(7)
        picture("karaoke-stage")
        // The simulator of an iPad hardly answers while it draws the stage. There the song ends by itself, as it also must.
        if UIDevice.current.userInterfaceIdiom == .phone { stop.tap() } else { sleep(25) }
        let studio = app.buttons["open-in-studio"].firstMatch
        XCTAssertTrue(studio.waitForExistence(timeout: 60))
        picture("karaoke-result")
        studio.tap()
        XCTAssertTrue(app.buttons["play"].waitForExistence(timeout: 60), "the take opens in the Studio")
    }

    func testAddingASong() {
        let app = open("-fresh", "-file-to-import")
        XCTAssertTrue(app.buttons["karaoke"].waitForExistence(timeout: 40))
        app.buttons["karaoke"].firstMatch.tap()
        let add = app.buttons["add-song"].firstMatch
        XCTAssertTrue(add.waitForExistence(timeout: 40))
        add.tap()
        chooseOnlyWords(app)
        add.tap()
        choose(app)
        XCTAssertTrue(app.buttons["sing"].firstMatch.waitForExistence(timeout: 90), "the new song opens")
        picture("karaoke-song-added")
    }

    /// Each line gets its time by a tap while the song plays, and keeps it.
    func testLyricsAreTapped() {
        let app = open("-demo")
        XCTAssertTrue(app.buttons["karaoke"].waitForExistence(timeout: 40))
        app.buttons["karaoke"].firstMatch.tap()
        let song = app.staticTexts["Mary (karaoke)"].firstMatch
        XCTAssertTrue(song.waitForExistence(timeout: 40))
        song.tap()
        let lyrics = app.buttons["lyrics"].firstMatch
        XCTAssertTrue(lyrics.waitForExistence(timeout: 40))
        XCTAssertEqual(lyrics.label, "Lyrics, 4 lines")
        lyrics.tap()
        app.buttons["set-times"].firstMatch.tap()
        app.buttons["Start again"].firstMatch.tap()
        app.buttons["play"].firstMatch.tap()
        let tap = app.buttons["tap-line"].firstMatch
        wait(for: [expectation(for: NSPredicate(format: "isEnabled == true"), evaluatedWith: tap)], timeout: 40)
        tap.tap()
        app.buttons["save-lyrics"].firstMatch.tap()
        XCTAssertTrue(lyrics.waitForExistence(timeout: 40))
        XCTAssertEqual(lyrics.label, "Lyrics without times", "three lines still wait")
        lyrics.tap()
        app.buttons["set-times"].firstMatch.tap()
        XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "label MATCHES 'Mary had a little lamb, [0-9]:[0-9]{2}'")).firstMatch.waitForExistence(timeout: 40), "the first line has its time")
        picture("karaoke-tapped")
    }

    func testFilmingAndTheVideo() {
        let app = open("-fresh", "-demo-microphone")
        XCTAssertTrue(app.buttons["record-video"].waitForExistence(timeout: 30))
        app.buttons["record-video"].firstMatch.tap()
        let start = app.buttons["start-filming"].firstMatch
        XCTAssertTrue(start.waitForExistence(timeout: 20))
        picture("camera")
        start.tap()
        let stop = app.buttons["stop"].firstMatch
        XCTAssertTrue(stop.waitForExistence(timeout: 20))
        let ready = expectation(for: NSPredicate(format: "isEnabled == true"), evaluatedWith: stop)
        wait(for: [ready], timeout: 20)
        sleep(6)
        picture("filming")
        stop.tap()
        XCTAssertTrue(app.buttons["play"].waitForExistence(timeout: 60))
        waitForVoices(app)
        app.buttons["share"].firstMatch.tap()
        app.buttons["Video"].firstMatch.tap()
        let make = app.buttons["make-video"].firstMatch
        XCTAssertTrue(make.waitForExistence(timeout: 40))
        picture("video-sheet")
        reach(app, make).tap()
        // Making a video takes the whole simulator, so it is left alone for a while.
        sleep(UIDevice.current.userInterfaceIdiom == .phone ? 10 : 90)
        XCTAssertTrue(app.buttons["share-video"].waitForExistence(timeout: 300))
        // The player needs a moment for its first picture.
        sleep(4)
        picture("video-done")
    }

    func testARefusedCameraIsExplained() {
        let app = open("-fresh", "-demo-microphone", "-refuse-camera")
        XCTAssertTrue(app.buttons["record-video"].waitForExistence(timeout: 30))
        app.buttons["record-video"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["VoxHarmony cannot use the camera."].waitForExistence(timeout: 20))
        XCTAssertTrue(app.buttons["Open Settings"].exists)
        picture("camera-refused")
        app.buttons["Close"].firstMatch.tap()
        XCTAssertTrue(app.buttons["record"].waitForExistence(timeout: 40))
    }
}
