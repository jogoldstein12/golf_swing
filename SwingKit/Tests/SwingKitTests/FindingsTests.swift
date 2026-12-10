// Structured findings and the metric knowledge base behind them.
import XCTest
@testable import SwingKit

final class FindingsTests: XCTestCase {

    private func metric(_ id: MetricID, _ value: Double, error: Double? = nil,
                        provenance: MeasurementProvenance = .measured,
                        warnings: [String] = []) -> MetricValue {
        MetricValue(MetricCatalog.definition(id)!, value: value,
                    quality: MeasurementQuality(confidence: 0.9, coverage: 1, provenance: provenance,
                                                warnings: warnings),
                    error: error.map { MeasurementError(plusMinus: $0, basis: .validationTolerance) })
    }

    private func report(_ metrics: [MetricValue],
                        peaks: [KinematicSequence.Peak] = Fixtures.idealSequence(),
                        lowConfidence: Bool? = nil) -> SwingReport {
        var r = Fixtures.baseReport(sequencePeaks: peaks)
        r.metrics = metrics
        r.sequence = KinematicSequence(peaks: peaks, lowConfidence: lowConfidence)
        return r
    }

    // MARK: - Knowledge base

    func testEveryCatalogMetricHasKnowledge() {
        for def in MetricCatalog.all {
            let k = SwingKnowledge.knowledge(def.id)
            XCTAssertNotNil(k, def.label)
            XCTAssertFalse(k?.whyItMatters.isEmpty ?? true, def.label)
            XCTAssertTrue((2...5).contains(k?.chainTier ?? 0), def.label)
        }
        XCTAssertEqual(SwingKnowledge.all.count, MetricCatalog.all.count)
    }

    /// A side of the band that can be a fault must explain itself and offer a drill; a
    /// side that can't be (less sway, less thrust — the band starts at zero) must not
    /// invent one.
    func testEachFaultSideExplainsItselfAndOffersADrill() {
        for def in MetricCatalog.all {
            let k = SwingKnowledge.knowledge(def.id)!
            XCTAssertNotNil(k.whenHigh, def.label)
            XCTAssertNotNil(k.drillWhenHigh, def.label)
            if def.ideal.lowerBound == 0 {
                XCTAssertNil(k.whenLow, "\(def.label): under zero isn't a fault")
            } else {
                XCTAssertNotNil(k.whenLow, def.label)
                XCTAssertNotNil(k.drillWhenLow, def.label)
            }
        }
    }

    func testKnowledgeMakesNoBallFlightPromises() {
        // Interpretation may say what a pattern "tends to" produce — never what it will.
        for k in SwingKnowledge.all {
            for text in [k.whyItMatters, k.whenLow, k.whenHigh, k.caveat].compactMap({ $0 }) {
                for banned in ["will slice", "will hook", "you will", "guarantee", "yards"] {
                    XCTAssertFalse(text.lowercased().contains(banned), "\(k.id.rawValue): \(text)")
                }
            }
        }
    }

    func testXFactorCarriesItsPhone3DCaveat() {
        XCTAssertNotNil(SwingKnowledge.knowledge(.xFactorP5)?.caveat)
        XCTAssertNil(SwingKnowledge.knowledge(.swingPlaneP5)?.caveat)
    }

    func testChainTiersFollowTheSwingModel() {
        func tier(_ id: MetricID) -> Int { SwingKnowledge.knowledge(id)!.chainTier }
        XCTAssertEqual(tier(.swingPlaneP5), 2)
        XCTAssertEqual([tier(.spineAngleP1), tier(.spineAngleChangeP7), tier(.pelvisThrustP7), tier(.pelvisSwayMax)], [3, 3, 3, 3])
        XCTAssertEqual(tier(.tempoRatio), 4)
        XCTAssertEqual([tier(.shoulderTurnP4), tier(.hipTurnP4), tier(.xFactorP5)], [5, 5, 5])
    }

    // MARK: - Formatting

    func testNumberFormatting() {
        XCTAssertEqual(MetricFormat.number(92), "92")
        XCTAssertEqual(MetricFormat.number(2.96), "3")
        XCTAssertEqual(MetricFormat.number(2.94), "2.9")
        XCTAssertEqual(MetricFormat.number(-0.04), "0")
        XCTAssertEqual(MetricFormat.number(.nan), "–")
    }

