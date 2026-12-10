import XCTest
import SwingKit
@testable import SwingThrough

final class MetricPresentationTests: XCTestCase {

    private let measured = MeasurementQuality(confidence: 0.9, coverage: 0.9, provenance: .measured)

    private func metric(_ id: MetricID, _ value: Double, plusMinus: Double? = nil,
                        provenance: MeasurementProvenance = .measured) -> MetricValue {
        MetricValue(MetricCatalog.definition(id)!, value: value,
                    quality: MeasurementQuality(confidence: 0.9, coverage: 0.9, provenance: provenance),
                    error: plusMinus.map { MeasurementError(plusMinus: $0, basis: .validationTolerance) })
    }

    private func report(view: CaptureView = .downTheLine, metrics: [MetricValue],
                        score: SwingScore) -> SwingReport {
        SwingReport(
            club: "7 Iron", view: view, duration: 2, frameRate: 30, frames: [], checkpoints: [],
            plane: PlaneAnalysis(basePlaneAngle: 60, deviationByPosition: [:], stateByPosition: [:]),
            sequence: .init(peaks: []), pelvisDOF: [:], chestDOF: [:],
            metrics: metrics, markers: [], score: score)
    }

    // MARK: - ± and verdict captions

    func testPlusMinusText() {
        XCTAssertEqual(MetricPresentation.plusMinus(metric(.shoulderTurnP4, 92, plusMinus: 8)), "±8°")
        XCTAssertEqual(MetricPresentation.plusMinus(metric(.tempoRatio, 3, plusMinus: 0.42)), "±0.4")
        XCTAssertNil(MetricPresentation.plusMinus(metric(.pelvisThrustP7, 1)))
        XCTAssertNil(MetricPresentation.plusMinus(metric(.shoulderTurnP4, 4, plusMinus: 8, provenance: .unavailable)))
    }

    func testVerdictCaptionOnlyForBorderline() {
        XCTAssertEqual(MetricPresentation.verdictCaption(metric(.shoulderTurnP4, 80, plusMinus: 8)),
                       "Just under the ideal band, but within the ±8° this can measure — not a confirmed fault.")
        XCTAssertNotNil(MetricPresentation.verdictCaption(metric(.tempoRatio, 3.5, plusMinus: 0.4)))
        XCTAssertNil(MetricPresentation.verdictCaption(metric(.shoulderTurnP4, 95, plusMinus: 8)))
        XCTAssertNil(MetricPresentation.verdictCaption(metric(.shoulderTurnP4, 60, plusMinus: 8)))
    }

    // MARK: - Tour reference

    private func referenceSet() -> ProReferenceSet {
        ProReferenceSet(source: "test", generated: Date(timeIntervalSince1970: 0), minimumSwings: 10, ranges: [
            ReferenceRange(metric: .shoulderTurnP4, view: .downTheLine, cohort: .all,
                           min: 80, max: 110, typicalLow: 91, typicalHigh: 97, median: 94, swingCount: 24),
        ])
    }

    func testReferenceLookupAndCaption() throws {
        let turn = metric(.shoulderTurnP4, 92, plusMinus: 8)
        let r = report(metrics: [turn], score: SwingScore(total: 80, components: []))
        let lookup = try XCTUnwrap(MetricPresentation.reference(for: turn, in: r, set: referenceSet()))
        XCTAssertEqual(MetricPresentation.referenceCaption(lookup, unit: turn.unit), "Tour typical 91–97° · 24 swings")
        let fill = MetricPresentation.fill(lookup.range.typicalZone, on: turn)   // display 0…140
        XCTAssertEqual(fill.lowerBound, 0.65, accuracy: 1e-9)
        XCTAssertEqual(fill.upperBound, 97.0 / 140, accuracy: 1e-9)

        let pooled = ReferenceLookup(range: lookup.range, requestedCohort: .women)
        XCTAssertEqual(MetricPresentation.referenceCaption(pooled, unit: "°"),
                       "Tour typical 91–97° · all tour swings, 24 swings")
    }

    func testNoReferenceWithoutASetOrForAWithheldMetric() {
        let turn = metric(.shoulderTurnP4, 92)
        let r = report(metrics: [turn], score: SwingScore(total: 80, components: []))
        XCTAssertNil(MetricPresentation.reference(for: turn, in: r, set: nil))
        let withheld = metric(.shoulderTurnP4, 4, provenance: .unavailable)
        XCTAssertNil(MetricPresentation.reference(for: withheld, in: r, set: referenceSet()))
        XCTAssertNil(MetricPresentation.reference(for: metric(.hipTurnP4, 45), in: r, set: referenceSet()))
    }

    // MARK: - What cost points

    func testPointsLostRows() {
        let plane = metric(.swingPlaneP5, 4.2)
        let tempo = metric(.tempoRatio, 3.6)
        let score = SwingScore(total: 74, components: [
            .init(label: "Sequence", score: 0.75, weight: 0.3, metricIDs: []),
            .init(label: "Plane", score: 0.4, weight: 0.25, metricIDs: [.swingPlaneP5]),
            .init(label: "Turn / 6DOF", score: 1.0, weight: 0.2, metricIDs: [.shoulderTurnP4]),
            .init(label: "Tempo", score: 0.8, weight: 0.1, metricIDs: [.tempoRatio]),
        ], availability: .available)
        let rows = MetricPresentation.pointsLostRows(report(metrics: [plane, tempo], score: score))
        XCTAssertEqual(rows, [
            .init(label: "Plane", points: "−15", detail: "Swing Plane +4.2°"),
            .init(label: "Sequence", points: "−8", detail: "Downswing peak order"),
            .init(label: "Tempo", points: "−2", detail: "Tempo 3.6:1"),
        ])
    }

    func testNoPointsLostRowsForAWithheldScore() {
        let score = SwingScore(total: 30, components: [.init(label: "Plane", score: 0, weight: 1)],
                               availability: .insufficientData)
        XCTAssertTrue(MetricPresentation.pointsLostRows(report(metrics: [], score: score)).isEmpty)
    }

    func testValueTextSignsZeroCenteredMetrics() {
        XCTAssertEqual(MetricPresentation.valueText(metric(.swingPlaneP5, 4.2)), "+4.2°")
        XCTAssertEqual(MetricPresentation.valueText(metric(.swingPlaneP5, -3)), "-3°")
        XCTAssertEqual(MetricPresentation.valueText(metric(.shoulderTurnP4, 92)), "92°")
    }

    // MARK: - Goal resolution by stable id

    func testGoalResolvesByIDBeforeLabel() {
        let goal = CoachGoal(priority: 1, title: "t", detail: "d", metricLabel: "Turn",
                             current: "", target: "", drill: "", drillDetail: "", metricID: .hipTurnP4)
        let r = report(metrics: [metric(.shoulderTurnP4, 92), metric(.hipTurnP4, 30)],
                       score: SwingScore(total: 80, components: []))
        // "Turn" alone would label-match Shoulder Turn first; the id picks Hip Turn.
        XCTAssertEqual(SwingComparison.metric(for: goal, in: r)?.metricID, .hipTurnP4)
    }
}
