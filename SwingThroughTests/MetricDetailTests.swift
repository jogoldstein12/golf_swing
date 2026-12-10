// The metric detail sheet, checks line and share card are built from these pure values.
import XCTest
import SwingKit
@testable import SwingThrough

final class MetricDetailTests: XCTestCase {

    static func metric(_ id: MetricID, _ value: Double, error: Bool = true,
                       provenance: MeasurementProvenance = .measured, warnings: [String] = []) -> MetricValue {
        let def = MetricCatalog.definition(id)!
        return MetricValue(
            def, value: value,
            quality: MeasurementQuality(confidence: 0.9, coverage: 1, provenance: provenance, warnings: warnings),
            error: error && provenance == .measured
                ? def.tolerance.map { MeasurementError(plusMinus: $0, basis: .validationTolerance) } : nil)
    }

    static func report(_ metrics: [MetricValue], club: String = "7 Iron", view: CaptureView = .downTheLine,
                       score: Int? = 80, date: Date = Date(timeIntervalSince1970: 1_750_000_000),
                       goals: [CoachGoal] = [], inOrder: Bool = true) -> SwingReport {
        let order: [KinematicSequence.Segment] = inOrder ? [.pelvis, .torso, .leadArm, .club] : [.pelvis, .leadArm, .torso, .club]
        let peaks = order.enumerated().map {
            KinematicSequence.Peak(segment: $0.element, time: 0.05 + Double($0.offset) * 0.05, peakDegPerSec: 500)
        }
        return SwingReport(
            date: date, club: club, view: view, duration: 3, frameRate: 60, frames: [], checkpoints: [],
            plane: PlaneAnalysis(basePlaneAngle: 58, deviationByPosition: [:], stateByPosition: [:], basis: .shaftDetected),
            sequence: KinematicSequence(peaks: peaks), pelvisDOF: [:], chestDOF: [:],
            metrics: metrics, markers: [],
            score: SwingScore(total: score ?? 0, components: [], availability: score == nil ? .insufficientData : .available),
            coaching: goals.isEmpty ? nil : CoachingPlan(verdict: "Compact and powerful.", goals: goals, source: .rules))
    }

    // MARK: - Detail

    func testFaultExplainsItselfAndOffersTheDrillForItsSide() {
        let m = Self.metric(.swingPlaneP5, 4.2)
        let detail = MetricDetailContent.make(metric: m, report: Self.report([m]))
        XCTAssertEqual(detail.valueText, "+4.2°")
        XCTAssertEqual(detail.plusMinus, "±2.5°")
        XCTAssertEqual(detail.statusLabel, "Above ideal")
        XCTAssertEqual(detail.tone, .fault)
        XCTAssertEqual(detail.bandText, "Ideal ±1.5°")
        XCTAssertEqual(detail.checkpoint, "Transition · P5")
        XCTAssertEqual(detail.reading, SwingKnowledge.knowledge(.swingPlaneP5)?.whenHigh)
        XCTAssertEqual(detail.drill, Drills.pump)
        XCTAssertNotNil(detail.whatItIs)
        XCTAssertNotNil(detail.whyItMatters)
        XCTAssertTrue(detail.errorNote?.contains("±2.5°") ?? false)
        XCTAssertNil(detail.trend)
    }

    func testInRangeOffersNoDrill() {
        let m = Self.metric(.shoulderTurnP4, 92)
        let detail = MetricDetailContent.make(metric: m, report: Self.report([m]))
        XCTAssertEqual(detail.statusLabel, "In range")
        XCTAssertEqual(detail.tone, .good)
        XCTAssertNil(detail.drill)
        XCTAssertTrue(detail.reading.contains("Inside the ideal band"))
    }

    /// Outside the band by less than the ±: amber "On the edge", worded as unconfirmed.
    func testBorderlineIsNotPresentedAsAFault() {
        let m = Self.metric(.shoulderTurnP4, 80)
        let detail = MetricDetailContent.make(metric: m, report: Self.report([m]))
        XCTAssertEqual(detail.statusLabel, "On the edge")
        XCTAssertEqual(detail.tone, .edge)
        XCTAssertTrue(detail.reading.contains("not a confirmed fault"), detail.reading)
        XCTAssertTrue(detail.reading.contains("If it holds over your next few swings: the turn is stopping short"), detail.reading)
        XCTAssertEqual(detail.drill, Drills.feetTogether)
    }

    func testWithheldShowsNoNumberAnywhere() {
        let m = Self.metric(.xFactorP5, 95, provenance: .unavailable, warnings: ["Separation couldn't be trusted on this clip."])
        let detail = MetricDetailContent.make(metric: m, report: Self.report([m]), history: [Self.report([m]), Self.report([m])])
        XCTAssertNil(detail.valueText)
        XCTAssertNil(detail.plusMinus)
        XCTAssertNil(detail.errorNote)
        XCTAssertNil(detail.trend)
        XCTAssertNil(detail.drill)
        XCTAssertEqual(detail.statusLabel, "Not measured")
        XCTAssertEqual(detail.tone, .muted)
        XCTAssertEqual(detail.reading, "Separation couldn't be trusted on this clip.")
        // The standing caveat about phone 3D still applies and is still shown.
        XCTAssertNotNil(detail.caveat)
    }

