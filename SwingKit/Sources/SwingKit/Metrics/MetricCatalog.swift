// The metric catalog — one definition per measured metric, keyed by a stable id.
//
// Before this, every consumer (score, plausibility gate, orientation degrade, coaching,
// history trends, focus goals) found a metric by its display label ("Shoulder Turn"),
// so renaming a label silently broke history and goal matching. A `MetricID` is the
// durable key: it is written into every new report, inferred for legacy reports from
// their label, and shared by the pro-reference ranges (`ProReferenceSet`) so a swing and
// a reference range always talk about the same quantity.
//
// Bands and envelopes here are the single source of truth for docs/SWING_MODEL.md's
// ideal bands and docs/VALIDATION.md's plausibility envelopes and tolerances.
import Foundation

/// Stable, machine-readable metric identity (snake_case, e.g. `shoulder_turn_p4`).
/// A string-backed struct, not an enum, so a report written by a newer build with a
/// metric this build doesn't know still decodes.
public struct MetricID: RawRepresentable, Codable, Hashable, Comparable, Sendable,
                        CustomStringConvertible {
    public let rawValue: String
    public init(rawValue: String) { self.rawValue = rawValue }
    public init(_ rawValue: String) { self.rawValue = rawValue }

    public var description: String { rawValue }
    public static func < (a: MetricID, b: MetricID) -> Bool { a.rawValue < b.rawValue }

    public static let swingPlaneP5 = MetricID("swing_plane_p5")
    public static let tempoRatio = MetricID("tempo_ratio")
    public static let shoulderTurnP4 = MetricID("shoulder_turn_p4")
    public static let hipTurnP4 = MetricID("hip_turn_p4")
    public static let spineAngleP1 = MetricID("spine_angle_p1")
    public static let spineAngleChangeP7 = MetricID("spine_angle_change_p7")
    public static let pelvisSwayMax = MetricID("pelvis_sway_max")
    public static let pelvisThrustP7 = MetricID("pelvis_thrust_p7")
    public static let xFactorP5 = MetricID("x_factor_p5")

    /// The id for a metric's display label — how legacy reports (written before ids)
    /// get one. nil for a label the catalog doesn't define.
    public init?(label: String) {
        guard let def = MetricCatalog.definition(label: label) else { return nil }
        self = def.id
    }
}

/// Everything fixed about one metric: identity, units, bands, which views can measure
/// it, and how far its measurement can be trusted.
public struct MetricDefinition: Sendable {
    public let id: MetricID
    /// Display label. Also the legacy key older reports and tests match on.
    public let label: String
    public let unit: String
    /// One plain sentence: what the number is.
    public let summary: String
    /// The model's ideal band (docs/SWING_MODEL.md) — "good," not "possible."
    public let ideal: ClosedRange<Double>
    /// The meter's visible range.
    public let display: ClosedRange<Double>
    /// nil = band-centered.
    public let higherIsBetter: Bool?
    /// Capture views whose camera geometry can measure it.
    public let views: Set<CaptureView>
    /// Rides the 3D body-orientation (yaw) stream — degraded/withheld when it's weak.
    public let dependsOnOrientation: Bool
    /// Anatomical validity envelope (docs/VALIDATION.md, A1). nil = not gated.
    public let plausible: ClosedRange<Double>?
    /// ± documented measurement tolerance (docs/VALIDATION.md, "Per-metric tolerance
    /// rationale"). nil = not yet characterised — no ± is shown rather than an invented one.
    public let tolerance: Double?
    /// The Swing Score component this metric feeds, by component label. nil = shown but
    /// not scored.
    public let scoreComponent: String?
}

