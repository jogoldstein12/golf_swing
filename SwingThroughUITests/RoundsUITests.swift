// On the course: the rounds log, starting a round, keeping score and the shot-distance
// reading. The dev screens use an in-memory sample log, so nothing here touches real
// rounds or asks for location.
import XCTest

final class RoundsUITests: XCTestCase {

    override func setUp() {
        continueAfterFailure = false
    }

    private func launch(_ screen: String?) -> XCUIApplication {
        let app = XCUIApplication()
        if let screen { app.launchEnvironment["ST_SCREEN"] = screen }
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

    private func waitForLabel(_ label: String, on element: XCUIElement, timeout: TimeInterval = 5) {
        let matches = expectation(for: NSPredicate(format: "label == %@", label), evaluatedWith: element)
        wait(for: [matches], timeout: timeout)
    }

    /// Three rated rounds estimate an index; a new round opens straight onto its card.
    func testRoundsLogEstimatesAnIndexAndStartsARound() {
        let app = launch("rounds")

        XCTAssertTrue(element("handicapValue", in: app).waitForExistence(timeout: 20),
                      "three complete rated rounds should produce an estimate")
        XCTAssertTrue(app.buttons["roundRow"].firstMatch.exists)
        XCTAssertTrue(element("exportRounds", in: app).exists, "rounds with holes scored can be exported")
        keepScreenshot("07-rounds", of: app)

        app.buttons["startRound"].tap()
        let begin = app.buttons["beginRound"]
        XCTAssertTrue(begin.waitForExistence(timeout: 10))
        keepScreenshot("08-new-round", of: app)
        begin.tap()

        let title = element("holeTitle", in: app)
        XCTAssertTrue(title.waitForExistence(timeout: 10), "the new round's scorecard should open")
        XCTAssertEqual(title.label, "Hole 1")
    }

    /// Keeping score: the first tap records a par, totals follow every tap.
    func testScorecardKeepsScore() {
        let app = launch("scorecard")

        // The sample round is six holes in (27 strokes), so it opens on the 7th, a par 5.
        let title = element("holeTitle", in: app)
        XCTAssertTrue(title.waitForExistence(timeout: 20))
        XCTAssertEqual(title.label, "Hole 7")
        XCTAssertEqual(element("roundGross", in: app).label, "27")

        app.buttons["scorePlus"].tap()
        waitForLabel("5 strokes", on: element("holeGross", in: app))
        waitForLabel("32", on: element("roundGross", in: app))

        app.buttons["scorePlus"].tap()
        waitForLabel("6 strokes", on: element("holeGross", in: app))
        waitForLabel("BOGEY", on: element("scoreName", in: app))

        app.buttons["puttsPlus"].tap()
        waitForLabel("2", on: element("puttsValue", in: app))
        keepScreenshot("09-scorecard", of: app)

        app.buttons["nextHole"].tap()
        waitForLabel("Hole 8", on: title)
    }

    /// A round shares as an image: the preview appears and the share button follows it.
    func testRoundSharesAsAnImage() {
        let app = launch("scorecard")

        let share = app.buttons["shareRound"]
        XCTAssertTrue(share.waitForExistence(timeout: 20), "a round with holes scored can be shared")
        share.tap()

        // A busy CI simulator has taken 18 seconds to bring this sheet up, so the wait is
        // generous; on a quiet one it appears within a second or two.
        let card = element("shareCard", in: app)
        XCTAssertTrue(card.waitForExistence(timeout: 45), "the share sheet opens with its preview")
        XCTAssertTrue(element("shareImage", in: app).waitForExistence(timeout: 30),
                      "the share button appears once the image has rendered")
        XCTAssertTrue(card.label.hasPrefix("Pine Hollow"), "the preview reads out the round, not the swing")
        keepScreenshot("17-round-card", of: app)

        app.buttons["closeShare"].tap()
        XCTAssertTrue(element("holeTitle", in: app).waitForExistence(timeout: 10))
    }

    /// The shot reading shows a distance with its GPS error.
    func testShotDistanceShowsItsError() {
        let app = launch("shot")

        let headline = element("shotHeadline", in: app)
        XCTAssertTrue(headline.waitForExistence(timeout: 20))
        XCTAssertEqual(headline.label, "158")
        XCTAssertTrue(element("shotCaption", in: app).label.hasPrefix("±6 yd"))
        keepScreenshot("10-shot-distance", of: app)
    }

    /// Your game over the seeded season: the figures, the recent-rounds window, and the
    /// rest of the page down to where strokes go.
    func testYourGameShowsFiguresAndNarrowsToRecentRounds() {
        let app = launch("game")

        let average = element("scoringAverage", in: app)
        XCTAssertTrue(average.waitForExistence(timeout: 20))
        XCTAssertEqual(average.label, "88.7")
        XCTAssertEqual(element("gameBasis", in: app).label, "8 rounds · 137 holes")

        app.buttons["gameWindow_last5"].tap()
        waitForLabel("86.0", on: average)
        waitForLabel("5 rounds · 83 holes", on: element("gameBasis", in: app))

        app.buttons["gameWindow_all"].tap()
        waitForLabel("88.7", on: average)
        keepScreenshot("14-game", of: app)

        app.swipeUp()
        XCTAssertTrue(element("fairwaysValue", in: app).waitForExistence(timeout: 5))
        XCTAssertEqual(element("fairwaysValue", in: app).label, "58%")
        keepScreenshot("15-game-greens", of: app)

        let leakLine = element("leakLine", in: app)
        for _ in 0..<6 where !(leakLine.exists && leakLine.isHittable) {
            app.swipeUp()
        }
        XCTAssertTrue(leakLine.exists, "the page should reach where strokes go")
        XCTAssertEqual(leakLine.label, "The most strokes here: holes past bogey, about 3.2 a round.")
        keepScreenshot("16-game-strokes", of: app)
    }

    /// The rounds log reaches Your game, counted from the same rounds, and comes back.
    func testRoundsOpensYourGameAndReturns() {
        let app = launch("rounds")

        let row = app.buttons["yourGame"]
        XCTAssertTrue(row.waitForExistence(timeout: 20))
        row.tap()
        XCTAssertTrue(element("gameTitle", in: app).waitForExistence(timeout: 10))
        XCTAssertEqual(element("gameBasis", in: app).label, "4 rounds · 60 holes")
        XCTAssertFalse(app.buttons["gameWindow_last5"].exists, "four rounds: nothing to narrow")

        app.buttons["gameBack"].tap()
        XCTAssertTrue(app.buttons["startRound"].waitForExistence(timeout: 10))
    }

    /// Home reaches the rounds log and comes back.
    func testHomeOpensRoundsAndReturns() {
        let app = launch(nil)

        let rounds = app.buttons["rounds"]
        XCTAssertTrue(rounds.waitForExistence(timeout: 20))
        rounds.tap()
        XCTAssertTrue(element("roundsTitle", in: app).waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["startRound"].exists)

        app.buttons["roundsBack"].tap()
        XCTAssertTrue(app.staticTexts["Swing Through"].waitForExistence(timeout: 10))
    }
}
