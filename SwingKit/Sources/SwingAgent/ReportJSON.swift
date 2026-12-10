// The agent-facing view of a swing report: measured data only, snake_case, with the
// trust signals (±, verdict, provenance) attached to every number. Raw pose frames are
// never included — they're large, and an agent should reason from measurements.
import Foundation
import SwingKit

enum ReportJSON {
    /// How an agent should talk about these numbers. Returned with every analysis result
    /// so the rules travel with the data.
    static let guidance = """
    These are on-device measurements from phone video, not ground truth. Rules for using them: \
    (1) Quote only numbers present here; never estimate a metric that is missing or marked not_judged — say it couldn't be measured. \
    (2) Each metric carries plus_minus, its measurement error. A verdict of borderline_low/borderline_high means the value is outside the ideal band by less than that error: describe it as "on the edge", not as a fault. \
    (3) When score.available is false there is no trustworthy total — do not state or imply a score. \
    (4) Fix faults in chain order (sequence, plane, posture, tempo, turn): one earlier fault often causes the later ones, so lead with the earliest and give at most two things to work on. \
    (5) Ball-flight effects are tendencies ("tends to"), never promises; this analysis does not see the ball or the club face. \
    (6) The ideal bands describe a neutral tour-style model swing, not the only way to play well.
    """

    static func view(_ view: CaptureView) -> String {
        switch view {
        case .downTheLine: "down_the_line"
        case .faceOn: "face_on"
        case .fused: "fused"
        }
    }

    static func metric(_ m: MetricValue) -> JSONValue {
        var out: [String: JSONValue] = [
            "id": .optional(m.metricID?.rawValue),
            "label": .string(m.label),
            "unit": .string(m.unit),
            "ideal": ["low": .number(m.idealLow), "high": .number(m.idealHigh)],
            "verdict": .string(m.verdict.rawValue),
            "provenance": .string((m.quality?.provenance ?? .measured).rawValue),
        ]
        // A withheld value is not reported at all — an agent must not see a distrusted number.
        if m.quality?.provenance != .unavailable {
            out["value"] = .number(m.value)
            out["text"] = .string(MetricFormat.value(m))
            out["plus_minus"] = m.error.map { .number($0.plusMinus) } ?? .null
        } else {
            out["value"] = .null
            out["withheld_because"] = .optional(m.quality?.warnings.last)
        }
        return .object(out)
    }

    static func score(_ score: SwingScore) -> JSONValue {
        guard score.isAvailable else {
            return [
                "available": false,
                "total": .null,
                "reason": "Too little of this swing could be measured reliably to give an honest score.",
            ]
        }
        return [
            "available": true,
            "total": .int(score.total),
            "out_of": 100,
            "components": .array(score.components.map {
                [
                    "label": .string($0.label),
                    "score": .number($0.score),
                    "weight": .number($0.weight),
                    "points_lost": .number($0.pointsLost, places: 1),
                ]
            }),
            "biggest_losses": .array(score.pointLosers.map {
                ["label": .string($0.label), "points_lost": .number($0.pointsLost, places: 1)]
            }),
        ]
    }

    static func finding(_ f: SwingFinding) -> JSONValue {
        [
            "id": .string(f.id),
            "title": .string(f.title),
            "status": .string(f.status.rawValue),
            "summary": .string(f.summary),
            "metric_id": .optional(f.metricID?.rawValue),
            "position": .optional(f.position?.shortName),
            "chain_tier": .int(f.chainTier),
            "severity": .number(f.severity),
            "meaning": .optional(f.meaning),
            "drill": f.drill.map { ["name": .string($0.name), "how": .string($0.detail)] } ?? .null,
        ]
    }

    static func findings(_ report: SwingReport) -> JSONValue {
        let all = SwingFindings.evaluate(report)
        let tally = SwingFindings.tally(all)
        return [
            "findings": .array(all.map(finding)),
            "tally": [
                "fault": .int(tally.fault), "borderline": .int(tally.borderline),
                "pass": .int(tally.pass), "not_judged": .int(tally.notJudged),
            ],
            "order": "Faults first, earliest link of the fault chain first, then borderline, pass, not judged.",
        ]
    }

