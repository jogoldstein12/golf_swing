// Stable metric ids, ± measurement error, error-aware verdicts, and the points-lost
// score breakdown.
import XCTest
@testable import SwingKit

final class MetricCatalogTests: XCTestCase {

    // MARK: - Catalog and ids

    func testIDsAndLabelsAreUnique() {
        XCTAssertEqual(Set(MetricCatalog.all.map(\.id)).count, MetricCatalog.all.count)
        XCTAssertEqual(Set(MetricCatalog.all.map(\.label)).count, MetricCatalog.all.count)
    }

    func testEveryLabelResolvesToItsID() {
        for def in MetricCatalog.all {
            XCTAssertEqual(MetricID(label: def.label), def.id, def.label)
        }
        XCTAssertNil(MetricID(label: "Not A Metric"))
    }

    /// The catalog is now the single source of truth — lock the bands it took over from
    /// MetricsBuilder/PlausibilityGate so a slip can't silently move every score.
    func testBandsMatchTheSwingModel() {
        func def(_ id: MetricID) -> MetricDefinition { MetricCatalog.definition(id)! }
        XCTAssertEqual(def(.swingPlaneP5).ideal, -1.5...1.5)
        XCTAssertEqual(def(.tempoRatio).ideal, 2.7...3.3)
        XCTAssertEqual(def(.shoulderTurnP4).ideal, 85...105)
        XCTAssertEqual(def(.hipTurnP4).ideal, 38...55)
        XCTAssertEqual(def(.spineAngleP1).ideal, 28...40)
        XCTAssertEqual(def(.spineAngleChangeP7).ideal, -4...4)
        XCTAssertEqual(def(.pelvisSwayMax).ideal, 0...2)
        XCTAssertEqual(def(.pelvisThrustP7).ideal, 0...1.5)
        XCTAssertEqual(def(.xFactorP5).ideal, 35...50)
        XCTAssertEqual(PlausibilityGate.envelopes["Shoulder Turn"], 20...150)
        XCTAssertEqual(PlausibilityGate.envelopes["Tempo"], 1.0...6.0)
        XCTAssertEqual(PlausibilityGate.envelopes.count, 6)
        XCTAssertEqual(MetricsBuilder.orientationDependentMetrics,
                       ["Swing Plane", "Shoulder Turn", "Hip Turn", "X-Factor at Transition"])
    }

    /// Tolerances come only from docs/VALIDATION.md; uncharacterised metrics claim none.
    func testOnlyDocumentedMetricsCarryATolerance() {
        let withTolerance = Set(MetricCatalog.all.filter { $0.tolerance != nil }.map(\.id))
        XCTAssertEqual(withTolerance, [.swingPlaneP5, .tempoRatio, .shoulderTurnP4, .hipTurnP4,
                                       .spineAngleP1, .xFactorP5])
    }

    func testMetricValueInfersIDFromLabel() {
        let m = MetricValue(label: "Hip Turn", value: 45, unit: "°", ideal: 38...55, display: 0...90)
        XCTAssertEqual(m.metricID, .hipTurnP4)
        let unknown = MetricValue(label: "Club Speed", value: 90, unit: "mph", ideal: 80...100, display: 0...130)
        XCTAssertNil(unknown.metricID)
    }

    func testLegacyJSONWithoutIDDecodesWithInferredID() throws {
        let legacy = """
        {"label":"Shoulder Turn","value":92,"unit":"°","idealLow":85,"idealHigh":105,
         "displayLow":0,"displayHigh":140,"higherIsBetter":true}
        """
        let m = try JSONDecoder().decode(MetricValue.self, from: Data(legacy.utf8))
        XCTAssertEqual(m.metricID, .shoulderTurnP4)
        XCTAssertNil(m.error)
        XCTAssertNil(m.quality)
    }

