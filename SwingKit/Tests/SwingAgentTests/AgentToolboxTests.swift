// What the tools return — the agent-facing contract: measured data only, trust signals
// on every number, withheld values never leaked.
import XCTest
@testable import SwingAgent
import SwingKit

final class AgentToolboxTests: AgentTestCase {

    // MARK: - analyze_swing

    func testAnalyzeSavesAReportAndReturnsMeasurementsWithGuidance() async throws {
        let video = directory.appendingPathComponent("swing.mov")
        try Data("not really a video".utf8).write(to: video)
        let analyzer: AgentToolbox.Analyze = { url, view in
            XCTAssertEqual(url.lastPathComponent, "swing.mov")
            XCTAssertEqual(view, .faceOn)
            return Sample.report()
        }
        let saved = directory.appendingPathComponent("out.json").path
        let result = try await call("analyze_swing",
                                    ["video_path": .string(video.path), "view": "faceon", "club": "Driver", "report_path": .string(saved)],
                                    analyze: analyzer)

        XCTAssertEqual(result["report_path"]?.stringValue, saved)
        XCTAssertEqual(result["swing"]?["club"], "Driver")
        XCTAssertEqual(result["swing"]?["score"]?["total"], 71)
        XCTAssertNotNil(result["findings"]?["tally"])
        XCTAssertTrue(result["agent_guidance"]?.stringValue?.contains("not_judged") ?? false)

        // The saved file is a full report the other tools can read back.
        let reloaded = try JSONDecoder().decode(SwingReport.self, from: Data(contentsOf: URL(fileURLWithPath: saved)))
        XCTAssertEqual(reloaded.club, "Driver")
        let summary = try await call("get_swing_summary", ["report_path": .string(saved)])
        XCTAssertEqual(summary["swing"]?["score"]?["total"], 71)
    }

    func testAnalyzeDefaultsToATemporaryReportPath() async throws {
        let video = directory.appendingPathComponent("range session.mov")
        try Data().write(to: video)
        let result = try await call("analyze_swing", ["video_path": .string(video.path)], analyze: { _, view in
            XCTAssertEqual(view, .downTheLine)
            return Sample.report()
        })
        let path = try XCTUnwrap(result["report_path"]?.stringValue)
        XCTAssertTrue(path.contains("swing-through-reports/range session-"), path)
        XCTAssertTrue(FileManager.default.fileExists(atPath: path))
        try? FileManager.default.removeItem(atPath: path)
    }

    func testAnalyzeRejectsBadInputWithActionableErrors() async throws {
        let analyzer: AgentToolbox.Analyze = { _, _ in Sample.report() }
        await assertToolError("analyze_swing", ["video_path": "/nowhere/swing.mov"], contains: "No readable video", analyze: analyzer)
        await assertToolError("analyze_swing", [:], contains: "video_path", analyze: analyzer)
        let video = directory.appendingPathComponent("swing.mov")
        try Data().write(to: video)
        await assertToolError("analyze_swing", ["video_path": .string(video.path), "view": "side"], contains: "dtl", analyze: analyzer)

        struct Unreadable: LocalizedError { var errorDescription: String? { "No golfer was found in the frame." } }
        await assertToolError("analyze_swing", ["video_path": .string(video.path)], contains: "No golfer was found",
                              analyze: { _, _ in throw Unreadable() })
    }

    // MARK: - Summary

    func testSummaryCarriesTrustSignalsOnEveryMetric() async throws {
        let path = try Sample.write(Sample.report(), in: directory)
        let summary = try await call("get_swing_summary", ["report_path": .string(path)])
        let swing = try XCTUnwrap(summary["swing"])
        let metrics = try XCTUnwrap(swing["metrics"]?.arrayValue)
        XCTAssertEqual(metrics.count, 5)

        let plane = try XCTUnwrap(metrics.first { $0["id"] == "swing_plane_p5" })
        XCTAssertEqual(plane["value"], 5)
        XCTAssertEqual(plane["text"], "+5°")
        XCTAssertEqual(plane["plus_minus"], 2.5)
        XCTAssertEqual(plane["verdict"], "high")
        XCTAssertEqual(plane["ideal"], ["low": -1.5, "high": 1.5])
        XCTAssertEqual(plane["provenance"], "measured")

        XCTAssertEqual(swing["view"], "down_the_line")
        XCTAssertEqual(swing["handedness"], "right")
        XCTAssertEqual(swing["sequence"]?["status"], "pass")
        XCTAssertEqual(swing["checkpoints"]?.arrayValue?.first?["position"], "P1")
        XCTAssertEqual(swing["plane"]?["deviation_deg"]?["P5"], 5)
        XCTAssertNil(swing["frames"], "raw pose frames never go to an agent")
    }

