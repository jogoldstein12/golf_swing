// The measurement detail sheet, the share card and the progress screen, driven end to
// end. Each test also keeps a screenshot, so a CI run's `screens` artifact is a visual
// tour of the app that can be reviewed without a simulator.
import XCTest

final class FeatureTourUITests: XCTestCase {

    override func setUp() {
        continueAfterFailure = false
    }

    private func launch(_ environment: [String: String] = [:]) -> XCUIApplication {
        let app = XCUIApplication()
        for (key, value) in environment { app.launchEnvironment[key] = value }
        app.launch()
        return app
    }

    /// Keeps a named screenshot on the result bundle whether the test passes or fails.
    private func keepScreenshot(_ name: String, of app: XCUIApplication) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    private func element(_ identifier: String, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: identifier).firstMatch
    }

    // MARK: - Measurement detail

    /// Every measurement row opens a sheet that says what the number means for this swing.
    func testMeasurementRowOpensItsExplanation() {
        let app = launch(["ST_SCREEN": "analysis", "ST_SCROLL": "metrics"])

        XCTAssertTrue(element("checksLine", in: app).waitForExistence(timeout: 20),
                      "the measurements block should lead with the checks tally")
        let row = app.buttons["metricRow"].firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 10))
        // ST_SCROLL settles the measurements under the header a beat after launch.
        let hittable = expectation(for: NSPredicate(format: "isHittable == true"), evaluatedWith: row)
        wait(for: [hittable], timeout: 10)
        Thread.sleep(forTimeInterval: 1.5)   // let the scroll spring come to rest
        keepScreenshot("03-measurements", of: app)
        row.tap()

        XCTAssertTrue(element("metricReading", in: app).waitForExistence(timeout: 10),
                      "the sheet should explain the reading in words")
        XCTAssertTrue(app.buttons["closeMetricDetail"].exists)
        // The demo's first measurement is its steep plane: out of range, so it carries a drill.
        XCTAssertTrue(element("metricDrill", in: app).exists)
        keepScreenshot("04-measurement-detail", of: app)

        app.buttons["closeMetricDetail"].tap()
        XCTAssertTrue(element("metricReading", in: app).waitForNonExistence(timeout: 10))
    }

    // MARK: - Share card

    /// The share sheet previews an image-only card and says what it leaves out.
    func testShareCardPreviewsAnImageOnlyCard() {
        let app = launch(["ST_SCREEN": "analysis"])

        let share = app.buttons["shareSwing"]
        XCTAssertTrue(share.waitForExistence(timeout: 20))
        keepScreenshot("02-analysis", of: app)
        share.tap()

        XCTAssertTrue(element("shareCard", in: app).waitForExistence(timeout: 10))
        XCTAssertTrue(
            app.staticTexts["Image only. Your video, body tracking and location are never included."].exists)
        XCTAssertTrue(element("shareImage", in: app).waitForExistence(timeout: 15),
                      "the card should render to an image that can be shared")
        keepScreenshot("05-share-card", of: app)
    }

    // MARK: - Progress

    /// With a history, progress shows a headline and one trend row per measurement.
    func testProgressShowsTrendsForAHistory() {
        let app = launch(["ST_SCREEN": "progress"])

        XCTAssertTrue(element("progressHeadline", in: app).waitForExistence(timeout: 20))
        XCTAssertTrue(element("progressTrend", in: app).waitForExistence(timeout: 10))
        keepScreenshot("06-progress", of: app)
    }

    /// Home offers progress once there is a swing, and it opens and returns.
    func testHomeOpensProgressAndReturns() {
        let app = launch()

        XCTAssertTrue(app.buttons["swingRow"].firstMatch.waitForExistence(timeout: 20))
        keepScreenshot("01-home", of: app)
        let progress = app.buttons["progress"]
        XCTAssertTrue(progress.waitForExistence(timeout: 5))
        progress.tap()

        XCTAssertTrue(element("progressHeadline", in: app).waitForExistence(timeout: 10))
        app.buttons["progressBack"].tap()
        XCTAssertTrue(app.buttons["swingRow"].firstMatch.waitForExistence(timeout: 10))
    }
}
