// SwingReport — the single artifact the measurement layer produces and everything else
// consumes (analysis UI, 3D avatar, coaching, history). Coaching is grounded ONLY in
// what's in here: numbers first, words second.
import Foundation
import simd

public enum CaptureView: String, Codable, Sendable {
    case downTheLine, faceOn, fused
}

/// P-system checkpoints. p1 address … p7 impact … p10 finish.
public enum SwingPosition: Int, Codable, CaseIterable, Sendable, Comparable {
    case p1 = 1, p2, p3, p4, p5, p6, p7, p8, p9, p10
    public static func < (a: Self, b: Self) -> Bool { a.rawValue < b.rawValue }

    public var shortName: String { "P\(rawValue)" }
    public var name: String {
        switch self {
        case .p1: "Address"; case .p2: "Takeaway"; case .p3: "Lead Arm Parallel"
        case .p4: "Top"; case .p5: "Transition"; case .p6: "Delivery"
        case .p7: "Impact"; case .p8: "Release"; case .p9: "Follow-Through"
        case .p10: "Finish"
        }
    }
    /// The four headline checkpoints surfaced by default in the scrubber.
    public static let headline: [SwingPosition] = [.p1, .p4, .p7, .p10]
}

public struct CheckpointMark: Codable, Sendable {
    public var position: SwingPosition
    public var time: Double
    public var frameIndex: Int
    public init(position: SwingPosition, time: Double, frameIndex: Int) {
        self.position = position; self.time = time; self.frameIndex = frameIndex
    }
}

/// A measured quantity displayed against its ideal band.
public enum MeasurementProvenance: String, Codable, Sendable {
    case measured
    case interpolated
    case inferred
    case unavailable
}

public struct MeasurementQuality: Codable, Sendable, Equatable {
    public var confidence: Double
    public var coverage: Double
    public var provenance: MeasurementProvenance
    public var warnings: [String]

    public init(confidence: Double, coverage: Double,
                provenance: MeasurementProvenance, warnings: [String] = []) {
        self.confidence = min(1, max(0, confidence))
        self.coverage = min(1, max(0, coverage))
        self.provenance = provenance
        self.warnings = warnings
    }
}

public struct ReportQuality: Codable, Sendable, Equatable {
    public var twoDCoverage: Double
    public var threeDCoverage: Double
    public var checkpointConfidence: Double
    public var orientationConfidence: Double
    public var planeBasis: PlaneAnalysis.Basis?
    public var warnings: [String]

    public init(twoDCoverage: Double, threeDCoverage: Double,
                checkpointConfidence: Double, orientationConfidence: Double,
                planeBasis: PlaneAnalysis.Basis?, warnings: [String] = []) {
        self.twoDCoverage = min(1, max(0, twoDCoverage))
        self.threeDCoverage = min(1, max(0, threeDCoverage))
        self.checkpointConfidence = min(1, max(0, checkpointConfidence))
        self.orientationConfidence = min(1, max(0, orientationConfidence))
        self.planeBasis = planeBasis
        self.warnings = warnings
    }
}

public struct MetricValue: Codable, Sendable {
    /// Stable identity (see MetricCatalog). Inferred from `label` when not given —
    /// including when decoding a report written before ids — so a known metric always
    /// has one. nil only for a label the catalog doesn't define.
    public var metricID: MetricID?
    public var label: String
    public var value: Double
    public var unit: String              // "°", ":1", "in", "s"
    public var idealLow: Double
    public var idealHigh: Double
    public var displayLow: Double        // meter range
    public var displayHigh: Double
    public var higherIsBetter: Bool?     // nil = band-centered
    public var quality: MeasurementQuality?
    /// ± uncertainty of this value. nil = not characterised (no ± is claimed).
    public var error: MeasurementError?

    public init(id: MetricID? = nil, label: String, value: Double, unit: String,
                ideal: ClosedRange<Double>, display: ClosedRange<Double>,
                higherIsBetter: Bool? = nil,
                quality: MeasurementQuality? = nil,
                error: MeasurementError? = nil) {
        self.metricID = id ?? MetricID(label: label)
        self.label = label; self.value = value; self.unit = unit
        self.idealLow = ideal.lowerBound; self.idealHigh = ideal.upperBound
        self.displayLow = display.lowerBound; self.displayHigh = display.upperBound
        self.higherIsBetter = higherIsBetter
        self.quality = quality
        self.error = error
    }