    func testNewFieldsRoundTripThroughJSON() throws {
        let m = MetricValue(MetricCatalog.definition(.tempoRatio)!, value: 3.4,
                            quality: MeasurementQuality(confidence: 0.9, coverage: 0.9, provenance: .measured),
                            error: MeasurementError(plusMinus: 0.4, basis: .frameTiming))
        let data = try JSONEncoder().encode(m)
        let json = String(decoding: data, as: UTF8.self)
        XCTAssertTrue(json.contains("\"metricID\":\"tempo_ratio\""), json)
        XCTAssertTrue(json.contains("\"frame_timing\""), json)
        let back = try JSONDecoder().decode(MetricValue.self, from: data)
        XCTAssertEqual(back.metricID, .tempoRatio)
        XCTAssertEqual(back.error, m.error)
        XCTAssertEqual(back.verdict, .borderlineHigh)
    }

    func testUnknownFutureIDStillDecodes() throws {
        let json = """
        {"metricID":"wrist_hinge_p4","label":"Wrist Hinge","value":80,"unit":"°","idealLow":70,
         "idealHigh":90,"displayLow":0,"displayHigh":120}
        """
        let m = try JSONDecoder().decode(MetricValue.self, from: Data(json.utf8))
        XCTAssertEqual(m.metricID, MetricID("wrist_hinge_p4"))
        XCTAssertNil(m.definition)
    }

    // MARK: - Verdicts

    private func metric(_ value: Double, plusMinus: Double? = nil,
                        provenance: MeasurementProvenance = .measured) -> MetricValue {
        MetricValue(label: "Shoulder Turn", value: value, unit: "°", ideal: 85...105, display: 0...140,
                    higherIsBetter: true,
                    quality: MeasurementQuality(confidence: 0.9, coverage: 0.9, provenance: provenance),
                    error: plusMinus.map { MeasurementError(plusMinus: $0, basis: .validationTolerance) })
    }

    func testVerdictWithinAndOutsideWithoutError() {
        XCTAssertEqual(metric(95).verdict, .within)
        XCTAssertEqual(metric(85).verdict, .within)
        XCTAssertEqual(metric(84.9).verdict, .low)
        XCTAssertEqual(metric(106).verdict, .high)
    }

    func testOutsideByLessThanTheErrorIsBorderline() {
        XCTAssertEqual(metric(80, plusMinus: 8).verdict, .borderlineLow)
        XCTAssertEqual(metric(77, plusMinus: 8).verdict, .borderlineLow)   // exactly at the ±
        XCTAssertEqual(metric(76.9, plusMinus: 8).verdict, .low)
        XCTAssertEqual(metric(110, plusMinus: 8).verdict, .borderlineHigh)
        XCTAssertTrue(metric(110, plusMinus: 8).verdict.isBorderline)
        XCTAssertFalse(metric(110, plusMinus: 8).verdict.isOutside)
    }

    func testWithheldOrNonFiniteValueIsNotJudged() {
        XCTAssertEqual(metric(4.2, provenance: .unavailable).verdict, .notJudged)
        XCTAssertEqual(metric(.nan).verdict, .notJudged)
    }

    func testVerdictAgainstAnArbitraryRange() {
        XCTAssertEqual(metric(95, plusMinus: 8).verdict(against: 100...110), .borderlineLow)
        XCTAssertEqual(metric(95).verdict(against: 100...110), .low)
    }

    // MARK: - Measurement error attached by the builder

    private let measured = MeasurementQuality(confidence: 0.9, coverage: 0.9, provenance: .measured)

    func testBuilderAttachesDocumentedTolerance() {
        let turn = MetricsBuilder.metric(.shoulderTurnP4, 92, measured)
        XCTAssertEqual(turn.error, MeasurementError(plusMinus: 8, basis: .validationTolerance))
        XCTAssertEqual(turn.unit, "°")
        XCTAssertEqual(turn.label, "Shoulder Turn")
        // Uncharacterised: no ± is invented.
        XCTAssertNil(MetricsBuilder.metric(.spineAngleChangeP7, 3, measured).error)
        XCTAssertNil(MetricsBuilder.metric(.pelvisThrustP7, 1, measured).error)
    }

    func testEstimatesCarryNoTolerance() {
        let inferred = MeasurementQuality(confidence: 0.4, coverage: 0.9, provenance: .inferred)
        XCTAssertNil(MetricsBuilder.metric(.shoulderTurnP4, 92, inferred).error)
    }