    func testValueBandAndPlusMinusText() {
        XCTAssertEqual(MetricFormat.value(metric(.swingPlaneP5, 4.2)), "+4.2°")
        XCTAssertEqual(MetricFormat.value(metric(.swingPlaneP5, -2)), "-2°")
        XCTAssertEqual(MetricFormat.value(metric(.shoulderTurnP4, 92)), "92°")
        XCTAssertEqual(MetricFormat.value(metric(.tempoRatio, 3.04)), "3:1")
        XCTAssertEqual(MetricFormat.band(metric(.swingPlaneP5, 0)), "±1.5°")
        XCTAssertEqual(MetricFormat.band(metric(.shoulderTurnP4, 0)), "85–105°")
        XCTAssertEqual(MetricFormat.band(metric(.tempoRatio, 3)), "2.7–3.3:1")
        XCTAssertEqual(MetricFormat.plusMinus(metric(.shoulderTurnP4, 92, error: 8)), "±8°")
        XCTAssertEqual(MetricFormat.plusMinus(metric(.tempoRatio, 3, error: 0.42)), "±0.4")
        XCTAssertNil(MetricFormat.plusMinus(metric(.pelvisSwayMax, 1)))
        XCTAssertNil(MetricFormat.plusMinus(metric(.shoulderTurnP4, 92, error: 8, provenance: .unavailable)))
    }

    // MARK: - Metric findings

    func testInBandIsAPassWithNoDrill() {
        let f = SwingFindings.metricFinding(metric(.shoulderTurnP4, 92, error: 8))
        XCTAssertEqual(f.status, .pass)
        XCTAssertEqual(f.id, "shoulder_turn_p4")
        XCTAssertNil(f.drill)
        XCTAssertNil(f.meaning)
        XCTAssertEqual(f.severity, 0)
        XCTAssertEqual(f.position, .p4)
    }

    func testOutsideBandByMoreThanErrorIsAFaultOnTheRightSide() {
        let low = SwingFindings.metricFinding(metric(.shoulderTurnP4, 70, error: 8))
        XCTAssertEqual(low.status, .fault)
        XCTAssertEqual(low.meaning, SwingKnowledge.knowledge(.shoulderTurnP4)?.whenLow)
        XCTAssertEqual(low.drill, Drills.feetTogether)
        XCTAssertTrue(low.summary.contains("below"), low.summary)
        XCTAssertEqual(low.severity, 1.5, accuracy: 1e-9)   // 15° under an 85–105 band (half-width 10)

        let steep = SwingFindings.metricFinding(metric(.swingPlaneP5, 5, error: 2.5))
        XCTAssertEqual(steep.status, .fault)
        XCTAssertEqual(steep.drill, Drills.pump)
        XCTAssertTrue(steep.summary.hasPrefix("+5°"), steep.summary)

        let under = SwingFindings.metricFinding(metric(.swingPlaneP5, -5, error: 2.5))
        XCTAssertEqual(under.drill, Drills.headcoverOutsideBall)
    }

    func testOutsideBandWithinErrorIsBorderlineNotAFault() {
        let f = SwingFindings.metricFinding(metric(.shoulderTurnP4, 80, error: 8))
        XCTAssertEqual(f.status, .borderline)
        XCTAssertEqual(f.severity, 0)
        XCTAssertNotNil(f.drill)
        XCTAssertTrue(f.summary.contains("±8°"), f.summary)
    }

    func testWithoutACharacterisedErrorAnyMissIsAFault() {
        XCTAssertEqual(SwingFindings.metricFinding(metric(.pelvisSwayMax, 2.1)).status, .fault)
    }

    func testWithheldMetricIsNotJudgedAndSaysWhy() {
        let f = SwingFindings.metricFinding(
            metric(.shoulderTurnP4, 140, provenance: .unavailable, warnings: ["Turn couldn't be trusted on this clip."]))
        XCTAssertEqual(f.status, .notJudged)
        XCTAssertEqual(f.summary, "Turn couldn't be trusted on this clip.")
        XCTAssertNil(f.drill)
        XCTAssertNil(f.meaning)
    }

