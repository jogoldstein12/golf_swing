// Structured fault checks: one finding per thing the report can judge — the kinematic
// sequence plus every metric — each resolved to pass / borderline / fault / not judged.
// Findings are derived only from what the report already holds, with the same honesty
// rules as everything else: a withheld metric or an unresolvable sequence is "not
// judged", never a pass and never a fault, and a value outside its band by less than
// its ± is "borderline", not a fault.
import Foundation

public struct SwingFinding: Codable, Identifiable, Equatable, Sendable {
    public enum Status: String, Codable, Sendable {
        case pass
        /// Outside the ideal band by no more than the measurement error.
        case borderline
        case fault
        /// Couldn't be measured well enough to judge either way.
        case notJudged = "not_judged"
    }

    /// Stable check id: `sequence_order`, or the metric's id.
    public var id: String
    public var title: String
    public var status: Status
    /// One quantified sentence.
    public var summary: String
    public var metricID: MetricID?
    /// The checkpoint the finding is best seen at.
    public var position: SwingPosition?
    /// Fault-chain tier (1 sequence … 5 turn) — lower is fixed first.
    public var chainTier: Int
    /// How far outside the band, in half-band-widths (0 when not a fault).
    public var severity: Double
    /// What it usually means, for a fault or borderline finding.
    public var meaning: String?
    public var drill: Drill?

    public init(id: String, title: String, status: Status, summary: String,
                metricID: MetricID? = nil, position: SwingPosition? = nil, chainTier: Int,
                severity: Double = 0, meaning: String? = nil, drill: Drill? = nil) {
        self.id = id; self.title = title; self.status = status; self.summary = summary
        self.metricID = metricID; self.position = position; self.chainTier = chainTier
        self.severity = severity; self.meaning = meaning; self.drill = drill
    }
}

public enum SwingFindings {
    /// Every check, ordered for reading: faults first (earliest chain link, then most
    /// severe), then borderline, then passes, then what couldn't be judged.
    public static func evaluate(_ report: SwingReport) -> [SwingFinding] {
        var out: [SwingFinding] = []
        if let sequence = sequenceFinding(report.sequence) { out.append(sequence) }
        out.append(contentsOf: report.metrics.map(metricFinding))
        return out.enumerated().sorted { a, b in
            let (x, y) = (a.element, b.element)
            if rank(x.status) != rank(y.status) { return rank(x.status) < rank(y.status) }
            if x.chainTier != y.chainTier { return x.chainTier < y.chainTier }
            if x.severity != y.severity { return x.severity > y.severity }
            return a.offset < b.offset
        }.map(\.element)
    }

    /// The findings worth leading with: confirmed faults, earliest chain link first.
    public static func keyFindings(_ report: SwingReport) -> [SwingFinding] {
        evaluate(report).filter { $0.status == .fault }
    }

    public struct Tally: Equatable, Sendable {
        public var pass = 0, borderline = 0, fault = 0, notJudged = 0
    }

    public static func tally(_ findings: [SwingFinding]) -> Tally {
        var t = Tally()
        for f in findings {
            switch f.status {
            case .pass: t.pass += 1
            case .borderline: t.borderline += 1
            case .fault: t.fault += 1
            case .notJudged: t.notJudged += 1
            }
        }
        return t
    }

    private static func rank(_ status: SwingFinding.Status) -> Int {
        switch status {
        case .fault: 0
        case .borderline: 1
        case .pass: 2
        case .notJudged: 3
        }
    }

    // MARK: - Sequence

    public static func sequenceFinding(_ sequence: KinematicSequence) -> SwingFinding? {
        guard !sequence.peaks.isEmpty else { return nil }
        func finding(_ status: SwingFinding.Status, _ summary: String, severity: Double = 0) -> SwingFinding {
            SwingFinding(
                id: "sequence_order", title: "Kinematic sequence", status: status, summary: summary,
                position: .p5, chainTier: 1, severity: severity,
                meaning: status == .fault ? SwingKnowledge.sequenceWhenBroken : nil,
                drill: status == .fault ? SwingKnowledge.sequenceDrill : nil)
        }
        guard sequence.peaks.count == 4 else {
            return finding(.notJudged, "Not every segment's peak speed could be found, so the downswing order wasn't judged.")
        }
        if sequence.lowConfidence == true {
            return finding(.notJudged, "Body rotation was too unsteady through the downswing to judge the order the segments fired in.")
        }
        if sequence.isDegenerate {
            return finding(.notJudged, "Pelvis and torso peaked within a frame of each other, so their order couldn't be resolved.")
        }
        let actual = sequence.peaks.sorted { $0.time < $1.time }.map(\.segment)
        if actual == sequence.idealOrder {
            return finding(.pass, "Peak speeds arrive in order: pelvis, torso, lead arm, club.")
        }
        let outOfPlace = zip(actual, sequence.idealOrder).filter { $0 != $1 }.count
        let names = actual.map(segmentName).joined(separator: ", ")
        return finding(.fault, "Peak speeds arrive \(names) — not the ground-up order of pelvis, torso, lead arm, club.",
                       severity: Double(outOfPlace) / 2)
    }

    private static func segmentName(_ segment: KinematicSequence.Segment) -> String {
        switch segment {
        case .pelvis: "pelvis"
        case .torso: "torso"
        case .leadArm: "lead arm"
        case .club: "club"
        }
    }

    // MARK: - Metrics

    public static func metricFinding(_ m: MetricValue) -> SwingFinding {
        let knowledge = m.metricID.flatMap(SwingKnowledge.knowledge)
        let verdict = m.verdict
        let value = MetricFormat.value(m), band = MetricFormat.band(m)
        let status: SwingFinding.Status
        let summary: String
        switch verdict {
        case .within:
            status = .pass
            summary = "\(value) — inside the ideal \(band)."
        case .borderlineLow, .borderlineHigh:
            status = .borderline
            let side = verdict == .borderlineLow ? "under" : "over"
            let slack = MetricFormat.plusMinus(m).map { "within the \($0) this can measure" } ?? "within measurement error"
            summary = "\(value) — just \(side) the ideal \(band), but \(slack)."
        case .low, .high:
            status = .fault
            summary = "\(value) — \(verdict == .low ? "below" : "above") the ideal \(band)."
        case .notJudged:
            status = .notJudged
            summary = m.quality?.warnings.last ?? "This couldn't be measured reliably on this swing."
        }
        let judged = status == .fault || status == .borderline
        return SwingFinding(
            id: m.metricID?.rawValue ?? m.label, title: m.label, status: status, summary: summary,
            metricID: m.metricID, position: knowledge?.checkpoint,
            chainTier: knowledge?.chainTier ?? 6,
            severity: status == .fault ? bandOvershoot(m) : 0,
            meaning: judged ? knowledge?.explanation(for: verdict) : nil,
            drill: judged ? knowledge?.drill(for: verdict) : nil)
    }

    /// Distance outside the ideal band in half-band-widths.
    static func bandOvershoot(_ m: MetricValue) -> Double {
        guard !m.inBand, m.value.isFinite else { return 0 }
        let overshoot = m.value < m.idealLow ? m.idealLow - m.value : m.value - m.idealHigh
        let halfWidth = (m.idealHigh - m.idealLow) / 2
        return halfWidth > 0 ? overshoot / halfWidth : 1
    }
}
