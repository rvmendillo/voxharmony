import XCTest

/// The open take: key, tempo, styles, voices and export.
final class StudioScreens: ScreenTestCase {
    /// The notes of the demo song are mi, re, do. In another key they get other names, and the choice stays.
    func testKeyAndSolfege() {
        let app = open("-demo")
        openDemo(app)
        let key = app.buttons["key"], notes = app.otherElements["notes"].firstMatch
        XCTAssertTrue(key.waitForExistence(timeout: 60))
        XCTAssertTrue(value(key).hasPrefix("Probably C major"), value(key))
        XCTAssertTrue(value(notes).hasPrefix("mi, E4"), value(notes))
        key.tap()
        // In the list of the sheet: a chord above the notes has the same name.
        let g = app.collectionViews.buttons["G major"].firstMatch
        XCTAssertTrue(g.waitForExistence(timeout: 40))
        picture("key")
        reach(app, g).tap()
        app.buttons["Done"].firstMatch.tap()
        XCTAssertTrue(key.waitForExistence(timeout: 40))
        XCTAssertTrue(value(key).hasPrefix("G major"), value(key))
        XCTAssertTrue(value(notes).hasPrefix("la, E4"), value(notes))
        app.terminate()
        app.launchArguments = ["-keep"]
        app.launch()
        openDemo(app)
        XCTAssertTrue(key.waitForExistence(timeout: 60))
        XCTAssertTrue(value(key).hasPrefix("G major"), "the choice is still there after a restart: \(value(key))")
    }

    /// A tap in the notes moves the playhead, a drag moves the view.
    func testTouchingTheNotes() {
        let app = open("-demo")
        openDemo(app)
        XCTAssertTrue(app.buttons["key"].waitForExistence(timeout: 60))
        let notes = app.otherElements["notes"].firstMatch, time = app.staticTexts["time"]
        let start = value(time)
        notes.coordinate(withNormalizedOffset: CGVector(dx: 0.8, dy: 0.5)).tap()
        let there = value(time)
        XCTAssertNotEqual(there, start)
        notes.swipeLeft()
        XCTAssertEqual(value(time), there, "a drag leaves the playhead alone")
        notes.coordinate(withNormalizedOffset: CGVector(dx: 0.8, dy: 0.5)).tap()
        XCTAssertNotEqual(value(time), there, "and shows a later part")
    }

    func testTempo() {
        let app = open("-demo")
        openDemo(app)
        let tempo = app.buttons["tempo"]
        XCTAssertTrue(tempo.waitForExistence(timeout: 60))
        XCTAssertTrue(value(tempo).contains("BPM"), value(tempo))
        tempo.tap()
        let number = app.staticTexts["tempo-value"]
        XCTAssertTrue(number.waitForExistence(timeout: 40))
        let heard = number.label
        app.buttons["Half"].firstMatch.tap()
        func bpm(_ text: String) -> Double { Double(text.filter(\.isNumber)) ?? 0 }
        XCTAssertEqual(bpm(number.label), bpm(heard) / 2, accuracy: 1)
        XCTAssertTrue(app.staticTexts["The beats follow your singing."].exists)
        picture("tempo")
        app.buttons["Done"].firstMatch.tap()
        XCTAssertTrue(tempo.waitForExistence(timeout: 40))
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
        let before = value(app.staticTexts["time"].firstMatch)
        solfege.tap()
        waitForMusic(app, since: before, "a tap on a style plays it")
        XCTAssertTrue(solfege.isSelected)
        let made = expectation(for: NSPredicate(format: "value != 'Being made'"), evaluatedWith: solfege)
        wait(for: [made], timeout: 30)
        // On a slow machine the short song may have ended by now.
        let play = app.buttons["play"]
        if play.label == "Pause" { play.tap() }
        picture("styles")
        let mute = app.buttons["Mute High"]
        XCTAssertTrue(reach(app, mute).isHittable)
        mute.tap()
        XCTAssertTrue(mute.isSelected)
        picture("voices")
        app.buttons["share"].firstMatch.tap()
        app.buttons["Export"].firstMatch.tap()
        let m4a = app.buttons["export-m4a"]
        XCTAssertTrue(m4a.waitForExistence(timeout: 40))
        picture("export")
        m4a.tap()
        waitForShareSheet(app)
        picture("export-share")
    }

