// Pro reference ranges: building them from analyzed pro swings, cohort fallback,
// fused-view keying, the JSON format, and the swingctl manifest.
import XCTest
@testable import SwingKit

final class ProReferenceTests: XCTestCase {

    private static let measured = MeasurementQuality(confidence: 0.9, coverage: 0.9, provenance: .measured)

    private static func report(view: CaptureView = .downTheLine, shoulderTurn: Double,
                               provenance: MeasurementProvenance = .measured,
                               available: Bool = true, extra: [MetricValue] = []) -> SwingReport {
        var turn = MetricsBuilder.metric(.shoulderTurnP4, shoulderTurn, measured)
        turn.quality?.provenance = provenance
        return SwingReport(
            club: "Driver", view: view, duration: 2, frameRate: 30, frames: [], checkpoints: [],
            plane: PlaneAnalysis(basePlaneAngle: 60, deviationByPosition: [:], stateByPosition: [:]),
            sequence: .init(peaks: []), pelvisDOF: [:], chestDOF: [:],
            metrics: [turn] + extra, markers: [],
            score: SwingScore(total: 90, components: [],
                              availability: available ? .available : .insufficientData))
    }

    private static func samples(_ values: [Double], cohort: ReferenceCohort) -> [ProReferenceSample] {
        values.map { ProReferenceSample(report: report(shoulderTurn: $0), cohort: cohort) }
    }

    func testPercentileInterpolates() {
        XCTAssertEqual(ProReferenceBuilder.percentile([1, 2, 3, 4, 5], 0.5), 3)
        XCTAssertEqual(ProReferenceBuilder.percentile([1, 2, 3, 4], 0.5), 2.5)
        XCTAssertEqual(ProReferenceBuilder.percentile([1, 2, 3, 4, 5], 0.25), 2)
        XCTAssertEqual(ProReferenceBuilder.percentile([7], 0.75), 7)
    }

    func testBuildsCohortAndPooledRanges() throws {
        let men = Self.samples((0..<12).map { 90 + Double($0) }, cohort: .men)      // 90…101
        let women = Self.samples([100, 102, 104], cohort: .women)
        let set = ProReferenceBuilder.build(samples: men + women, source: "test", minimumSwings: 10,
                                            generated: Date(timeIntervalSince1970: 0))

        let menRange = try XCTUnwrap(set.range(for: .shoulderTurnP4, view: .downTheLine, cohort: .men))
        XCTAssertFalse(menRange.isPooledFallback)
        XCTAssertEqual(menRange.range.swingCount, 12)
        XCTAssertEqual(menRange.range.min, 90)
        XCTAssertEqual(menRange.range.max, 101)
        XCTAssertEqual(menRange.range.median, 95.5)
        XCTAssertEqual(menRange.range.typicalZone, 92.75...98.25)

        // Women had only 3 swings → no range of their own; lookup falls back to pooled.
        let womenRange = try XCTUnwrap(set.range(for: .shoulderTurnP4, view: .downTheLine, cohort: .women))
        XCTAssertTrue(womenRange.isPooledFallback)
        XCTAssertEqual(womenRange.range.cohort, .all)
        XCTAssertEqual(womenRange.range.swingCount, 15)

        XCTAssertNil(set.range(for: .shoulderTurnP4, view: .faceOn))
        XCTAssertNil(set.range(for: .hipTurnP4, view: .downTheLine))
    }

    func testOnlyCleanEvidenceShapesARange() {
        var samples = Self.samples(Array(repeating: 95, count: 10), cohort: .men)
        samples.append(ProReferenceSample(report: Self.report(shoulderTurn: 300, provenance: .inferred), cohort: .men))
        samples.append(ProReferenceSample(report: Self.report(shoulderTurn: 300, provenance: .unavailable), cohort: .men))
        samples.append(ProReferenceSample(report: Self.report(shoulderTurn: 300, available: false), cohort: .men))
        let set = ProReferenceBuilder.build(samples: samples, source: "test")
        let range = set.range(for: .shoulderTurnP4, view: .downTheLine, cohort: .men)?.range
        XCTAssertEqual(range?.swingCount, 10)
        XCTAssertEqual(range?.max, 95)
    }

    func testFusedReportsKeyEachMetricByTheViewThatMeasuredIt() {
        let sway = MetricsBuilder.metric(.pelvisSwayMax, 1.2, Self.measured)
        let samples = (0..<10).map { _ in
            ProReferenceSample(report: Self.report(view: .fused, shoulderTurn: 95, extra: [sway]), cohort: .all)
        }
        let set = ProReferenceBuilder.build(samples: samples, source: "test")
        XCTAssertNotNil(set.ranges.first { $0.metric == .pelvisSwayMax && $0.view == .faceOn })
        XCTAssertNotNil(set.ranges.first { $0.metric == .shoulderTurnP4 && $0.view == .downTheLine })
        XCTAssertFalse(set.ranges.contains { $0.view == .fused })
        // A fused user report looks each metric up the same way.
        XCTAssertNotNil(set.range(for: .pelvisSwayMax, view: .fused))
        XCTAssertNotNil(set.range(for: .shoulderTurnP4, view: .fused))
    }

    func testJSONRoundTripAndFutureFormatRejected() throws {
        let set = ProReferenceBuilder.build(samples: Self.samples(Array(repeating: 95, count: 10), cohort: .men),
                                            source: "test footage", generated: Date(timeIntervalSince1970: 1_000_000))
        let data = try set.encoded()
        XCTAssertEqual(try ProReferenceSet.decode(data), set)
        XCTAssertTrue(String(decoding: data, as: UTF8.self).contains("\"shoulder_turn_p4\""))

        var future = set
        future.format = ProReferenceSet.currentFormat + 1
        XCTAssertThrowsError(try ProReferenceSet.decode(future.encoded()))
    }

    func testVerdictAgainstTheTypicalZone() throws {
        let set = ProReferenceBuilder.build(samples: Self.samples((0..<12).map { 90 + Double($0) }, cohort: .men),
                                            source: "test")
        let zone = try XCTUnwrap(set.range(for: .shoulderTurnP4, view: .downTheLine, cohort: .men)).range.typicalZone
        XCTAssertEqual(MetricsBuilder.metric(.shoulderTurnP4, 95, Self.measured).verdict(against: zone), .within)
        // 88° with ±8° is within error of the 92.75° zone edge → borderline, not "low".
        XCTAssertEqual(MetricsBuilder.metric(.shoulderTurnP4, 88, Self.measured).verdict(against: zone), .borderlineLow)
        XCTAssertEqual(MetricsBuilder.metric(.shoulderTurnP4, 70, Self.measured).verdict(against: zone), .low)
    }

    func testManifestParsing() throws {
        let entries = try ProReferenceBuilder.parseManifest("""
        # cohort  report
        men   reports/pro01.json
        Women\treports/pro02 dtl.json   # trailing comment

        all reports/pro03.json
        """)
        XCTAssertEqual(entries.map(\.cohort), [.men, .women, .all])
        XCTAssertEqual(entries.map(\.path), ["reports/pro01.json", "reports/pro02 dtl.json", "reports/pro03.json"])

        XCTAssertThrowsError(try ProReferenceBuilder.parseManifest("mens reports/pro01.json")) { error in
            XCTAssertEqual((error as? ProReferenceBuilder.ManifestError)?.line, 1)
        }
        XCTAssertThrowsError(try ProReferenceBuilder.parseManifest("men"))
    }
}
