// Pure presentation logic for the measurement rows and the score breakdown: ± text,
// borderline captions, tour-zone placement, and the "what cost points" rows. No SwiftUI,
// so it is unit-testable; the views in AnalysisComponents only lay these strings out.
import Foundation
import SwingKit

enum MetricPresentation {

    // MARK: - Measurement error and verdict

    /// "±8°", "±0.4" (ratios), "±0.5in"; nil when the metric carries no characterised ±.
    static func plusMinus(_ m: MetricValue) -> String? {
        guard let error = m.error, m.quality?.provenance != .unavailable else { return nil }
        let unit = m.unit == ":1" ? "" : m.unit
        return "±" + trimmed(error.plusMinus) + unit
    }

    /// A caption only when the value sits outside the ideal band by less than its ±: the
    /// meter alone would read as a fault the measurement can't confirm.
    static func verdictCaption(_ m: MetricValue) -> String? {
        let side: String
        switch m.verdict {
        case .borderlineLow: side = "under"
        case .borderlineHigh: side = "over"
        default: return nil
        }
        let error = plusMinus(m).map { "the \($0) this can measure" } ?? "measurement error"
        return "Just \(side) the ideal band, but within \(error) — not a confirmed fault."
    }

    // MARK: - Pro reference

    /// The pro reference range for a metric in a report, or nil when no reference set is
    /// loaded, the metric has no id, or the set has no range for it. Withheld metrics get
    /// no comparison.
    static func reference(for m: MetricValue, in report: SwingReport,
                          set: ProReferenceSet?, cohort: ReferenceCohort = .all) -> ReferenceLookup? {
        guard let set, let id = m.metricID, m.quality?.provenance != .unavailable else { return nil }
        return set.range(for: id, view: report.view, cohort: cohort)
    }

    /// "Tour typical 91–97° · 24 swings", noting a pooled fallback.
    static func referenceCaption(_ lookup: ReferenceLookup, unit: String) -> String {
        let r = lookup.range
        let unitText = unit == ":1" ? ":1" : unit
        let zone = "Tour typical \(trimmed(r.typicalLow))–\(trimmed(r.typicalHigh))\(unitText)"
        let count = r.swingCount == 1 ? "1 swing" : "\(r.swingCount) swings"
        return lookup.isPooledFallback
            ? "\(zone) · all tour swings, \(count)"
            : "\(zone) · \(count)"
    }

    /// Where a range sits on a metric's meter, as 0…1 fractions of its display range.
    static func fill(_ range: ClosedRange<Double>, on m: MetricValue) -> ClosedRange<Double> {
        guard m.displayHigh > m.displayLow else { return 0...0 }
        func f(_ v: Double) -> Double { min(1, max(0, (v - m.displayLow) / (m.displayHigh - m.displayLow))) }
        return f(range.lowerBound)...f(range.upperBound)
    }

    // MARK: - What cost points

    struct PointsLostRow: Equatable {
        var label: String
        /// "−6"
        var points: String
        /// The measured metrics behind the component, e.g. "Swing Plane +4.2°".
        var detail: String?
    }

    /// The score's components ranked by points lost (see `SwingScore.pointLosers`), each
    /// with the metrics it was scored from. Empty when the score is withheld.
    static func pointsLostRows(_ report: SwingReport) -> [PointsLostRow] {
        report.score.pointLosers.map { component in
            let metrics = (component.metricIDs ?? []).compactMap { report.metric($0) }
            let detail: String?
            if component.label == "Sequence" {
                detail = "Downswing peak order"
            } else if metrics.isEmpty {
                detail = nil
            } else {
                detail = metrics.map { "\($0.label) \(valueText($0))" }.joined(separator: " · ")
            }
            return PointsLostRow(
                label: componentTitle(component.label),
                points: "−" + String(Int(component.pointsLost.rounded())),
                detail: detail)
        }
    }

    static func componentTitle(_ label: String) -> String {
        label == "Turn / 6DOF" ? "Turn" : label
    }

    /// A metric value with its unit; signed when the band is centered on zero (plane,
    /// spine change), so direction reads.
    static func valueText(_ m: MetricValue) -> String {
        let signed = m.idealLow < 0 && m.idealHigh > 0 && m.value > 0
        return (signed ? "+" : "") + trimmed(m.value) + m.unit
    }

    static func trimmed(_ v: Double) -> String {
        let rounded = (v * 10).rounded() / 10
        return rounded == rounded.rounded() ? String(Int(rounded)) : String(format: "%.1f", rounded)
    }
}
