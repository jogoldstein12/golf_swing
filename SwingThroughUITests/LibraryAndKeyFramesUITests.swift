// The gallery's club filter and sort, the key-frames sheet, and Then and now. The gallery runs over a
// seeded in-memory library (ST_SCREEN=library), so nothing here reads real swings.
import XCTest

final class LibraryAndKeyFramesUITests: XCTestCase {

    override func setUp() {
        continueAfterFailure = false
    }

    private func launch(_ screen: String) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchEnvironment["ST_SCREEN"] = screen
        app.launch()
        return app
    }

    private func keepScreenshot(_ name: String, of app: XCUIApplication) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    private func element(_ identifier: String, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: identifier).firstMatch
    }

    private func waitUntil(_ format: String, _ arguments: Any..., on object: Any, timeout: TimeInterval = 10) {
        let predicate = NSPredicate(format: format, argumentArray: arguments)
        wait(for: [expectation(for: predicate, evaluatedWith: object)], timeout: timeout)
    }

    // MARK: - Gallery

    /// Choosing a club narrows the gallery and its summary; the sort reorders what is shown.
    func testGalleryFiltersByClubAndSortsByScore() {
        let app = launch("library")

        let rows = app.buttons.matching(identifier: "swingRow")
        XCTAssertTrue(rows.firstMatch.waitForExistence(timeout: 20))
        XCTAssertEqual(rows.count, 6, "the seeded gallery has six swings")

        let summary = element("librarySummary", in: app)
        XCTAssertTrue(summary.exists)
        XCTAssertEqual(summary.label, "6 swings · best 86 · average 81")

        let chips = app.buttons.matching(identifier: "clubFilter")
        XCTAssertEqual(chips.count, 4, "All, plus one chip per club")
        let driver = chips.matching(NSPredicate(format: "label BEGINSWITH %@", "Driver")).firstMatch
        XCTAssertEqual(driver.label, "Driver, 2 swings")
        driver.tap()

        waitUntil("count == 2", on: rows)
        waitUntil("label == %@", "2 swings · best 84 · average 82", on: summary)
        // Newest first: yesterday's 79 leads the older 84.
        XCTAssertTrue(rows.element(boundBy: 0).label.contains("79"), rows.element(boundBy: 0).label)

        let sort = app.buttons["librarySort"]
        XCTAssertEqual(sort.label, "Sorted by newest")
        sort.tap()
        waitUntil("label == %@", "Sorted by best score", on: sort)
        waitUntil("label CONTAINS %@", "84", on: rows.element(boundBy: 0))
        keepScreenshot("11-library", of: app)

        chips.matching(NSPredicate(format: "label BEGINSWITH %@", "All")).firstMatch.tap()
        waitUntil("count == 6", on: rows)
        XCTAssertTrue(rows.element(boundBy: 0).label.contains("86"), "best score leads the whole gallery")
    }

    // MARK: - Key frames

    /// The sheet shows the four headline checkpoints as stills, offers every checkpoint,
    /// and a tapped frame returns to the analysis.
    func testKeyFramesShowStillsAndJumpToACheckpoint() {
        let app = launch("analysis")

        let open = app.buttons["keyFrames"]
        XCTAssertTrue(open.waitForExistence(timeout: 20))
        open.tap()
        XCTAssertTrue(element("keyFramesSheet", in: app).waitForExistence(timeout: 10))
        // Matched by a phrase: XCUITest can't look up a label this long by subscript.
        let disclosure = app.staticTexts.matching(
            NSPredicate(format: "label CONTAINS %@", "it does include stills from your video")).firstMatch
        XCTAssertTrue(disclosure.exists, "the sheet says a shared image includes video stills")

        // A cell only takes the keyFrameCell identifier once its still has decoded.
        let cells = app.descendants(matching: .any).matching(identifier: "keyFrameCell")
        XCTAssertTrue(cells.firstMatch.waitForExistence(timeout: 30))
        waitUntil("count >= 2", on: cells, timeout: 30)
        XCTAssertTrue(cells.matching(NSPredicate(format: "label BEGINSWITH %@", "Address")).firstMatch.exists)
        XCTAssertTrue(cells.matching(NSPredicate(format: "label BEGINSWITH %@", "Top")).firstMatch.exists)
        XCTAssertTrue(element("shareKeyFrames", in: app).waitForExistence(timeout: 30),
                      "once the four stills are in, they can be shared as one image")
        keepScreenshot("12-key-frames", of: app)

        app.buttons["keyFramesAll"].tap()
        let takeaway = cells.matching(NSPredicate(format: "label BEGINSWITH %@", "Takeaway")).firstMatch
        XCTAssertTrue(takeaway.waitForExistence(timeout: 30), "All adds the checkpoints between the headline four")
        XCTAssertTrue(element("shareKeyFrames", in: app).waitForExistence(timeout: 40),
                      "the export comes back once all ten stills are in")
        keepScreenshot("13-key-frames-all", of: app)

        takeaway.tap()
        XCTAssertTrue(element("keyFramesSheet", in: app).waitForNonExistence(timeout: 10),
                      "a tapped frame closes the sheet and jumps the analysis to it")
        XCTAssertTrue(app.buttons["keyFrames"].waitForExistence(timeout: 5))
    }

    // MARK: - Then and now

    /// The comparison sets both swings' checkpoints side by side and calls a change real
    /// only when it is bigger than the measurements' combined error: here the plane reads
    /// 3.2 degrees better and is still reported as no real change.
    func testThenAndNowShowsBothSwingsAndOnlyRealChanges() {
        let app = launch("compare")

        let summary = element("changeSummary", in: app)
        XCTAssertTrue(summary.waitForExistence(timeout: 20))
        XCTAssertEqual(summary.label, "1 better · 8 no real change")
        XCTAssertEqual(element("scoreChange", in: app).label, "+15")

        // A pair only takes the comparePair identifier once both of its stills are in.
        let pairs = app.descendants(matching: .any).matching(identifier: "comparePair")
        XCTAssertTrue(pairs.firstMatch.waitForExistence(timeout: 30))
        waitUntil("count >= 2", on: pairs, timeout: 40)
        keepScreenshot("18-then-and-now", of: app)

        let rows = app.descendants(matching: .any).matching(identifier: "changeRow")
        for _ in 0..<6 where !(rows.firstMatch.exists && rows.firstMatch.isHittable) {
            app.swipeUp()
        }
        XCTAssertTrue(rows.firstMatch.label.contains("Tempo"), rows.firstMatch.label)
        XCTAssertTrue(rows.firstMatch.label.contains("Now in range."), "the one real change leads the list")
        let plane = rows.matching(NSPredicate(format: "label CONTAINS %@", "Swing Plane")).firstMatch
        XCTAssertTrue(plane.label.contains("Smaller than the ±3.5°"), plane.label)
        keepScreenshot("19-then-and-now-changes", of: app)
    }

    /// From the gallery: a swing with an earlier one of the same club offers the
    /// comparison, and it opens over the analysis.
    func testAnalysisOffersThenAndNowWhenThereIsAnEarlierSwing() {
        let app = launch("library")

        let rows = app.buttons.matching(identifier: "swingRow")
        XCTAssertTrue(rows.firstMatch.waitForExistence(timeout: 20))
        rows.element(boundBy: 0).tap()

        let open = app.buttons["thenAndNow"]
        XCTAssertTrue(open.waitForExistence(timeout: 20), "the newest 7 iron has two earlier 7 irons")
        for _ in 0..<6 where !open.isHittable {
            app.swipeUp()
        }
        open.tap()

        XCTAssertTrue(element("thenAndNowSheet", in: app).waitForExistence(timeout: 10))
        // Every gallery row opens the one bundled swing, so nothing differs.
        XCTAssertEqual(element("changeSummary", in: app).label, "9 no real change")
        app.buttons["closeThenAndNow"].tap()
        XCTAssertTrue(open.waitForExistence(timeout: 10))
    }
}
