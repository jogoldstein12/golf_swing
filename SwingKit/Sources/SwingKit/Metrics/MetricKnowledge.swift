// What each metric MEANS — the coaching knowledge behind a number: why it matters, what
// being low or high usually looks like, the drill for each direction, and where in the
// fault chain it sits (docs/SWING_MODEL.md: sequence, plane, posture, tempo, turn).
//
// This is interpretation, not measurement: every "tends to" here is a general
// biomechanics tendency, never a claim about one golfer's ball flight. The app's metric
// detail sheet, the findings list, and the MCP coaching tool all read from here, so the
// app and an agent explain a metric the same way.
import Foundation

public struct MetricKnowledge: Sendable {
    public let id: MetricID
    /// Why this number matters to the swing.
    public let whyItMatters: String
    /// What a value below / above the ideal band usually means. nil = that side isn't
    /// a fault (e.g. less sway is simply better).
    public let whenLow: String?
    public let whenHigh: String?
    public let drillWhenLow: Drill?
    public let drillWhenHigh: Drill?
    /// A standing limitation of the measurement the golfer should know about.
    public let caveat: String?
    /// Position in the fault chain: 2 plane, 3 posture, 4 tempo, 5 turn (1 is the
    /// kinematic sequence, which is not a single metric). Lower = fix first.
    public let chainTier: Int
    /// The checkpoint the metric is best seen at.
    public let checkpoint: SwingPosition

    /// The explanation for the side of the band `verdict` is on, or nil when in band.
    public func explanation(for verdict: MetricVerdict) -> String? {
        switch verdict {
        case .low, .borderlineLow: whenLow
        case .high, .borderlineHigh: whenHigh
        case .within, .notJudged: nil
        }
    }

    /// The drill for the side of the band `verdict` is on (any drill when in band, for
    /// refinement).
    public func drill(for verdict: MetricVerdict) -> Drill? {
        switch verdict {
        case .low, .borderlineLow: drillWhenLow ?? drillWhenHigh
        case .high, .borderlineHigh: drillWhenHigh ?? drillWhenLow
        case .within, .notJudged: drillWhenHigh ?? drillWhenLow
        }
    }
}

public enum SwingKnowledge {
    /// The kinematic sequence — the one fault-chain link that is not a single metric.
    public static let sequenceWhyItMatters =
        "An efficient downswing unloads from the ground up — pelvis, then torso, then lead arm, then club — each segment peaking after the one before and handing its speed on. Out of order, speed leaks before it reaches the club."
    public static let sequenceWhenBroken =
        "The arms or club are firing before the body has finished leading — the classic casting, over-the-top pattern."
    public static let sequenceDrill = Drills.stepChange