    /// A withheld metric must reach the agent as "couldn't be measured", never as a value.
    func testWithheldMetricLeaksNoNumber() async throws {
        let path = try Sample.write(Sample.report(), in: directory)
        let result = try await call("get_swing_summary", ["report_path": .string(path)])
        let xFactor = try XCTUnwrap(result["swing"]?["metrics"]?.arrayValue?.first { $0["id"] == "x_factor_p5" })
        XCTAssertEqual(xFactor["value"], .null)
        XCTAssertEqual(xFactor["verdict"], "not_judged")
        XCTAssertEqual(xFactor["withheld_because"], "Separation couldn't be trusted on this clip.")
        XCTAssertNil(xFactor["text"])
        XCTAssertNil(xFactor["plus_minus"])
        XCTAssertFalse(result.serialized().contains("95"), "the withheld 95° must not appear anywhere in the result")
    }

    func testUnavailableScoreHasNoTotalAnywhere() async throws {
        let path = try Sample.write(Sample.report(scoreAvailable: false), in: directory)
        let summary = try await call("get_swing_summary", ["report_path": .string(path)])
        XCTAssertEqual(summary["swing"]?["score"]?["available"], false)
        XCTAssertEqual(summary["swing"]?["score"]?["total"], .null)
        XCTAssertNil(summary["swing"]?["score"]?["components"])
        XCTAssertFalse(summary.serialized().contains("71"))

        let plan = try await call("get_coaching_plan", ["report_path": .string(path)])
        XCTAssertEqual(plan["score"]?["available"], false)
    }

    func testScoreBreakdownListsBiggestLossesFirst() async throws {
        let path = try Sample.write(Sample.report(), in: directory)
        let summary = try await call("get_swing_summary", ["report_path": .string(path)])
        let score = try XCTUnwrap(summary["swing"]?["score"])
        XCTAssertEqual(score["biggest_losses"]?.arrayValue?.map { $0["label"] }, ["Plane", "Turn / 6DOF", "Posture"])
        XCTAssertEqual(score["biggest_losses"]?.arrayValue?.first?["points_lost"], 15)
    }