    func testTempoErrorPropagatesFrameTiming() {
        // 30 fps, 0.75 s back / 0.25 s down → 3:1 ± 3·√((1/30/0.75)² + (1/30/0.25)²) ≈ 0.42.
        let e = MetricsBuilder.tempoError(ratio: 3, backswing: 0.75, downswing: 0.25, frameInterval: 1.0 / 30)
        XCTAssertEqual(e, 0.4216, accuracy: 0.001)
        // Higher frame rate → tighter.
        XCTAssertLessThan(MetricsBuilder.tempoError(ratio: 3, backswing: 0.75, downswing: 0.25,
                                                    frameInterval: 1.0 / 120), 0.11)
    }

    func testTempoMetricUsesFrameTimingWhenFramesExist() {
        let frames = (0..<40).map { PoseFrame(time: Double($0) / 30, j3: [:], j2: [:]) }
        let input = MetricsBuilder.Inputs(
            view: .faceOn, frames: frames,
            timing: SwingTiming(checkpoints: [], handedness: .right,
                                tempoBackswingSeconds: 0.75, tempoDownswingSeconds: 0.25),
            plane: PlaneAnalysis(basePlaneAngle: 0, deviationByPosition: [:], stateByPosition: [:]),
            pelvisDOF: [:], chestDOF: [:], sequence: .init(peaks: []))
        let tempo = MetricsBuilder.metrics(input).first { $0.metricID == .tempoRatio }
        XCTAssertEqual(tempo?.error?.basis, .frameTiming)
        XCTAssertEqual(tempo?.error?.plusMinus ?? 0, 0.4216, accuracy: 0.001)
    }

    func testOrientationDegradeDropsTheTolerance() {
        let turn = MetricsBuilder.metric(.shoulderTurnP4, 92, measured)
        let tempo = MetricsBuilder.metric(.tempoRatio, 3, measured)
        let out = MetricsBuilder.degradeForOrientation([turn, tempo], orientationConfidence: 0.5)
        XCTAssertEqual(out[0].quality?.provenance, .inferred)
        XCTAssertNil(out[0].error)
        XCTAssertNotNil(out[1].error, "orientation-independent metric keeps its ±")
    }

    func testPlausibilityGateDropsTheToleranceOfAWithheldValue() {
        let impossible = MetricsBuilder.metric(.shoulderTurnP4, 4.2, measured)
        let quality = ReportQuality(twoDCoverage: 1, threeDCoverage: 1, checkpointConfidence: 1,
                                    orientationConfidence: 0.9, planeBasis: nil)
        let gated = PlausibilityGate.apply(metrics: [impossible], quality: quality)
        XCTAssertEqual(gated.metrics[0].quality?.provenance, .unavailable)
        XCTAssertNil(gated.metrics[0].error)
        XCTAssertEqual(gated.metrics[0].verdict, .notJudged)
        XCTAssertEqual(gated.quality.orientationConfidence, PlausibilityGate.implausibleOrientationConfidence)
    }

    // MARK: - Points lost

    func testPointsLostSumToTheShortfall() {
        let score = SwingScore(total: 79, components: [
            .init(label: "Sequence", score: 1.0, weight: 0.3),
            .init(label: "Plane", score: 0.4, weight: 0.25),
            .init(label: "Turn / 6DOF", score: 0.9, weight: 0.2),
            .init(label: "Posture", score: 0.98, weight: 0.15),
            .init(label: "Tempo", score: 0.9, weight: 0.1),
        ], availability: .available)
        let lost = score.components.reduce(0) { $0 + $1.pointsLost }
        let unrounded = score.components.reduce(0) { $0 + $1.score * $1.weight } * 100
        XCTAssertEqual(lost, 100 - unrounded, accuracy: 1e-9)

        // Biggest loser first; Sequence (0 lost) and Posture (0.3 lost) are dropped.
        XCTAssertEqual(score.pointLosers.map(\.label), ["Plane", "Turn / 6DOF", "Tempo"])
        XCTAssertEqual(score.pointLosers[0].pointsLost, 15, accuracy: 1e-9)
    }

    func testUnavailableScoreHasNoPointLosers() {
        let score = SwingScore(total: 40, components: [.init(label: "Plane", score: 0.1, weight: 1)],
                               availability: .insufficientData)
        XCTAssertTrue(score.pointLosers.isEmpty)
    }