    /// E05: a whole group from one voice, with an improvised line and a beat.
    func testAcapella() {
        let app = open("-demo")
        openDemo(app)
        XCTAssertTrue(app.buttons["style-pop-pentatonic"].waitForExistence(timeout: 60))
        let group = reach(app, app.buttons["style-full-acapella"].firstMatch)
        group.tap()
        XCTAssertTrue(group.isSelected)
        picture("acapella")
        let adLib = reach(app, app.switches["ad-lib"].firstMatch)
        adLib.switches.firstMatch.exists ? adLib.switches.firstMatch.tap() : adLib.tap()
        let roll = app.buttons["re-roll"].firstMatch
        reach(app, roll).tap()
        reach(app, app.buttons["beatbox"].firstMatch).tap()
        app.buttons["Doo-Wop Swing"].firstMatch.tap()
        XCTAssertEqual(value(app.buttons["beatbox"].firstMatch), "Doo-Wop Swing")
        picture("extras")
        XCTAssertTrue(reach(app, app.buttons["Mute Bass"].firstMatch).exists)
        XCTAssertTrue(reach(app, app.buttons["Mute Beatbox"].firstMatch).isHittable)
        picture("acapella-voices")
    }

    /// E09: record over the music, edit the clip, take it back.
    func testTracks() {
        let app = open("-demo", "-demo-microphone")
        openDemo(app)
        XCTAssertTrue(app.buttons["style-pop-pentatonic"].waitForExistence(timeout: 60))
        app.buttons["Tracks"].firstMatch.tap()
        let add = app.buttons["add-track"].firstMatch
        XCTAssertTrue(add.waitForExistence(timeout: 40))
        picture("tracks-empty")
        add.tap()
        app.buttons["Record"].firstMatch.tap()
        let stop = app.buttons["stop"].firstMatch
        XCTAssertTrue(stop.waitForExistence(timeout: 20))
        picture("overdub")
        Thread.sleep(forTimeInterval: 9)
        stop.tap()
        let part = app.buttons["track-Part 1"].firstMatch
        XCTAssertTrue(part.waitForExistence(timeout: 20), "the recording has a track of its own")
        let clip = app.buttons["clip"].firstMatch
        XCTAssertTrue(clip.waitForExistence(timeout: 40))
        clip.tap()
        XCTAssertTrue(app.buttons["clip-Later"].waitForExistence(timeout: 40))
        let before = clip.label
        app.buttons["clip-Later"].firstMatch.tap()
        XCTAssertNotEqual(clip.label, before)
        picture("tracks")
        app.buttons["undo"].firstMatch.tap()
        XCTAssertEqual(clip.label, before)
        app.buttons["loop"].firstMatch.tap()
        XCTAssertTrue(app.buttons["loop"].firstMatch.isSelected)
        app.buttons["Voice"].firstMatch.tap()
        XCTAssertTrue(app.otherElements["notes"].firstMatch.waitForExistence(timeout: 40))
    }

