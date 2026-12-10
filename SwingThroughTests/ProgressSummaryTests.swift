import XCTest
import SwingKit
@testable import SwingThrough

final class ProgressSummaryTests: XCTestCase {

    private func swing(_ day: Int, club: String = "7 Iron", view: CaptureView = .downTheLine,
                       score: Int? = 80, _ metrics: [MetricValue]) -> SwingReport {
        MetricDetailTests.report(metrics, club: club, view: view, score: score,
                                 date: Date(timeIntervalSince1970: 1_750_000_000 + Double(day) * 86_400))
    }
    private func m(_ id: MetricID, _ value: Double, provenance: MeasurementProvenance = .measured) -> MetricValue {
        MetricDetailTests.metric(id, value, provenance: provenance)
    }

    func testEmptyHistory() {
        let summary = ProgressSummary.make(reports: [])
        XCTAssertNil(summary.selected)
        XCTAssertTrue(summary.groups.isEmpty)
        XCTAssertEqual(summary.headline, "Record a swing to start tracking progress.")
    }

    func testGroupsByClubAndViewMostSwingsFirst() {
        let reports = [
            swing(0, club: "Driver", []), swing(1, club: "7 Iron", []), swing(2, club: "7 Iron", []),
            swing(3, club: "7 Iron", view: .faceOn, []),
        ]
        let summary = ProgressSummary.make(reports: reports)
        XCTAssertEqual(summary.groups.map(\.id), ["7 Iron|downTheLine", "7 Iron|faceOn", "Driver|downTheLine"])
        XCTAssertEqual(summary.selected?.id, "7 Iron|downTheLine")
        XCTAssertEqual(summary.swingCount, 2)

        let driver = ProgressSummary.make(reports: reports, selection: summary.groups[2])
        XCTAssertEqual(driver.selected?.club, "Driver")
        XCTAssertEqual(driver.swingCount, 1)
        XCTAssertEqual(driver.headline, "One swing so far. Record another to see what's moving.")

        // A selection that no longer exists (its swings were deleted) falls back.
        let gone = ProgressSummary.Group(club: "Putter", view: .faceOn, swings: 1)
        XCTAssertEqual(ProgressSummary.make(reports: reports, selection: gone).selected?.id, "7 Iron|downTheLine")
    }

    func testScoresAreChronologicalAndSkipUnscoredSwings() {
        // Passed newest-first, as the gallery stores them.
        let reports = [swing(3, score: 84, []), swing(2, score: nil, []), swing(1, score: 78, []), swing(0, score: 72, [])]
        let summary = ProgressSummary.make(reports: reports)
        XCTAssertEqual(summary.scores, [72, 78, 84])
        XCTAssertEqual(summary.latestScore, 84)
        XCTAssertEqual(summary.bestScore, 84)
        XCTAssertEqual(summary.formDelta, 6)             // 84 vs 78 (k = 1)
        XCTAssertEqual(summary.headline, "Up 6 over your last swing.")
    }

    func testFormComparesTheLastThreeWithTheThreeBefore() {
        let scores = [70, 72, 74, 80, 82, 84, 90]
        let summary = ProgressSummary.make(reports: scores.enumerated().map { swing($0.offset, score: $0.element, []) })
        XCTAssertEqual(summary.formDelta, 10)            // mean(82,84,90)=85.33 − mean(72,74,80)=75.33
        XCTAssertEqual(summary.headline, "Up 10 over your last 3 swings.")
        XCTAssertEqual(ProgressSummary.recentShift([5]), nil)
        XCTAssertEqual(ProgressSummary.recentShift([80, 70]), -10)
    }

    func testMetricTrendDirections() {
        func plane(_ values: [Double]) -> ProgressSummary.MetricTrend? {
            ProgressSummary.make(reports: values.enumerated().map { swing($0.offset, [m(.swingPlaneP5, $0.element)]) })
                .trends.first { $0.id == .swingPlaneP5 }
        }
        XCTAssertEqual(plane([8, 8, 7, 3, 3, 2.5])?.direction, .improving)
        XCTAssertEqual(plane([8, 8, 7, 3, 3, 2.5])?.caption, "Moving toward ideal · 0 of 6 in range")
        XCTAssertEqual(plane([2, 3, 2, 7, 8, 8])?.direction, .slipping)
        // A wobble smaller than the measurement error averaged over three swings is not a trend.
        XCTAssertEqual(plane([5, 5.5, 5, 5.5, 5, 4.8])?.direction, .steady)
        XCTAssertEqual(plane([6, 4, 1, 0.5, -1])?.direction, .inRange)
        XCTAssertEqual(plane([4])?.direction, .tooFew)
        XCTAssertEqual(plane([4])?.latestText, "+4°")
        XCTAssertNil(plane([]))
    }

    func testWithheldReadingsAreLeftOutOfTrends() {
        let reports = [
            swing(0, [m(.shoulderTurnP4, 70)]),
            swing(1, [m(.shoulderTurnP4, 150, provenance: .unavailable)]),
            swing(2, [m(.shoulderTurnP4, 90)]),
        ]
        let trend = ProgressSummary.make(reports: reports).trends.first { $0.id == .shoulderTurnP4 }
        XCTAssertEqual(trend?.values, [70, 90])
        XCTAssertEqual(trend?.inRangeCount, 1)
    }

    func testFocusNamesTheEarliestRecurringConfirmedFault() {
        // Plane (tier 2) and shoulder turn (tier 5) both recur; plane leads.
        let reports = (0..<5).map { swing($0, [m(.swingPlaneP5, 6), m(.shoulderTurnP4, 60), m(.tempoRatio, 3.0)]) }
        let summary = ProgressSummary.make(reports: reports)
        XCTAssertEqual(summary.focus, "Swing Plane has been outside its ideal band in 5 of your last 5 swings — that's the pattern to work on.")
        XCTAssertEqual(summary.win, "Tempo has been in range 5 swings running.")
    }

    /// On-the-edge readings are not confirmed faults, so they never become "the pattern".
    func testBorderlineReadingsDoNotBecomeTheFocus() {
        let reports = (0..<5).map { swing($0, [m(.shoulderTurnP4, 80)]) }      // 5° under, ±8°
        XCTAssertNil(ProgressSummary.make(reports: reports).focus)
        XCTAssertNil(ProgressSummary.make(reports: reports).win)
        // Two swings are too few to call anything a pattern.
        XCTAssertNil(ProgressSummary.make(reports: (0..<2).map { swing($0, [m(.swingPlaneP5, 6)]) }).focus)
    }

    func testWinStreakEndsAtTheLatestSwing() {
        let values: [Double] = [3.0, 3.0, 3.0, 3.0, 2.0]     // the latest fell out of range
        let reports = values.enumerated().map { swing($0.offset, [m(.tempoRatio, $0.element)]) }
        XCTAssertNil(ProgressSummary.make(reports: reports).win)
    }
}