    /// A metric built from its catalog definition — bands, unit, and label all come
    /// from the one source of truth.
    public init(_ definition: MetricDefinition, value: Double,
                quality: MeasurementQuality? = nil, error: MeasurementError? = nil) {
        self.init(id: definition.id, label: definition.label, value: value, unit: definition.unit,
                  ideal: definition.ideal, display: definition.display,
                  higherIsBetter: definition.higherIsBetter, quality: quality, error: error)
    }

    private enum CodingKeys: String, CodingKey {
        case metricID, label, value, unit, idealLow, idealHigh, displayLow, displayHigh
        case higherIsBetter, quality, error
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        label = try c.decode(String.self, forKey: .label)
        value = try c.decode(Double.self, forKey: .value)
        unit = try c.decode(String.self, forKey: .unit)
        idealLow = try c.decode(Double.self, forKey: .idealLow)
        idealHigh = try c.decode(Double.self, forKey: .idealHigh)
        displayLow = try c.decode(Double.self, forKey: .displayLow)
        displayHigh = try c.decode(Double.self, forKey: .displayHigh)
        higherIsBetter = try c.decodeIfPresent(Bool.self, forKey: .higherIsBetter)
        quality = try c.decodeIfPresent(MeasurementQuality.self, forKey: .quality)
        error = try c.decodeIfPresent(MeasurementError.self, forKey: .error)
        metricID = try c.decodeIfPresent(MetricID.self, forKey: .metricID) ?? MetricID(label: label)
    }

    public var definition: MetricDefinition? { metricID.flatMap(MetricCatalog.definition) }

    public var inBand: Bool { value >= idealLow && value <= idealHigh }

    /// The verdict against this metric's own ideal band.
    public var verdict: MetricVerdict { verdict(against: idealLow...max(idealLow, idealHigh)) }

    /// The verdict against any range (the ideal band, or a pro reference zone). A value
    /// outside the range by no more than its measurement error is `borderline`, not a
    /// fault: the measurement can't tell it apart from in-range. A withheld value gets no
    /// verdict at all.
    public func verdict(against range: ClosedRange<Double>) -> MetricVerdict {
        guard quality?.provenance != .unavailable, value.isFinite else { return .notJudged }
        if range.contains(value) { return .within }
        let slack = error?.plusMinus ?? 0
        if value < range.lowerBound {
            return range.lowerBound - value <= slack ? .borderlineLow : .low
        }
        return value - range.upperBound <= slack ? .borderlineHigh : .high
    }
    public var fill: Double { // 0…1 position on the meter
        guard displayHigh > displayLow else { return 0 }
        return min(1, max(0, (value - displayLow) / (displayHigh - displayLow)))
    }
    public var bandFill: ClosedRange<Double> {
        guard displayHigh > displayLow else { return 0...0 }
        let a = min(1, max(0, (idealLow - displayLow) / (displayHigh - displayLow)))
        let b = min(1, max(0, (idealHigh - displayLow) / (displayHigh - displayLow)))
        return a...b
    }
}

/// Six degrees of freedom for one body segment (pelvis or chest), all vs address.
/// Angles in degrees, translations in inches (display convention from Sportsbox).
public struct SixDOF: Codable, Sendable {
    public var turn: Double, bend: Double, sideBend: Double
    public var sway: Double, lift: Double, thrust: Double
    public init(turn: Double = 0, bend: Double = 0, sideBend: Double = 0,
                sway: Double = 0, lift: Double = 0, thrust: Double = 0) {
        self.turn = turn; self.bend = bend; self.sideBend = sideBend
        self.sway = sway; self.lift = lift; self.thrust = thrust
    }
}