    /// E10: a beat, an instrument with its piano roll, and a harmony note on another pitch.
    func testBeatsAndInstruments() {
        let app = open("-demo")
        openDemo(app)
        XCTAssertTrue(app.buttons["style-pop-pentatonic"].waitForExistence(timeout: 60))
        let notes = app.buttons["harmony-notes"].firstMatch
        waitForVoices(app)
        reach(app, notes).tap()
        let next = app.buttons["roll-Next"].firstMatch
        XCTAssertTrue(next.waitForExistence(timeout: 40))
        next.tap()
        let roll = app.otherElements["piano-roll"].firstMatch, before = value(roll)
        app.buttons["roll-Up"].firstMatch.tap()
        let moved = expectation(for: NSPredicate { _, _ in MainActor.assumeIsolated { self.value(roll) != before } }, evaluatedWith: roll)
        wait(for: [moved], timeout: 30)
        picture("harmony-notes")
        app.buttons["Done"].firstMatch.tap()
        app.buttons["Tracks"].firstMatch.tap()
        let add = app.buttons["add-track"].firstMatch
        XCTAssertTrue(add.waitForExistence(timeout: 40))
        add.tap()
        app.buttons["Beat"].firstMatch.tap()
        let step = app.buttons["step-0-3"].firstMatch
        XCTAssertTrue(step.waitForExistence(timeout: 20))
        XCTAssertEqual(value(step), "Off")
        step.tap()
        XCTAssertEqual(value(step), "On")
        picture("beat")
        add.tap()
        app.buttons["Instrument"].firstMatch.tap()
        app.buttons["Piano"].firstMatch.tap()
        reach(app, app.buttons["open-roll"].firstMatch).tap()
        let place = app.buttons["roll-Add at playhead"].firstMatch
        XCTAssertTrue(place.waitForExistence(timeout: 40))
        place.tap()
        XCTAssertEqual(value(app.otherElements["piano-roll"].firstMatch), "1 notes")
        picture("piano-roll")
    }

    /// E08: the song on paper, and the way into other programs.
    func testScoreAndPrograms() {
        let app = open("-demo")
        openDemo(app)
        waitForVoices(app)
        app.buttons["Score"].firstMatch.tap()
        let bar = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Bar 1.'")).firstMatch
        XCTAssertTrue(bar.waitForExistence(timeout: 40))
        picture("score")
        app.buttons["share"].firstMatch.tap()
        app.buttons["Export"].firstMatch.tap()
        XCTAssertTrue(app.buttons["export-m4a"].waitForExistence(timeout: 40))
        app.swipeUp()
        picture("export-notes")
        reach(app, app.buttons["export-pdf"].firstMatch).tap()
        waitForShareSheet(app)
    }

    /// Tune and effects are chosen by ear: a tap turns them on and starts the music.
    func testEffects() {
        let app = open("-demo")
        openDemo(app)
        let chip = app.buttons["effects"]
        XCTAssertTrue(chip.waitForExistence(timeout: 60))
        XCTAssertEqual(value(chip), "Effects")
        chip.tap()
        let gentle = app.buttons["Gentle"].firstMatch
        XCTAssertTrue(gentle.waitForExistence(timeout: 40))
        gentle.tap()
        XCTAssertTrue(app.sliders["Tune strength"].waitForExistence(timeout: 40))
        let hall = app.buttons["effect-great-hall"].firstMatch, before = value(app.staticTexts["time"].firstMatch)
        reach(app, hall).tap()
        XCTAssertTrue(app.sliders["Size"].waitForExistence(timeout: 40))
        XCTAssertTrue(hall.isSelected)
        waitForMusic(app, since: before, "the music plays")
        app.sliders["Amount"].adjust(toNormalizedSliderPosition: 0.9)
        picture("effects")
        let harmonies = app.buttons["Harmonies"].firstMatch
        XCTAssertTrue(harmonies.isHittable, "it stays in view while the cards scroll")
        harmonies.tap()
        XCTAssertFalse(hall.isSelected, "the harmonies have their own")
        reach(app, app.buttons["effect-old-radio"].firstMatch).tap()
        picture("effects-harmonies")
        // A second tap turns an effect off again.
        let radio = app.buttons["effect-old-radio"].firstMatch
        XCTAssertTrue(radio.isSelected)
        reach(app, radio).tap()
        wait(for: [expectation(for: NSPredicate(format: "isSelected == false"), evaluatedWith: radio)], timeout: 40)
        reach(app, radio).tap()
        wait(for: [expectation(for: NSPredicate(format: "isSelected == true"), evaluatedWith: radio)], timeout: 40)
        app.buttons["Done"].firstMatch.tap()
        XCTAssertTrue(chip.waitForExistence(timeout: 40))
        XCTAssertEqual(value(chip), "Effects, 3 on")
        app.terminate()
        app.launchArguments = ["-keep"]
        app.launch()
        openDemo(app)
        XCTAssertTrue(chip.waitForExistence(timeout: 60))
        XCTAssertEqual(value(chip), "Effects, 3 on", "the sound is still there after a restart")
    }