    public static let all: [MetricKnowledge] = [
        MetricKnowledge(
            id: .swingPlaneP5,
            whyItMatters: "Where the club sits against your address shaft plane in transition sets the path it takes into the ball.",
            whenLow: "The club is dropping under the plane and getting trapped behind the body; from there it tends to swing in-to-out, the pattern behind blocks and hooks.",
            whenHigh: "The club is working above the plane — the over-the-top move; from there it tends to swing out-to-in, the pattern behind pulls and slices.",
            drillWhenLow: Drills.headcoverOutsideBall, drillWhenHigh: Drills.pump,
            caveat: nil, chainTier: 2, checkpoint: .p5),
        MetricKnowledge(
            id: .spineAngleP1,
            whyItMatters: "Forward tilt from the hips at address sets the axis the shoulders turn around, and with it the plane of the whole swing.",
            whenLow: "Standing tall at address flattens the shoulder turn and leaves little room for the arms to swing down in front of you.",
            whenHigh: "Bending over this far restricts the turn and puts balance out on the toes.",
            drillWhenLow: Drills.mirrorCheckpoints, drillWhenHigh: Drills.mirrorCheckpoints,
            caveat: nil, chainTier: 3, checkpoint: .p1),
        MetricKnowledge(
            id: .spineAngleChangeP7,
            whyItMatters: "Holding the forward bend you set at address through impact keeps the swing's low point and plane where you put them.",
            whenLow: "Your posture changed between address and impact, which moves the low point and forces a compensation to find the ball.",
            whenHigh: "Your posture changed between address and impact, which moves the low point and forces a compensation to find the ball.",
            drillWhenLow: Drills.chair, drillWhenHigh: Drills.chair,
            caveat: nil, chainTier: 3, checkpoint: .p7),
        MetricKnowledge(
            id: .pelvisThrustP7,
            whyItMatters: "A pelvis that stays back through impact keeps room for the arms and holds the strike's low point steady.",
            whenLow: nil,
            whenHigh: "The pelvis is moving toward the ball and standing you up through impact — early extension — which steepens the shaft and forces a save with the hands.",
            drillWhenLow: nil, drillWhenHigh: Drills.chair,
            caveat: nil, chainTier: 3, checkpoint: .p7),
        MetricKnowledge(
            id: .pelvisSwayMax,
            whyItMatters: "A centered pivot — turning around a stable pelvis rather than sliding — is what makes contact repeatable.",
            whenLow: nil,
            whenHigh: "The pelvis is sliding laterally instead of turning in place, so you have to slide back the same amount to find the ball.",
            drillWhenLow: nil, drillWhenHigh: Drills.towelUnderArm,
            caveat: nil, chainTier: 3, checkpoint: .p4),
        MetricKnowledge(
            id: .tempoRatio,
            whyItMatters: "A backswing about three times as long as the downswing gives the turn time to finish and the downswing room to start from the ground up.",
            whenLow: "The backswing is quick relative to the downswing — the turn doesn't get time to complete before you start down.",
            whenHigh: "The backswing is slow relative to the downswing — a long, deliberate takeaway that can stall rhythm and leave speed unused.",
            drillWhenLow: Drills.pauseAtTop, drillWhenHigh: Drills.pauseAtTop,
            caveat: "Tempo is read from checkpoint timing, so its precision depends on frame rate — higher-frame-rate video tightens it.",
            chainTier: 4, checkpoint: .p4),
        MetricKnowledge(
            id: .shoulderTurnP4,
            whyItMatters: "Chest rotation at the top is the coil the downswing unwinds — the main store of speed.",
            whenLow: "The turn is stopping short, so the arms have to manufacture speed the coil should have stored.",
            whenHigh: "The chest is turning past a full coil, usually with the arms running on or posture lifting to get there.",
            drillWhenLow: Drills.feetTogether, drillWhenHigh: Drills.mirrorCheckpoints,
            caveat: nil, chainTier: 5, checkpoint: .p4),
        MetricKnowledge(
            id: .hipTurnP4,
            whyItMatters: "The pelvis should turn about half as far as the chest: enough to load the trail hip, not so much that the stretch between hips and shoulders disappears.",
            whenLow: "Restricted hips cap how far the chest can turn above them.",
            whenHigh: "The hips are turning nearly as far as the shoulders, which gives away the stretch between them.",
            drillWhenLow: Drills.feetTogether, drillWhenHigh: Drills.feetTogether,
            caveat: nil, chainTier: 5, checkpoint: .p4),
        MetricKnowledge(
            id: .xFactorP5,
            whyItMatters: "The separation between shoulders and hips as you start down is the stretch that the downswing releases into speed.",
            whenLow: "Hips and shoulders are starting down together, so there is little stretch to release.",
            whenHigh: "This is more separation than most bodies can use; check it holds up on another swing before chasing it.",
            drillWhenLow: Drills.stepChange, drillWhenHigh: Drills.mirrorCheckpoints,
            caveat: "Phone-based 3D tends to under-read shoulder-hip separation. Treat this as a relative indicator across your own swings rather than an absolute number.",
            chainTier: 5, checkpoint: .p5),
    ]

    private static let byID: [MetricID: MetricKnowledge] =
        Dictionary(uniqueKeysWithValues: all.map { ($0.id, $0) })

    public static func knowledge(_ id: MetricID) -> MetricKnowledge? { byID[id] }
}

// MARK: - Formatting shared by the app, the CLI, and the MCP server

public enum MetricFormat {
    /// A number to one decimal, without a trailing ".0".
    public static func number(_ v: Double) -> String {
        guard v.isFinite else { return "–" }
        let rounded = (v * 10).rounded() / 10
        if rounded == 0 { return "0" }   // never "-0"
        return rounded == rounded.rounded() ? String(Int(rounded)) : String(format: "%.1f", rounded)
    }

    /// A metric's value with its unit; signed when its ideal band straddles zero (plane,
    /// spine change), so direction reads.
    public static func value(_ m: MetricValue) -> String {
        let signed = m.idealLow < 0 && m.idealHigh > 0 && m.value > 0
        return (signed ? "+" : "") + number(m.value) + m.unit
    }

    /// "85–105°", "±1.5°" (symmetric about zero), "0–2in", "2.7–3.3:1".
    public static func band(_ m: MetricValue) -> String {
        if m.idealLow < 0, m.idealLow == -m.idealHigh { return "±" + number(m.idealHigh) + m.unit }
        return number(m.idealLow) + "–" + number(m.idealHigh) + m.unit
    }

    /// "±8°", "±0.4" for a ratio; nil when the metric carries no characterised ±.
    public static func plusMinus(_ m: MetricValue) -> String? {
        guard let error = m.error, m.quality?.provenance != .unavailable else { return nil }
        return "±" + number(error.plusMinus) + (m.unit == ":1" ? "" : m.unit)
    }
}