/// Kinematic sequence measurement: who peaked when, in what order.
public struct KinematicSequence: Codable, Sendable {
    public enum Segment: String, Codable, CaseIterable, Sendable {
        case pelvis, torso, leadArm, club   // club == grip proxy
    }
    public struct Peak: Codable, Sendable {
        public var segment: Segment
        public var time: Double             // seconds, downswing-relative
        public var peakDegPerSec: Double
        public init(segment: Segment, time: Double, peakDegPerSec: Double) {
            self.segment = segment; self.time = time; self.peakDegPerSec = peakDegPerSec
        }
    }
    public var peaks: [Peak]                // in temporal order
    public var idealOrder: [Segment] { [.pelvis, .torso, .leadArm, .club] }
    public var isInOrder: Bool {
        peaks.map(\.segment) == [Segment.pelvis, .torso, .leadArm, .club]
    }
    /// WS-C: pelvis and torso peaks within this window (≈1 frame @30fps) make the
    /// downswing peak *order* noise rather than signal — the two segments share the
    /// pose model's yaw component, so a sub-frame gap can't be resolved.
    public static let degenerateWindow = 0.033
    /// True when pelvis and torso peak essentially together — an unresolvable order.
    public var isDegenerate: Bool {
        guard peaks.count == 4,
              let pelvis = peaks.first(where: { $0.segment == .pelvis })?.time,
              let torso = peaks.first(where: { $0.segment == .torso })?.time
        else { return false }
        return abs(torso - pelvis) < Self.degenerateWindow
    }
    /// Angular-velocity traces for the sequence graph (deg/s), sampled at `times`.
    public var times: [Double]
    public var series: [Segment: [Double]]
    /// True when the body-orientation stream was untrusted for a substantial share
    /// of the downswing (Vision's orientation estimate can degrade around the top —
    /// see docs/VALIDATION.md). Peak ORDER should then not be treated as a fault
    /// signal; the score treats sequence as neutral. Optional for JSON
    /// compatibility with older fixtures (absent = confident).
    public var lowConfidence: Bool?
    public init(peaks: [Peak], times: [Double] = [], series: [Segment: [Double]] = [:],
                lowConfidence: Bool? = nil) {
        self.peaks = peaks; self.times = times; self.series = series
        self.lowConfidence = lowConfidence
    }
}

/// Swing-plane measurement (down-the-line). Signed deviations: + is steep/above the
/// base plane (over the top), − is shallow/under.
public struct PlaneAnalysis: Codable, Sendable {
    /// How the base plane line was obtained. nil = plane analysis unavailable
    /// (shaft and ball detection both failed their quality gates, or face-on view);
    /// deviations are then empty — a missing plane is never invented.
    public enum Basis: String, Codable, Sendable {
        case shaftDetected      // shaft line found in the address video frame
        case gripBallLine       // fallback: address grip → detected ball
    }
    public var basePlaneAngle: Double            // deg from horizontal, address shaft plane
    public var deviationByPosition: [SwingPosition: Double]  // grip-path deviation, deg
    public var stateByPosition: [SwingPosition: PlaneState]
    /// The base plane line in normalized image space (top-left origin), for drawing
    /// directly over the video: [ground/ball end, upper end]. nil when the shaft
    /// couldn't be measured (never fabricate it).
    public var basePlaneLine2D: [SIMD2<Double>]?
    public var basis: Basis?
    /// 3D cross-check: inclination of the downswing grip-path plane minus the
    /// backswing grip-path plane (deg, + = downswing steeper, an over-the-top
    /// signature). From grip3 in the yaw-stabilized frame; lower trust than the
    /// 2D image-space numbers (see VALIDATION.md).
    public var planeShift3D: Double?
    public init(basePlaneAngle: Double,
                deviationByPosition: [SwingPosition: Double],
                stateByPosition: [SwingPosition: PlaneState],
                basePlaneLine2D: [SIMD2<Double>]? = nil,
                basis: Basis? = nil,
                planeShift3D: Double? = nil) {
        self.basePlaneAngle = basePlaneAngle
        self.deviationByPosition = deviationByPosition
        self.stateByPosition = stateByPosition
        self.basePlaneLine2D = basePlaneLine2D
        self.basis = basis
        self.planeShift3D = planeShift3D
    }
}