    /// The file window lies over the sheet for the chords, which must still be there afterwards.
    func testPickingSoundsInTheStudio() {
        let app = open("-demo", "-file-to-import")
        openDemo(app)
        let chip = app.buttons["chords"]
        XCTAssertTrue(chip.waitForExistence(timeout: 60))
        chip.tap()
        XCTAssertTrue(app.buttons["progression-1"].waitForExistence(timeout: 40))
        app.buttons["Song"].firstMatch.tap()
        XCTAssertTrue(app.buttons["pick-song"].waitForExistence(timeout: 40))
        app.buttons["pick-song"].tap()
        chooseOnlyWords(app)
        app.buttons["pick-song"].tap()
        choose(app)
        XCTAssertTrue(app.switches["Play the song too"].firstMatch.waitForExistence(timeout: 120), "the song is read, and the sheet is still open")
        picture("chords-song-picked")
        app.buttons["Done"].firstMatch.tap()

        // The Studio tells about failures itself again, and a sound becomes a track.
        app.buttons["Tracks"].firstMatch.tap()
        let add = app.buttons["add-track"].firstMatch
        XCTAssertTrue(add.waitForExistence(timeout: 40))
        add.tap()
        app.buttons["Import a sound"].firstMatch.tap()
        chooseOnlyWords(app)
        add.tap()
        app.buttons["Import a sound"].firstMatch.tap()
        choose(app)
        let track = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'My idea'")).firstMatch
        XCTAssertTrue(track.waitForExistence(timeout: 60))
        XCTAssertTrue(add.isHittable, "the file window is gone")
        picture("tracks-imported")
    }

    /// E04: chords above the notes. One of them is replaced, another progression is chosen, and both choices stay.
    func testChords() {
        let app = open("-demo")
        openDemo(app)
        let first = app.buttons["chord-0"]
        XCTAssertTrue(first.waitForExistence(timeout: 60))
        XCTAssertEqual(first.label, "C major")
        picture("chord-lane")
        // At its front, because the middle of a long chord belongs to a later bar.
        first.coordinate(withNormalizedOffset: CGVector(dx: 0.04, dy: 0.5)).tap()
        let name = app.staticTexts["chord-name"]
        XCTAssertTrue(name.waitForExistence(timeout: 40))
        picture("chord")
        let minor = app.collectionViews.buttons["A minor"].firstMatch
        reach(app, minor).tap()
        XCTAssertEqual(name.label, "A minor")
        app.buttons["Done"].firstMatch.tap()
        backToTheStart(app)
        XCTAssertTrue(first.waitForExistence(timeout: 40))
        XCTAssertEqual(first.label, "A minor")
        XCTAssertEqual(value(first), "your choice")
        let chip = app.buttons["chords"]
        XCTAssertEqual(value(chip), "Chords, Melody")
        chip.tap()
        let second = app.buttons["progression-1"]
        XCTAssertTrue(second.waitForExistence(timeout: 40))
        second.tap()
        XCTAssertTrue(second.isSelected)
        picture("chords")
        app.buttons["Song"].firstMatch.tap()
        XCTAssertTrue(app.buttons["pick-song"].waitForExistence(timeout: 40))
        picture("chords-song")
        app.buttons["Done"].firstMatch.tap()
        backToTheStart(app)
        XCTAssertTrue(first.waitForExistence(timeout: 40))
        XCTAssertEqual(first.label, "A minor", "a chosen chord stays with another progression")
    }
}