    static func summary(_ report: SwingReport) -> JSONValue {
        let peaks = report.sequence.peaks.sorted { $0.time < $1.time }
        let sequenceFinding = SwingFindings.sequenceFinding(report.sequence)
        var out: [String: JSONValue] = [
            "club": .string(report.club),
            "view": .string(view(report.view)),
            "handedness": .optional(report.handedness?.rawValue),
            "duration_seconds": .number(report.duration),
            "frame_rate": .number(report.frameRate, places: 1),
            "score": score(report.score),
            "metrics": .array(report.metrics.map(metric)),
            "sequence": [
                "status": .string(sequenceFinding?.status.rawValue ?? SwingFinding.Status.notJudged.rawValue),
                "ideal_order": .array(report.sequence.idealOrder.map { .string($0.rawValue) }),
                "peaks": .array(peaks.map {
                    ["segment": .string($0.segment.rawValue), "time_seconds": .number($0.time, places: 3),
                     "peak_deg_per_sec": .number($0.peakDegPerSec, places: 0)]
                }),
            ],
            "checkpoints": .array(report.checkpoints.sorted { $0.position < $1.position }.map {
                ["position": .string($0.position.shortName), "name": .string($0.position.name),
                 "time_seconds": .number($0.time, places: 3)]
            }),
            "plane": [
                "basis": .optional(report.plane.basis?.rawValue),
                "address_plane_angle_deg": report.plane.basis == nil ? .null : .number(report.plane.basePlaneAngle, places: 1),
                "deviation_deg": .object(Dictionary(uniqueKeysWithValues:
                    report.plane.deviationByPosition.map { ($0.key.shortName, JSONValue.number($0.value, places: 1)) })),
            ],
        ]
        if let quality = report.quality {
            out["quality"] = [
                "pose_2d_coverage": .number(quality.twoDCoverage),
                "pose_3d_coverage": .number(quality.threeDCoverage),
                "checkpoint_confidence": .number(quality.checkpointConfidence),
                "orientation_confidence": .number(quality.orientationConfidence),
                "warnings": .array(quality.warnings.map(JSONValue.string)),
            ]
        }
        return .object(out)
    }

    static func plan(_ plan: CoachingPlan) -> JSONValue {
        [
            "verdict": .string(plan.verdict),
            "goals": .array(plan.goals.map {
                [
                    "priority": .int($0.priority),
                    "title": .string($0.title),
                    "detail": .string($0.detail),
                    "metric_id": .optional($0.metricID?.rawValue),
                    "metric": .string($0.metricLabel),
                    "current": .string($0.current),
                    "target": .string($0.target),
                    "drill": ["name": .string($0.drill), "how": .string($0.drillDetail)],
                    "cue": .optional($0.cue),
                ]
            }),
        ]
    }

    // MARK: - Comparison

    /// Distance outside the ideal band (0 inside it).
    private static func miss(_ m: MetricValue) -> Double {
        m.value < m.idealLow ? m.idealLow - m.value : max(0, m.value - m.idealHigh)
    }

    static func comparison(current: SwingReport, baseline: SwingReport) -> JSONValue {
        var rows: [JSONValue] = []
        for now in current.metrics {
            guard let id = now.metricID, let before = baseline.metric(id),
                  now.verdict != .notJudged, before.verdict != .notJudged else { continue }
            let change = now.value - before.value
            let (missBefore, missNow) = (miss(before), miss(now))
            let direction: String
            if missBefore == 0, missNow == 0 { direction = "within_ideal" }
            else if missNow < missBefore { direction = "toward_ideal" }
            else if missNow > missBefore { direction = "away_from_ideal" }
            else { direction = "unchanged" }
            // Two measurements each carrying ± differ for real only beyond their combined error.
            var beyondError: JSONValue = .null
            if let a = now.error?.plusMinus, let b = before.error?.plusMinus {
                beyondError = .bool(abs(change) > (a * a + b * b).squareRoot())
            }
            rows.append([
                "id": .string(id.rawValue), "label": .string(now.label), "unit": .string(now.unit),
                "baseline": .number(before.value), "current": .number(now.value),
                "change": .number(change), "direction": .string(direction),
                "beyond_measurement_error": beyondError,
            ])
        }
        var score: JSONValue = ["available": false]
        if current.score.isAvailable, baseline.score.isAvailable {
            score = ["available": true, "baseline": .int(baseline.score.total),
                     "current": .int(current.score.total),
                     "change": .int(current.score.total - baseline.score.total)]
        }
        let sameClub = current.club.caseInsensitiveCompare(baseline.club) == .orderedSame
        let sameView = current.view == baseline.view
        var cautions: [JSONValue] = []
        if !sameClub { cautions.append("Different clubs: the model's numbers shift with club length, so read changes loosely.") }
        if !sameView { cautions.append("Different camera views measure different things; only metrics both views can see are compared.") }
        cautions.append("A change with beyond_measurement_error false (or null, where no ± is characterised) may be noise — look for it to hold across several swings.")
        return [
            "score": score, "metrics": .array(rows),
            "same_club": .bool(sameClub), "same_view": .bool(sameView),
            "cautions": .array(cautions),
        ]
    }
}