public enum Handedness: String, Codable, Sendable {
    case right, left
    /// The target-side (lead) arm: left for a right-handed golfer.
    public var leadIsLeft: Bool { self == .right }
}

public enum PlaneState: String, Codable, Sendable {
    case on, over, under, neutral
}

public enum MarkerKind: String, Codable, Sendable { case good, fault }

/// A tappable annotation pinned to a joint at a checkpoint.
public struct SwingMarker: Codable, Identifiable, Sendable {
    public var id: String
    public var position: SwingPosition
    public var joint: Joint
    public var kind: MarkerKind
    public var title: String
    public var detail: String
    public init(id: String, position: SwingPosition, joint: Joint, kind: MarkerKind,
                title: String, detail: String) {
        self.id = id; self.position = position; self.joint = joint; self.kind = kind
        self.title = title; self.detail = detail
    }
}

public struct SwingScore: Codable, Sendable {
    public enum Availability: String, Codable, Sendable {
        case available
        case insufficientData
    }
    public struct Component: Codable, Sendable {
        public var label: String
        public var score: Double     // 0…1
        public var weight: Double
        /// The measured metrics this component was scored from (empty for the
        /// kinematic sequence, which is not a single metric). nil in legacy reports.
        public var metricIDs: [MetricID]?
        public init(label: String, score: Double, weight: Double, metricIDs: [MetricID]? = nil) {
            self.label = label; self.score = score; self.weight = weight
            self.metricIDs = metricIDs
        }

        /// Points of the 100 this component cost: its weight times how far short of a
        /// perfect component score it fell. Across components these sum to
        /// 100 − the unrounded total.
        public var pointsLost: Double { max(0, 1 - score) * weight * 100 }
    }
    public var total: Int            // 0…100
    public var components: [Component]
    public var availability: Availability?
    public init(total: Int, components: [Component],
                availability: Availability? = nil) {
        self.total = total; self.components = components
        self.availability = availability
    }

    /// nil is a legacy report written before confidence gating and remains visible.
    public var isAvailable: Bool { availability != .insufficientData }

    /// Components that cost at least half a point, biggest loss first — the "what cost
    /// you points" card. Empty when the score is unavailable: a withheld total has no
    /// honest breakdown.
    public var pointLosers: [Component] {
        guard isAvailable else { return [] }
        return components
            .filter { $0.pointsLost >= 0.5 }
            .sorted { $0.pointsLost > $1.pointsLost }
    }
}

// MARK: - Coaching (interpretation layer output)

public struct CoachGoal: Codable, Identifiable, Sendable {
    public var id: String { title }
    public var priority: Int
    public var title: String
    public var detail: String
    public var metricLabel: String
    public var current: String
    public var target: String
    public var drill: String
    public var drillDetail: String
    /// Short external-focus imperative for the on-frame canvas caption — names the
    /// club/target/effect, never a body part ("Drop the club into the corridor").
    /// Optional for JSON compatibility with older reports (absent = derive from title).
    public var cue: String?
    /// The measured metric this goal is grounded in, when it is exactly one catalog
    /// metric. Resolvers prefer it over matching `metricLabel` text. nil for goals not
    /// tied to one metric (sequence, capture, plane at P6) and for legacy/Claude goals.
    public var metricID: MetricID?
    public init(priority: Int, title: String, detail: String, metricLabel: String,
                current: String, target: String, drill: String, drillDetail: String,
                cue: String? = nil, metricID: MetricID? = nil) {
        self.priority = priority; self.title = title; self.detail = detail
        self.metricLabel = metricLabel; self.current = current; self.target = target
        self.drill = drill; self.drillDetail = drillDetail; self.cue = cue
        self.metricID = metricID
    }
}

public enum CoachingSource: String, Codable, Sendable { case claude, rules }

public struct CoachingPlan: Codable, Sendable {
    public var verdict: String           // one-line editorial pull-quote
    public var goals: [CoachGoal]        // priority-ordered, earliest chain link first
    public var source: CoachingSource
    public init(verdict: String, goals: [CoachGoal], source: CoachingSource) {
        self.verdict = verdict; self.goals = goals; self.source = source
    }
}

