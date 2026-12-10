// Then and now: which changes between two swings are real.
import XCTest
import SwingKit
@testable import SwingThrough

final class ThenAndNowContentTests: XCTestCase {

    // MARK: Fixtures

    private func report(metrics: [MetricValue], score: Int? = 80,
                        checkpoints: [(SwingPosition, Double)] = []) -> SwingReport {
        SwingReport(
            club: "7 Iron", view: .downTheLine, duration: 1, frameRate: 30,
            frames: [],
            checkpoints: checkpoints.map { CheckpointMark(position: $0.0, time: $0.1, frameIndex: 0) },
            plane: PlaneAnalysis(basePlaneAngle: 55, deviationByPosition: [:], stateByPosition: [:]),
            sequence: KinematicSequence(peaks: []),
            pelvisDOF: [:], chestDOF: [:],
            metrics: metrics, markers: [],
            score: score.map { SwingScore(total: $0, components: []) }
                ?? SwingScore(total: 0, components: [], availability: .insufficientData),
            coaching: nil)
    }

    private func metric(_ label: String, _ value: Double, ideal: ClosedRange<Double>, unit: String = "°",
                        higherIsBetter: Bool? = nil, error: Double? = nil,
                        provenance: MeasurementProvenance = .measured) -> MetricValue {
        MetricValue(label: label, value: value, unit: unit, ideal: ideal,
                    display: (ideal.lowerBound - 40)...(ideal.upperBound + 40),
                    higherIsBetter: higherIsBetter,
                    quality: MeasurementQuality(confidence: 0.9, coverage: 0.9, provenance: provenance, warnings: []),
                    error: error.map { MeasurementError(plusMinus: $0, basis: .validationTolerance) })
    }

    private func content(now: [MetricValue], then: [MetricValue]) -> ThenAndNowContent {
        ThenAndNowContent.make(now: report(metrics: now), then: report(metrics: then),
                               nowDate: "10 Dec", thenDate: "2 Dec")
    }

    // MARK: Real change or not

    func testAChangeInsideTheCombinedErrorIsNoRealChange() {
        // ±3 on each swing combine to ±4.2: a 4 degree move is not a change.
        let change = ThenAndNowContent.change(now: metric("Turn", 94, ideal: 85...105, error: 3),
                                              then: metric("Turn", 90, ideal: 85...105, error: 3))
        XCTAssertEqual(change.verdict, .same)
        XCTAssertEqual(change.changeText, "+4°")
        XCTAssertEqual(change.note, "Smaller than the ±4.2° two swings can be told apart by.")
    }

    func testAChangeBeyondTheCombinedErrorTowardTheRangeIsBetter() {
        let intoRange = ThenAndNowContent.change(now: metric("Turn", 88, ideal: 85...105, error: 3),
                                                 then: metric("Turn", 78, ideal: 85...105, error: 3))
        XCTAssertEqual(intoRange.verdict, .better)
        XCTAssertEqual(intoRange.thenValue, "78°")
        XCTAssertEqual(intoRange.nowValue, "88°")
        XCTAssertEqual(intoRange.changeText, "+10°")
        XCTAssertEqual(intoRange.note, "Now in range.")

        let closer = ThenAndNowContent.change(now: metric("Turn", 80, ideal: 85...105, error: 3),
                                              then: metric("Turn", 70, ideal: 85...105, error: 3))
        XCTAssertEqual(closer.verdict, .better)
        XCTAssertEqual(closer.note, "Closer to the range.")
    }

    func testAChangeBeyondTheErrorAwayFromTheRangeIsWorse() {
        let out = ThenAndNowContent.change(now: metric("Turn", 112, ideal: 85...105, error: 3),
                                           then: metric("Turn", 100, ideal: 85...105, error: 3))
        XCTAssertEqual(out.verdict, .worse)
        XCTAssertEqual(out.note, "Was in range, now out of it.")

        let further = ThenAndNowContent.change(now: metric("Turn", 60, ideal: 85...105, error: 3),
                                               then: metric("Turn", 75, ideal: 85...105, error: 3))
        XCTAssertEqual(further.verdict, .worse)
        XCTAssertEqual(further.changeText, "-15°")
        XCTAssertEqual(further.note, "Further from the range.")
    }

    func testARealChangeThatStaysInRangeIsNeitherBetterNorWorse() {
        let change = ThenAndNowContent.change(now: metric("Turn", 102, ideal: 85...105, error: 3),
                                              then: metric("Turn", 88, ideal: 85...105, error: 3))
        XCTAssertEqual(change.verdict, .moved)
        XCTAssertEqual(change.note, "Changed, and still in range.")
    }

    func testDirectionalMetricsFollowTheirDirection() {
        let up = ThenAndNowContent.change(now: metric("Speed", 20, ideal: 10...30, higherIsBetter: true, error: 1),
                                          then: metric("Speed", 14, ideal: 10...30, higherIsBetter: true, error: 1))
        XCTAssertEqual(up.verdict, .better)
        XCTAssertEqual(up.note, "Moved the right way.")
        let down = ThenAndNowContent.change(now: metric("Sway", 6, ideal: 0...2, unit: "in", higherIsBetter: false, error: 1),
                                            then: metric("Sway", 3, ideal: 0...2, unit: "in", higherIsBetter: false, error: 1))
        XCTAssertEqual(down.verdict, .worse)
        XCTAssertEqual(down.changeText, "+3in")
        XCTAssertEqual(down.note, "Moved the wrong way.")
    }