    func testErrorNoteMatchesWhereThePlusMinusCameFrom() {
        var tempo = Self.metric(.tempoRatio, 3.0)
        tempo.error = MeasurementError(plusMinus: 0.42, basis: .frameTiming)
        XCTAssertTrue(MetricDetailContent.make(metric: tempo, report: Self.report([tempo])).errorNote?.contains("frame timing") ?? false)

        let sway = Self.metric(.pelvisSwayMax, 1.0)   // no characterised tolerance
        let swayDetail = MetricDetailContent.make(metric: sway, report: Self.report([sway]))
        XCTAssertNil(swayDetail.plusMinus)
        XCTAssertTrue(swayDetail.errorNote?.contains("No measurement error has been characterised") ?? false)

        let estimated = Self.metric(.hipTurnP4, 44, provenance: .inferred)
        XCTAssertTrue(MetricDetailContent.make(metric: estimated, report: Self.report([estimated])).errorNote?.hasPrefix("Estimated") ?? false)
    }

    func testTrendUsesOnlyMeasuredReadingsFromHistory() {
        let history = [
            Self.report([Self.metric(.shoulderTurnP4, 70)]),
            Self.report([Self.metric(.shoulderTurnP4, 140, provenance: .unavailable)]),   // withheld: skipped
            Self.report([Self.metric(.shoulderTurnP4, 88)]),
            Self.report([Self.metric(.shoulderTurnP4, 92)]),
        ]
        let current = Self.metric(.shoulderTurnP4, 92)
        let detail = MetricDetailContent.make(metric: current, report: history[3], history: history)
        XCTAssertEqual(detail.trend?.values, [70, 88, 92])
        XCTAssertEqual(detail.trend?.caption, "Last 3 swings with your 7 Iron · 2 in range")

        let single = MetricDetailContent.make(metric: current, report: history[3], history: [history[3]])
        XCTAssertNil(single.trend, "one reading is not a trend")
    }

    func testUnknownMetricStillGetsAnHonestSheet() {
        let m = MetricValue(label: "Club Speed", value: 92, unit: "mph", ideal: 80...100, display: 0...130)
        let detail = MetricDetailContent.make(metric: m, report: Self.report([m]))
        XCTAssertEqual(detail.title, "Club Speed")
        XCTAssertEqual(detail.valueText, "92mph")
        XCTAssertNil(detail.whatItIs)
        XCTAssertNil(detail.whyItMatters)
        XCTAssertNil(detail.checkpoint)
    }

    // MARK: - Checks line

    func testChecksLineDropsEmptyGroups() {
        let all = Self.report([
            Self.metric(.swingPlaneP5, 4.2), Self.metric(.tempoRatio, 3.0), Self.metric(.shoulderTurnP4, 80),
            Self.metric(.xFactorP5, 95, provenance: .unavailable),
        ])
        XCTAssertEqual(ChecksPresentation.tallyLine(SwingFindings.evaluate(all)),
                       "5 checks · 2 in range · 1 on the edge · 1 to work on · 1 not measured")
        let clean = Self.report([Self.metric(.tempoRatio, 3.0)])
        XCTAssertEqual(ChecksPresentation.tallyLine(SwingFindings.evaluate(clean)), "2 checks · 2 in range")
    }

    // MARK: - Share card

    func testShareCardLeadsWithFaultsAndTheTopGoal() {
        let goal = CoachGoal(priority: 1, title: "Shallow the shaft in transition", detail: "", metricLabel: "Swing Plane",
                             current: "+4.2°", target: "±1.5°", drill: "Pump drill", drillDetail: "")
        let report = Self.report([
            Self.metric(.tempoRatio, 3.0), Self.metric(.shoulderTurnP4, 92), Self.metric(.swingPlaneP5, 4.2),
            Self.metric(.hipTurnP4, 46), Self.metric(.spineAngleP1, 34),
            Self.metric(.xFactorP5, 95, provenance: .unavailable),
        ], score: 86, goals: [goal])
        let card = ShareCardContent.make(report: report, dateText: "14 June")
        XCTAssertEqual(card.score, "86")
        XCTAssertEqual(card.headline, "Shallow the shaft in transition")
        XCTAssertEqual(card.rows.count, ShareCardContent.maxRows)
        XCTAssertEqual(card.rows.first, .init(label: "Swing Plane", value: "+4.2°", tone: .fault))
        XCTAssertFalse(card.rows.contains { $0.label == "X-Factor at Transition" }, "a withheld metric never reaches the card")
        XCTAssertEqual(card.club, "7 Iron")
        XCTAssertEqual(card.viewText, "Down the line")
        XCTAssertTrue(card.accessibilitySummary.contains("Swing Score 86 out of 100."))
    }

    func testShareCardNeverShowsAScoreForAnUnscoredSwing() {
        let report = Self.report([Self.metric(.tempoRatio, 3.0)], score: nil)
        let card = ShareCardContent.make(report: report, dateText: "14 June")
        XCTAssertNil(card.score)
        XCTAssertTrue(card.headline.contains("Not enough"))
        XCTAssertTrue(card.accessibilitySummary.contains("Not scored."))
        XCTAssertFalse(card.accessibilitySummary.contains("out of 100"))
    }

    /// B5 privacy gate: the card's only inputs are short strings — nothing that could be
    /// a frame, a coordinate or a path.
    func testShareCardCarriesNoFramesCoordinatesOrPaths() {
        var report = Self.report([Self.metric(.swingPlaneP5, 4.2)])
        report.videoFileName = "private/var/mobile/swing-1234.mov"
        report.frames = [PoseFrame(time: 0, j2: [.wristR: SIMD2(0.123456, 0.654321)])]
        let card = ShareCardContent.make(report: report, dateText: "14 June")
        let everything = ([card.club, card.viewText, card.dateText, card.score ?? "", card.headline, card.checksLine, card.footer]
            + card.rows.flatMap { [$0.label, $0.value] }).joined(separator: " ")
        XCTAssertFalse(everything.contains("swing-1234"))
        XCTAssertFalse(everything.contains("0.123456"))
        XCTAssertFalse(everything.contains("/"))
    }
}