    func testUnknownMetricStillProducesAFinding() {
        let m = MetricValue(label: "Club Speed", value: 70, unit: "mph", ideal: 80...100, display: 0...130)
        let f = SwingFindings.metricFinding(m)
        XCTAssertEqual(f.id, "Club Speed")
        XCTAssertEqual(f.status, .fault)
        XCTAssertNil(f.drill)
        XCTAssertEqual(f.chainTier, 6)
    }

    // MARK: - Sequence finding

    func testSequenceInOrderPasses() {
        let f = SwingFindings.sequenceFinding(KinematicSequence(peaks: Fixtures.idealSequence()))
        XCTAssertEqual(f?.status, .pass)
        XCTAssertEqual(f?.chainTier, 1)
    }

    func testSequenceOutOfOrderIsAFaultThatNamesTheOrder() {
        let f = SwingFindings.sequenceFinding(KinematicSequence(peaks: Fixtures.brokenSequence()))
        XCTAssertEqual(f?.status, .fault)
        XCTAssertTrue(f?.summary.contains("pelvis, lead arm, torso, club") ?? false, f?.summary ?? "")
        XCTAssertEqual(f?.drill, Drills.stepChange)
    }

    /// The score treats an untrusted or unresolvable order as neutral; so must findings.
    func testUntrustedOrUnresolvableSequenceIsNotJudged() {
        let untrusted = KinematicSequence(peaks: Fixtures.brokenSequence(), lowConfidence: true)
        XCTAssertEqual(SwingFindings.sequenceFinding(untrusted)?.status, .notJudged)

        var together = Fixtures.idealSequence()
        together[1].time = together[0].time + 0.01
        XCTAssertEqual(SwingFindings.sequenceFinding(KinematicSequence(peaks: together))?.status, .notJudged)

        let partial = KinematicSequence(peaks: Array(Fixtures.idealSequence().prefix(3)))
        XCTAssertEqual(SwingFindings.sequenceFinding(partial)?.status, .notJudged)

        XCTAssertNil(SwingFindings.sequenceFinding(KinematicSequence(peaks: [])))
    }

    // MARK: - Ordering

    func testFaultsLeadInChainOrderThenBorderlineThenPassThenNotJudged() {
        let findings = SwingFindings.evaluate(report([
            metric(.shoulderTurnP4, 60, error: 8),                      // fault, tier 5
            metric(.tempoRatio, 3.0, error: 0.3),                       // pass
            metric(.hipTurnP4, 36, error: 8),                           // borderline
            metric(.xFactorP5, 90, provenance: .unavailable),           // not judged
            metric(.swingPlaneP5, 6, error: 2.5),                       // fault, tier 2
            metric(.pelvisThrustP7, 3),                                 // fault, tier 3
        ], peaks: Fixtures.brokenSequence()))

        XCTAssertEqual(findings.map(\.id), [
            "sequence_order", "swing_plane_p5", "pelvis_thrust_p7", "shoulder_turn_p4",
            "hip_turn_p4", "tempo_ratio", "x_factor_p5",
        ])
        XCTAssertEqual(SwingFindings.tally(findings),
                       SwingFindings.Tally(pass: 1, borderline: 1, fault: 4, notJudged: 1))
        XCTAssertEqual(SwingFindings.keyFindings(report([metric(.tempoRatio, 3.0)])).count, 0)
    }

    func testWithinATierTheWorseMissLeads() {
        let findings = SwingFindings.evaluate(report([
            metric(.pelvisSwayMax, 2.5),      // 0.5 half-widths over
            metric(.pelvisThrustP7, 3.0),     // 2 half-widths over
        ]))
        XCTAssertEqual(findings.filter { $0.status == .fault }.map(\.id), ["pelvis_thrust_p7", "pelvis_sway_max"])
    }

    func testFindingsRoundTripAsJSON() throws {
        let findings = SwingFindings.evaluate(report([metric(.swingPlaneP5, 6, error: 2.5)],
                                                     peaks: Fixtures.brokenSequence()))
        let data = try JSONEncoder().encode(findings)
        XCTAssertEqual(try JSONDecoder().decode([SwingFinding].self, from: data), findings)
        XCTAssertTrue(String(decoding: data, as: UTF8.self).contains("\"status\":\"fault\""))
    }
}