    func testWithNoErrorFigureAChangeIsReportedWithACaution() {
        let change = ThenAndNowContent.change(now: metric("Turn", 88, ideal: 85...105),
                                              then: metric("Turn", 80, ideal: 85...105))
        XCTAssertEqual(change.verdict, .better)
        XCTAssertEqual(change.note, "Now in range. No error figure for this one, so treat a small change with care.")
        XCTAssertNil(ThenAndNowContent.combinedError(metric("Turn", 88, ideal: 85...105, error: 3),
                                                     metric("Turn", 80, ideal: 85...105)),
                     "one missing error figure is enough to make the combined error unknown")
    }

    func testIdenticalReadingsAreTheSameWhateverTheError() {
        let change = ThenAndNowContent.change(now: metric("Turn", 90.02, ideal: 85...105),
                                              then: metric("Turn", 90.0, ideal: 85...105))
        XCTAssertEqual(change.verdict, .same)
        XCTAssertEqual(change.changeText, "0")
        XCTAssertEqual(change.note, "The same reading in both swings.")
    }

    func testTempoRatioCarriesNoUnitOnItsChange() {
        let change = ThenAndNowContent.change(now: metric("Tempo", 3.0, ideal: 2.7...3.3, unit: ":1", error: 0.1),
                                              then: metric("Tempo", 2.4, ideal: 2.7...3.3, unit: ":1", error: 0.1))
        XCTAssertEqual(change.changeText, "+0.6")
        XCTAssertEqual(change.verdict, .better)
    }

    // MARK: The whole comparison

    func testChangesAreOrderedRealOnesFirstAndSummarised() {
        let result = content(
            now: [metric("A", 90, ideal: 85...105, error: 3),      // same
                  metric("B", 112, ideal: 85...105, error: 3),     // worse
                  metric("C", 88, ideal: 85...105, error: 3),      // better
                  metric("D", 102, ideal: 85...105, error: 3)],    // moved
            then: [metric("A", 91, ideal: 85...105, error: 3),
                   metric("B", 100, ideal: 85...105, error: 3),
                   metric("C", 70, ideal: 85...105, error: 3),
                   metric("D", 88, ideal: 85...105, error: 3)])
        XCTAssertEqual(result.changes.map(\.label), ["C", "B", "D", "A"])
        XCTAssertEqual(result.summary, "1 better · 1 worse · 1 changed · 1 no real change")
        XCTAssertTrue(result.notCompared.isEmpty)
    }

    func testAMeasurementWithheldInEitherSwingIsNeverCompared() {
        let result = content(
            now: [metric("Turn", 90, ideal: 85...105, error: 3),
                  metric("Sway", 4, ideal: 0...2, unit: "in", provenance: .unavailable),
                  metric("Plane", 3, ideal: -2...2, error: 1)],
            then: [metric("Turn", 70, ideal: 85...105, error: 3, provenance: .unavailable),
                   metric("Sway", 1, ideal: 0...2, unit: "in"),
                   metric("Plane", 3.4, ideal: -2...2, error: 1),
                   metric("Old", 5, ideal: 0...10)])
        XCTAssertEqual(result.changes.map(\.label), ["Plane"])
        XCTAssertEqual(result.notCompared, ["Turn", "Sway", "Old"])
        XCTAssertEqual(result.summary, "1 no real change")
    }

    func testNothingInCommonSaysSo() {
        let result = content(now: [], then: [])
        XCTAssertTrue(result.changes.isEmpty)
        XCTAssertEqual(result.summary, "Nothing was measured in both swings.")
    }

    func testScoresAppearOnlyWhenBothSwingsWereScored() {
        let both = ThenAndNowContent.make(now: report(metrics: [], score: 86), then: report(metrics: [], score: 81),
                                          nowDate: "10 Dec", thenDate: "2 Dec")
        XCTAssertEqual(both.thenScore, "81")
        XCTAssertEqual(both.nowScore, "86")
        XCTAssertEqual(both.scoreChange, "+5")
        XCTAssertEqual(both.club, "7 Iron")
        XCTAssertEqual(both.viewText, "Down the line")

        let level = ThenAndNowContent.make(now: report(metrics: [], score: 81), then: report(metrics: [], score: 81),
                                           nowDate: "", thenDate: "")
        XCTAssertEqual(level.scoreChange, "No change")

        let unscored = ThenAndNowContent.make(now: report(metrics: [], score: 86), then: report(metrics: [], score: nil),
                                              nowDate: "", thenDate: "")
        XCTAssertNil(unscored.thenScore)
        XCTAssertNil(unscored.nowScore, "a lone score would read as a comparison")
        XCTAssertNil(unscored.scoreChange)
    }

    func testOnlyCheckpointsFoundInBothSwingsArePaired() {
        let now = report(metrics: [], checkpoints: [(.p1, 0.4), (.p4, 1.3), (.p5, 1.5), (.p7, 1.62), (.p10, 2.2)])
        let then = report(metrics: [], checkpoints: [(.p1, 0.5), (.p4, 1.5), (.p5, 1.7), (.p7, .nan)])
        let headline = ThenAndNowContent.make(now: now, then: then, nowDate: "", thenDate: "")
        XCTAssertEqual(headline.pairs.map(\.shortName), ["P1", "P4"])
        XCTAssertEqual(headline.pairs.map(\.title), ["Address", "Top"])
        XCTAssertEqual(headline.pairs.map(\.thenTime), [0.5, 1.5])
        XCTAssertEqual(headline.pairs.map(\.nowTime), [0.4, 1.3])

        let all = ThenAndNowContent.make(now: now, then: then, nowDate: "", thenDate: "", selection: .all)
        XCTAssertEqual(all.pairs.map(\.shortName), ["P1", "P4", "P5"])
    }
}