    func testReportErrorsExplainWhatToPass() async throws {
        await assertToolError("get_swing_summary", ["report_path": "/nowhere/report.json"], contains: "analyze_swing")
        let notAReport = directory.appendingPathComponent("notes.json")
        try Data(#"{"hello":"world"}"#.utf8).write(to: notAReport)
        await assertToolError("get_swing_findings", ["report_path": .string(notAReport.path)], contains: "not a swing report")
        await assertToolError("get_swing_summary", [:], contains: "report_path")
    }

    // MARK: - Findings and coaching

    func testFindingsLeadWithTheEarliestChainFault() async throws {
        let path = try Sample.write(Sample.report(peaks: Sample.armsEarly), in: directory)
        let result = try await call("get_swing_findings", ["report_path": .string(path)])
        let findings = try XCTUnwrap(result["findings"]?.arrayValue)
        XCTAssertEqual(findings.map { $0["id"] }.prefix(3), ["sequence_order", "swing_plane_p5", "shoulder_turn_p4"])
        XCTAssertEqual(findings[1]["status"], "fault")
        XCTAssertEqual(findings[1]["drill"]?["name"], "Pump drill")
        XCTAssertEqual(findings[1]["position"], "P5")
        XCTAssertNotNil(findings[1]["meaning"]?.stringValue)
        XCTAssertEqual(result["tally"], ["fault": 3, "borderline": 0, "pass": 2, "not_judged": 1])
        XCTAssertNotNil(result["agent_guidance"]?.stringValue)
    }

    func testCoachingPlanIsPrioritizedAndCarriesMetricIDs() async throws {
        let path = try Sample.write(Sample.report(), in: directory)
        let result = try await call("get_coaching_plan", ["report_path": .string(path), "skill_level": "beginner"])
        let goals = try XCTUnwrap(result["plan"]?["goals"]?.arrayValue)
        XCTAssertTrue((2...4).contains(goals.count))
        XCTAssertEqual(goals.first?["priority"], 1)
        XCTAssertEqual(goals.first?["metric_id"], "swing_plane_p5")
        XCTAssertFalse(goals.first?["drill"]?["how"]?.stringValue?.isEmpty ?? true)
        XCTAssertFalse(result["plan"]?["verdict"]?.stringValue?.isEmpty ?? true)
    }

    // MARK: - Comparison

    func testComparisonReportsDirectionAndWhetherChangeBeatsMeasurementError() async throws {
        let before = try Sample.write(Sample.report(plane: 7.0, shoulderTurn: 70), in: directory, name: "before.json")
        let after = try Sample.write(Sample.report(plane: 2.0, shoulderTurn: 74), in: directory, name: "after.json")
        let result = try await call("compare_swings", ["report_path": .string(after), "baseline_report_path": .string(before)])
        let rows = try XCTUnwrap(result["metrics"]?.arrayValue)

        let plane = try XCTUnwrap(rows.first { $0["id"] == "swing_plane_p5" })
        XCTAssertEqual(plane["change"], -5)
        XCTAssertEqual(plane["direction"], "toward_ideal")
        XCTAssertEqual(plane["beyond_measurement_error"], true)        // 5 > √(2.5² + 2.5²) = 3.5

        let turn = try XCTUnwrap(rows.first { $0["id"] == "shoulder_turn_p4" })
        XCTAssertEqual(turn["direction"], "toward_ideal")
        XCTAssertEqual(turn["beyond_measurement_error"], false)        // 4 < √(8² + 8²) = 11.3

        XCTAssertEqual(rows.first { $0["id"] == "tempo_ratio" }?["direction"], "within_ideal")
        XCTAssertNil(rows.first { $0["id"] == "x_factor_p5" }, "a metric withheld in either swing isn't compared")
        XCTAssertEqual(result["same_club"], true)
        XCTAssertEqual(result["score"]?["change"], 0)
    }

    func testComparisonCautionsAcrossClubs() async throws {
        let iron = try Sample.write(Sample.report(club: "7 Iron"), in: directory, name: "a.json")
        let driver = try Sample.write(Sample.report(club: "Driver", scoreAvailable: false), in: directory, name: "b.json")
        let result = try await call("compare_swings", ["report_path": .string(driver), "baseline_report_path": .string(iron)])
        XCTAssertEqual(result["same_club"], false)
        XCTAssertEqual(result["score"]?["available"], false)
        XCTAssertTrue(result["cautions"]?.arrayValue?.contains { $0.stringValue?.contains("Different clubs") ?? false } ?? false)
    }

    // MARK: - Metric knowledge

    func testListMetricsDescribesTheWholeCatalog() async throws {
        let result = try await call("list_metrics", [:])
        let metrics = try XCTUnwrap(result["metrics"]?.arrayValue)
        XCTAssertEqual(metrics.count, MetricCatalog.all.count)
        let sway = try XCTUnwrap(metrics.first { $0["id"] == "pelvis_sway_max" })
        XCTAssertEqual(sway["plus_minus"], .null, "an uncharacterised metric claims no ±")
        XCTAssertEqual(sway["when_low"], .null)
        XCTAssertEqual(sway["fault_chain_tier"], 3)
        XCTAssertNotNil(result["sequence"]?["why_it_matters"]?.stringValue)
    }

    func testExplainMetricJudgesAValue() async throws {
        let general = try await call("explain_metric", ["metric_id": "shoulder_turn_p4"])
        XCTAssertNil(general["reading"])
        XCTAssertEqual(general["ideal"], ["low": 85, "high": 105])

        let short = try await call("explain_metric", ["metric_id": "shoulder_turn_p4", "value": 70])
        XCTAssertEqual(short["reading"]?["status"], "fault")
        XCTAssertEqual(short["reading"]?["verdict"], "low")
        XCTAssertEqual(short["reading"]?["drill"]?["name"], "Feet-together drill")

        let edge = try await call("explain_metric", ["metric_id": "shoulder_turn_p4", "value": 80])
        XCTAssertEqual(edge["reading"]?["status"], "borderline")

        await assertToolError("explain_metric", ["metric_id": "club_speed"], contains: "shoulder_turn_p4")
        await assertToolError("explain_metric", ["metric_id": "tempo_ratio", "value": "fast"], contains: "must be a number")
    }

    func testProReferenceReadsABuiltFile() async throws {
        let set = ProReferenceSet(
            source: "Licensed test footage", generated: Date(timeIntervalSince1970: 1_700_000_000), minimumSwings: 10,
            ranges: [
                ReferenceRange(metric: .shoulderTurnP4, view: .downTheLine, cohort: .men, min: 80, max: 112,
                               typicalLow: 88, typicalHigh: 101, median: 94, swingCount: 14),
                ReferenceRange(metric: .tempoRatio, view: .downTheLine, cohort: .all, min: 2.4, max: 3.6,
                               typicalLow: 2.8, typicalHigh: 3.2, median: 3.0, swingCount: 22),
            ])
        let url = directory.appendingPathComponent("pro_reference.json")
        try set.encoded().write(to: url)

        let all = try await call("get_pro_reference", ["reference_path": .string(url.path)])
        XCTAssertEqual(all["source"], "Licensed test footage")
        XCTAssertEqual(all["ranges"]?.arrayValue?.count, 2)

        let one = try await call("get_pro_reference", ["reference_path": .string(url.path), "metric_id": "shoulder_turn_p4", "cohort": "men"])
        XCTAssertEqual(one["ranges"]?.arrayValue?.count, 1)
        XCTAssertEqual(one["ranges"]?.arrayValue?.first?["typical_low"], 88)
        XCTAssertEqual(one["ranges"]?.arrayValue?.first?["swings"], 14)

        await assertToolError("get_pro_reference", ["reference_path": "/nowhere/pro.json"], contains: "No readable pro reference")
    }

    // MARK: - Handicap

    func testCourseHandicap() async throws {
        let result = try await call("course_handicap", ["handicap_index": 14.2, "course_rating": 71.4, "slope_rating": 128, "par": 72, "allowance": 0.95])
        XCTAssertEqual(result["course_handicap"], 15)
        XCTAssertEqual(result["playing_handicap"], 15)
        XCTAssertEqual(result["course_handicap_unrounded"], 15.48)

        let plus = try await call("course_handicap", ["handicap_index": -2.0, "course_rating": 72, "slope_rating": 113, "par": 72])
        XCTAssertEqual(plus["course_handicap"], -2)
        XCTAssertEqual(plus["display"], "+2")

        await assertToolError("course_handicap", ["handicap_index": 14.2, "course_rating": 71.4, "slope_rating": 300, "par": 72], contains: "55–155")
        await assertToolError("course_handicap", ["handicap_index": 14.2, "course_rating": 71.4, "slope_rating": 128], contains: "par")
        await assertToolError("course_handicap", ["handicap_index": 80, "course_rating": 71.4, "slope_rating": 128, "par": 72], contains: "54")
    }

    func testScoreRound() async throws {
        let pars = [4, 5, 3, 4, 4, 3, 5, 4, 4, 4, 3, 5, 4, 4, 3, 4, 5, 4]
        let holes: [JSONValue] = pars.enumerated().map { offset, par in
            ["par": .int(par), "stroke_index": .int(offset + 1), "gross": .int(par + 1), "putts": 2]
        }
        let result = try await call("score_round", ["holes": .array(holes), "handicap": 18, "course_rating": 71.4, "slope_rating": 128])
        XCTAssertEqual(result["gross"], 90)
        XCTAssertEqual(result["to_par"], "+18")
        XCTAssertEqual(result["net"], 72)
        XCTAssertEqual(result["net_to_par"], "E")
        XCTAssertEqual(result["stableford"], 36)
        XCTAssertEqual(result["complete"], true)
        XCTAssertEqual(result["score_differential"], 16.4)
        XCTAssertEqual(result["putts"], 36)
        XCTAssertEqual(result["greens_in_regulation"], ["hit": 0, "of": 18])
        XCTAssertEqual(result["holes"]?.arrayValue?.first?["strokes_received"], 1)
        XCTAssertEqual(result["stroke_indexes"], "as given")
    }

    func testScoreRoundWithoutHandicapOrIndexesIsGrossOnly() async throws {
        let result = try await call("score_round", ["holes": [["par": 4, "gross": 5], ["par": 3, "gross": 3], ["par": 5]],
                                                    "course_rating": 71.4, "slope_rating": 128])
        XCTAssertEqual(result["holes_played"], 2)
        XCTAssertEqual(result["gross"], 8)
        XCTAssertNil(result["net"])
        XCTAssertNil(result["stableford"])
        XCTAssertEqual(result["score_differential"], .null)
        XCTAssertTrue(result["stroke_indexes"]?.stringValue?.contains("hole order") ?? false)

        await assertToolError("score_round", ["holes": []], contains: "1 to 18")
        await assertToolError("score_round", ["holes": [["par": 9, "gross": 4]]], contains: "par must be")
        await assertToolError("score_round", ["holes": [["par": 4]]], contains: "No hole has a gross score")
    }

    func testGameStats() async throws {
        let pars = [4, 5, 3, 4, 4, 3, 5, 4, 4, 4, 3, 5, 4, 4, 3, 4, 5, 4]
        // Round one: bogey golf, two putts, every fairway missed left, one penalty.
        let first: [JSONValue] = pars.enumerated().map { offset, par in
            var hole: [String: JSONValue] = ["par": .int(par), "gross": .int(par + 1), "putts": 2]
            if par > 3 { hole["fairway"] = "left" }
            if offset == 0 { hole["penalties"] = 1 }
            return .object(hole)
        }
        // Round two: level par with two putts, fairways hit; then a third, three holes in.
        let second: [JSONValue] = pars.map { par in
            var hole: [String: JSONValue] = ["par": .int(par), "gross": .int(par), "putts": 2]
            if par > 3 { hole["fairway"] = "hit" }
            return .object(hole)
        }
        let third: [JSONValue] = [["par": 4, "gross": 7, "putts": 4], ["par": 5, "gross": 5, "putts": 1], ["par": 3]]
        let result = try await call("game_stats", ["rounds": [["holes": .array(first)], ["holes": .array(second)], ["holes": .array(third)]]])

        XCTAssertEqual(result["rounds"], 3)
        XCTAssertEqual(result["holes"], 38)
        XCTAssertEqual(result["full_rounds"], [90, 72])
        XCTAssertEqual(result["scoring_average"], 81)
        XCTAssertEqual(result["average_to_par"], 9)
        XCTAssertEqual(result["best_round"], 72)
        XCTAssertEqual(result["fairways"], ["count": 14, "of": 28, "percent": 50])
        XCTAssertEqual(result["fairway_misses"], ["left": 14, "right": 0])
        XCTAssertEqual(result["greens_in_regulation"], ["count": 18, "of": 38, "percent": 47])
        XCTAssertEqual(result["scrambling"], ["count": 1, "of": 20, "percent": 5])
        XCTAssertEqual(result["three_putts"], ["count": 1, "of": 38, "percent": 3])
        XCTAssertEqual(result["finishes"], ["birdie_or_better": 0, "par": 19, "bogey": 18, "double_or_worse": 1])
        XCTAssertEqual(result["strokes_per_18"]?["penalties"], 0.5, "one penalty over 38 holes, not one a hole")
        XCTAssertEqual(result["strokes_per_18"]?["three_putts"], 0.9)
        XCTAssertEqual(result["strokes_per_18"]?["holes_past_bogey"], 0.9)
    }

    func testGameStatsLeavesUnrecordedFiguresNull() async throws {
        let result = try await call("game_stats", ["rounds": [["holes": [["par": 4, "gross": 5], ["par": 3, "gross": 3]]]]])
        XCTAssertEqual(result["holes"], 2)
        XCTAssertEqual(result["scoring_average"], .null)
        XCTAssertEqual(result["fairways"], .null)
        XCTAssertEqual(result["fairway_misses"], .null)
        XCTAssertEqual(result["greens_in_regulation"], .null)
        XCTAssertEqual(result["putts_per_18"], .null)
        XCTAssertEqual(result["strokes_per_18"]?["penalties"], .null)
        XCTAssertEqual(result["strokes_per_18"]?["three_putts"], .null)
        XCTAssertTrue(result["agent_guidance"]?.stringValue?.contains("No putts were given") ?? false)

        await assertToolError("game_stats", ["rounds": []], contains: "1 to 100")
        await assertToolError("game_stats", ["rounds": [["holes": [["par": 4]]]]], contains: "No hole has a gross score")
        await assertToolError("game_stats", ["rounds": [["holes": [["par": 4, "gross": 4]]], ["holes": [["par": 9, "gross": 4]]]]],
                              contains: "Round 2: Hole 1: par must be")
    }

    func testHandicapIndex() async throws {
        let estimate = try await call("handicap_index", ["differentials": [15.3, 17.1, 20.0]])
        XCTAssertEqual(estimate["available"], true)
        XCTAssertEqual(estimate["handicap_index"], 13.3)
        XCTAssertEqual(estimate["display"], "13.3")
        XCTAssertTrue(estimate["note"]?.stringValue?.contains("official") ?? false)

        let tooFew = try await call("handicap_index", ["differentials": [15.3]])
        XCTAssertEqual(tooFew["available"], false)
        XCTAssertNil(tooFew["handicap_index"])
        await assertToolError("handicap_index", ["differentials": ["low"]], contains: "numbers")
    }

    // MARK: - Distance

    func testShotDistanceWithElevationAndLayup() async throws {
        let result = try await call("shot_distance", [
            "from_latitude": 40.0, "from_longitude": -75.0, "to_latitude": 40.002, "to_longitude": -75.0,
            "elevation_change_feet": 30, "leave_yards": 100,
        ])
        XCTAssertEqual(result["yards"], 243)
        XCTAssertEqual(result["compass"], "N")
        XCTAssertEqual(result["bearing_degrees"], 0)
        XCTAssertEqual(result["plays_like_yards"], 253)
        XCTAssertEqual(result["layup"]?["carry_yards"], 143)

        let inside = try await call("shot_distance", [
            "from_latitude": 40.0, "from_longitude": -75.0, "to_latitude": 40.0005, "to_longitude": -75.0, "leave_yards": 100,
        ])
        XCTAssertEqual(inside["layup"], .null)
        XCTAssertNil(inside["plays_like_yards"])
        await assertToolError("shot_distance", ["from_latitude": 400, "from_longitude": 0, "to_latitude": 0, "to_longitude": 0], contains: "Latitude")
    }

    func testRecommendTees() async throws {
        let result = try await call("recommend_tees", [
            "driver_yards": 230,
            "tees": [["name": "Black", "yards": 7100], ["name": "Blue", "yards": 6540], ["name": "White", "yards": 6010]],
        ])
        XCTAssertEqual(result["suggested_course_yards"], 6450)
        XCTAssertEqual(result["recommended_tee"]?["name"], "Blue")
        let bare = try await call("recommend_tees", ["driver_yards": 200])
        XCTAssertEqual(bare["suggested_course_yards"], 5600)
        XCTAssertNil(bare["recommended_tee"])
        await assertToolError("recommend_tees", ["driver_yards": 2], contains: "50–450")
    }
}