// MARK: - The report

public struct SwingReport: Codable, Identifiable, Sendable {
    public var id: UUID
    public var date: Date
    public var club: String
    public var view: CaptureView
    public var videoFileName: String?    // relative to the app's swings directory
    public var duration: Double
    public var frameRate: Double

    public var frames: [PoseFrame]
    public var checkpoints: [CheckpointMark]
    public var plane: PlaneAnalysis
    public var sequence: KinematicSequence
    public var pelvisDOF: [SwingPosition: SixDOF]
    public var chestDOF: [SwingPosition: SixDOF]
    public var metrics: [MetricValue]
    public var markers: [SwingMarker]
    public var score: SwingScore
    public var coaching: CoachingPlan?
    // Optional post-v1 additions (JSON-compatible: absent in old fixtures).
    /// Detected automatically from the tracks (wrist stacking at address + trail-elbow
    /// fold at the top). nil only for legacy reports.
    public var handedness: Handedness?
    /// The analyzed window in the source video's own timeline. `frames[].time` and
    /// checkpoint times are source-video times inside this window.
    public var windowStart: Double?
    public var windowEnd: Double?
    /// Source video pixel dimensions (orientation applied) — overlays need the aspect.
    public var videoWidth: Double?
    public var videoHeight: Double?
    public var schemaVersion: Int?
    public var quality: ReportQuality?

    public init(id: UUID = UUID(), date: Date = .init(), club: String, view: CaptureView,
                videoFileName: String? = nil, duration: Double, frameRate: Double,
                frames: [PoseFrame], checkpoints: [CheckpointMark], plane: PlaneAnalysis,
                sequence: KinematicSequence,
                pelvisDOF: [SwingPosition: SixDOF], chestDOF: [SwingPosition: SixDOF],
                metrics: [MetricValue], markers: [SwingMarker], score: SwingScore,
                coaching: CoachingPlan? = nil,
                handedness: Handedness? = nil,
                windowStart: Double? = nil, windowEnd: Double? = nil,
                videoWidth: Double? = nil, videoHeight: Double? = nil,
                schemaVersion: Int? = nil, quality: ReportQuality? = nil) {
        self.id = id; self.date = date; self.club = club; self.view = view
        self.videoFileName = videoFileName; self.duration = duration; self.frameRate = frameRate
        self.frames = frames; self.checkpoints = checkpoints; self.plane = plane
        self.sequence = sequence; self.pelvisDOF = pelvisDOF; self.chestDOF = chestDOF
        self.metrics = metrics; self.markers = markers; self.score = score
        self.coaching = coaching
        self.handedness = handedness
        self.windowStart = windowStart; self.windowEnd = windowEnd
        self.videoWidth = videoWidth; self.videoHeight = videoHeight
        self.schemaVersion = schemaVersion; self.quality = quality
    }

    /// Metrics the coaching + canvas layers are allowed to advise on: everything the
    /// pipeline still trusts. A withheld (`.unavailable`) metric keeps its value for the
    /// record but must never drive a goal, a hard target, or an on-frame overlay.
    /// `.interpolated`/`.inferred` are included (usable but flagged so advice can hedge).
    public var coachableMetrics: [MetricValue] {
        metrics.filter { ($0.quality?.provenance ?? .measured) != .unavailable }
    }

    /// The metric with a stable id, withheld or not.
    public func metric(_ id: MetricID) -> MetricValue? {
        metrics.first { $0.metricID == id }
    }

    public func mark(_ p: SwingPosition) -> CheckpointMark? {
        checkpoints.first { $0.position == p }
    }
    public func frame(at time: Double) -> PoseFrame? {
        guard !frames.isEmpty else { return nil }
        var low = 0
        var high = frames.count
        while low < high {
            let middle = low + (high - low) / 2
            if frames[middle].time < time { low = middle + 1 } else { high = middle }
        }
        if low == 0 { return frames[0] }
        if low == frames.count { return frames[frames.count - 1] }
        let before = frames[low - 1]
        let after = frames[low]
        return abs(before.time - time) <= abs(after.time - time) ? before : after
    }
}