public enum MetricCatalog {
    public static let all: [MetricDefinition] = [
        MetricDefinition(
            id: .swingPlaneP5, label: "Swing Plane", unit: "°",
            summary: "Grip-path deviation from the address shaft plane at transition (P5); + is steep/over the top, − is shallow/under.",
            ideal: -1.5...1.5, display: -12...12, higherIsBetter: nil,
            views: [.downTheLine, .fused], dependsOnOrientation: true,
            plausible: -25...25, tolerance: 2.5, scoreComponent: "Plane"),
        MetricDefinition(
            id: .tempoRatio, label: "Tempo", unit: ":1",
            summary: "Backswing time divided by downswing time.",
            ideal: 2.7...3.3, display: 1.2...4.8, higherIsBetter: nil,
            views: [.downTheLine, .faceOn, .fused], dependsOnOrientation: false,
            plausible: 1.0...6.0, tolerance: 0.3, scoreComponent: "Tempo"),
        MetricDefinition(
            id: .shoulderTurnP4, label: "Shoulder Turn", unit: "°",
            summary: "Chest rotation from address to the top of the backswing (P4).",
            ideal: 85...105, display: 0...140, higherIsBetter: true,
            views: [.downTheLine, .faceOn, .fused], dependsOnOrientation: true,
            plausible: 20...150, tolerance: 8, scoreComponent: "Turn / 6DOF"),
        MetricDefinition(
            id: .hipTurnP4, label: "Hip Turn", unit: "°",
            summary: "Pelvis rotation from address to the top of the backswing (P4).",
            ideal: 38...55, display: 0...90, higherIsBetter: true,
            views: [.downTheLine, .faceOn, .fused], dependsOnOrientation: true,
            plausible: 5...90, tolerance: 8, scoreComponent: "Turn / 6DOF"),
        MetricDefinition(
            id: .spineAngleP1, label: "Spine Angle", unit: "°",
            summary: "Forward tilt of the chest from vertical at address (P1).",
            ideal: 28...40, display: 10...55, higherIsBetter: nil,
            views: [.downTheLine, .faceOn, .fused], dependsOnOrientation: false,
            plausible: 15...55, tolerance: 3, scoreComponent: "Posture"),
        MetricDefinition(
            id: .spineAngleChangeP7, label: "Spine Angle Change at Impact", unit: "°",
            summary: "How much the chest's forward bend changes from address to impact (P7).",
            ideal: -4...4, display: -15...15, higherIsBetter: nil,
            views: [.downTheLine, .faceOn, .fused], dependsOnOrientation: false,
            plausible: nil, tolerance: nil, scoreComponent: "Posture"),
        MetricDefinition(
            id: .pelvisSwayMax, label: "Pelvis Sway", unit: "in",
            summary: "Largest lateral pelvis shift away from its address position at any checkpoint.",
            ideal: 0...2, display: 0...6, higherIsBetter: false,
            views: [.faceOn, .fused], dependsOnOrientation: false,
            plausible: nil, tolerance: nil, scoreComponent: nil),
        MetricDefinition(
            id: .pelvisThrustP7, label: "Pelvis Thrust at Impact", unit: "in",
            summary: "How far the pelvis has moved toward or away from the ball by impact (P7) — early extension.",
            ideal: 0...1.5, display: 0...5, higherIsBetter: false,
            views: [.downTheLine, .fused], dependsOnOrientation: false,
            plausible: nil, tolerance: nil, scoreComponent: nil),
        MetricDefinition(
            id: .xFactorP5, label: "X-Factor at Transition", unit: "°",
            summary: "Shoulder-hip separation at transition (P5): chest turn minus pelvis turn since address.",
            ideal: 35...50, display: 0...75, higherIsBetter: true,
            views: [.downTheLine, .faceOn, .fused], dependsOnOrientation: true,
            plausible: 5...80, tolerance: 8, scoreComponent: nil),
    ]

    private static let byID: [MetricID: MetricDefinition] =
        Dictionary(uniqueKeysWithValues: all.map { ($0.id, $0) })
    private static let byLabel: [String: MetricDefinition] =
        Dictionary(uniqueKeysWithValues: all.map { ($0.label, $0) })

    public static func definition(_ id: MetricID) -> MetricDefinition? { byID[id] }
    public static func definition(label: String) -> MetricDefinition? { byLabel[label] }
}

// MARK: - Measurement error and verdicts

/// A ± uncertainty on one measured value, with where the figure comes from.
public struct MeasurementError: Codable, Sendable, Equatable {
    public enum Basis: String, Codable, Sendable {
        /// The metric's documented tolerance (docs/VALIDATION.md).
        case validationTolerance = "validation_tolerance"
        /// Propagated from checkpoint timing resolved to ±1 sampled frame.
        case frameTiming = "frame_timing"
    }
    public var plusMinus: Double
    public var basis: Basis
    public init(plusMinus: Double, basis: Basis) {
        self.plusMinus = abs(plusMinus); self.basis = basis
    }
}

/// How a value sits against a range, accounting for its measurement error: a value
/// outside the range by less than its ± can't honestly be called outside it.
public enum MetricVerdict: String, Codable, Sendable {
    case within
    case borderlineLow = "borderline_low"
    case borderlineHigh = "borderline_high"
    case low
    case high
    /// Withheld (`.unavailable`) or non-finite — no verdict is claimed.
    case notJudged = "not_judged"

    /// Clearly outside the range — more than the measurement error away from it.
    public var isOutside: Bool { self == .low || self == .high }
    public var isBorderline: Bool { self == .borderlineLow || self == .borderlineHigh }
}