    func testScoreComponentsRecordTheirMetrics() {
        let input = MetricsBuilder.Inputs(
            view: .downTheLine, frames: [],
            timing: SwingTiming(checkpoints: [], handedness: .right,
                                tempoBackswingSeconds: 0, tempoDownswingSeconds: 0),
            plane: PlaneAnalysis(basePlaneAngle: 0, deviationByPosition: [:], stateByPosition: [:]),
            pelvisDOF: [:], chestDOF: [:], sequence: .init(peaks: []))
        let metrics = [
            MetricsBuilder.metric(.swingPlaneP5, 3, measured),
            MetricsBuilder.metric(.shoulderTurnP4, 92, measured),
            MetricValue(MetricCatalog.definition(.hipTurnP4)!, value: 4,
                        quality: MeasurementQuality(confidence: 0.1, coverage: 1, provenance: .unavailable)),
            MetricsBuilder.metric(.spineAngleP1, 34, measured),
            MetricsBuilder.metric(.tempoRatio, 3, measured),
        ]
        let quality = ReportQuality(twoDCoverage: 1, threeDCoverage: 1, checkpointConfidence: 1,
                                    orientationConfidence: 1, planeBasis: .shaftDetected)
        let score = MetricsBuilder.score(input, metrics: metrics, quality: quality)
        func ids(_ label: String) -> [MetricID]? { score.components.first { $0.label == label }?.metricIDs }
        XCTAssertEqual(ids("Plane"), [.swingPlaneP5])
        XCTAssertEqual(ids("Turn / 6DOF"), [.shoulderTurnP4], "a withheld hip turn did not contribute")
        XCTAssertEqual(ids("Posture"), [.spineAngleP1])
        XCTAssertEqual(ids("Tempo"), [.tempoRatio])
    }

    // MARK: - Goals carry their metric id

    func testRuleBasedGoalsCarryMetricIDs() async throws {
        var report = SwingReport(
            club: "7 Iron", view: .downTheLine, duration: 2, frameRate: 30, frames: [], checkpoints: [],
            plane: PlaneAnalysis(basePlaneAngle: 60, deviationByPosition: [:], stateByPosition: [:]),
            sequence: .init(peaks: []), pelvisDOF: [.p7: SixDOF(thrust: 2.4)], chestDOF: [:],
            metrics: [MetricsBuilder.metric(.tempoRatio, 2.1, measured)], markers: [],
            score: SwingScore(total: 70, components: [.init(label: "Tempo", score: 0.5, weight: 1)],
                              availability: .available))
        report.metrics.append(MetricsBuilder.metric(.pelvisThrustP7, 2.4, measured))
        let plan = try await RuleBasedCoach().coach(report, context: CoachingContext())
        XCTAssertEqual(plan.goals.first { $0.metricLabel == "Pelvis thrust at P7" }?.metricID, .pelvisThrustP7)
        XCTAssertEqual(plan.goals.first { $0.metricLabel == "Tempo" }?.metricID, .tempoRatio)
    }

    func testOverlayResolvesByIDAndNeverResurrectsAWithheldMetric() {
        let goal = CoachGoal(priority: 1, title: "t", detail: "d", metricLabel: "Shoulder turn",
                             current: "", target: "", drill: "", drillDetail: "", metricID: .shoulderTurnP4)
        var withheld = MetricsBuilder.metric(.shoulderTurnP4, 4, measured)
        withheld.quality = MeasurementQuality(confidence: 0.1, coverage: 1, provenance: .unavailable)
        let report = SwingReport(
            club: "7 Iron", view: .downTheLine, duration: 2, frameRate: 30, frames: [], checkpoints: [],
            plane: PlaneAnalysis(basePlaneAngle: 60, deviationByPosition: [:], stateByPosition: [:]),
            sequence: .init(peaks: []), pelvisDOF: [:], chestDOF: [:],
            metrics: [withheld], markers: [], score: SwingScore(total: 0, components: []))
        XCTAssertNil(SwingOverlay.resolveMetric(goal, in: report))

        var clean = report
        clean.metrics = [MetricsBuilder.metric(.shoulderTurnP4, 92, measured)]
        XCTAssertEqual(SwingOverlay.resolveMetric(goal, in: clean)?.metricID, .shoulderTurnP4)
    }
}
