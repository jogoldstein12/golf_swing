// Pure content for the metric detail sheet and the checks summary: every string the
// views show, derived from the report and SwingKit's knowledge base. No SwiftUI, so the
// honesty rules (withheld → no number, borderline → not a fault) are unit-tested.
import Foundation
import SwingKit

/// How a reading should be coloured. Fairway is rationed to "good"; brick to a confirmed
/// fault; an on-the-edge reading is amber, never brick.
enum ReadingTone: Equatable {
    case good, edge, fault, muted
}

struct MetricDetailContent: Equatable {
    struct Trend: Equatable {
        /// Same-club, same-view readings, oldest first, this swing last. Measured only.
        var values: [Double]
        var caption: String
    }

    var title: String
    /// nil when the metric was withheld — a distrusted value is never shown.
    var valueText: String?
    var plusMinus: String?
    var statusLabel: String
    var tone: ReadingTone
    var bandText: String
    var checkpoint: String?
    var whatItIs: String?
    var whyItMatters: String?
    /// What this reading means for this swing.
    var reading: String
    var drill: Drill?
    /// A standing limitation of the measurement.
    var caveat: String?
    /// Where the ± comes from, or why there isn't one.
    var errorNote: String?
    var referenceCaption: String?
    var trend: Trend?

    static func status(for m: MetricValue) -> (label: String, tone: ReadingTone) {
        switch m.verdict {
        case .within: ("In range", .good)
        case .borderlineLow, .borderlineHigh: ("On the edge", .edge)
        case .low: ("Below ideal", .fault)
        case .high: ("Above ideal", .fault)
        case .notJudged: ("Not measured", .muted)
        }
    }

    static func make(metric m: MetricValue, report: SwingReport, history: [SwingReport] = [],
                     referenceSet: ProReferenceSet? = nil) -> MetricDetailContent {
        let knowledge = m.metricID.flatMap(SwingKnowledge.knowledge)
        let verdict = m.verdict
        let (statusLabel, tone) = status(for: m)
        let withheld = verdict == .notJudged

        let reading: String
        switch verdict {
        case .within:
            reading = "Inside the ideal band. Nothing to change here — keep it while you work on the rest."
        case .borderlineLow, .borderlineHigh:
            let lead = MetricPresentation.verdictCaption(m) ?? "Just outside the ideal band, within measurement error."
            let meaning = knowledge?.explanation(for: verdict).map { " If it holds over your next few swings: \(lowercasedFirst($0))" } ?? ""
            reading = lead + meaning
        case .low, .high:
            reading = knowledge?.explanation(for: verdict)
                ?? "Outside the ideal band by more than this measurement's error."
        case .notJudged:
            reading = m.quality?.warnings.first(where: { !$0.isEmpty })
                ?? "This couldn't be measured reliably on this swing, so no number is shown."
        }

        var errorNote: String?
        if !withheld {
            if let error = m.error, let text = MetricPresentation.plusMinus(m) {
                switch error.basis {
                case .validationTolerance:
                    errorNote = "\(text) is how closely phone video can pin this down — its documented tolerance. A reading outside the band by less than that is called on the edge, not a fault."
                case .frameTiming:
                    errorNote = "\(text) comes from frame timing: each checkpoint is known to within one video frame. A higher frame rate tightens it."
                }
            } else if m.quality?.provenance == .measured || m.quality == nil {
                errorNote = "No measurement error has been characterised for this metric yet, so none is shown."
            }
            if let provenance = m.quality?.provenance, provenance != .measured {
                errorNote = "Estimated: part of this swing was hard to track, so treat this reading as approximate."
            }
        }

        var trend: Trend?
        if let id = m.metricID, !withheld {
            let values = history.compactMap { past -> Double? in
                guard let reading = past.metric(id), reading.verdict != .notJudged else { return nil }
                return reading.value
            }
            if values.count >= 2 {
                let inRange = values.filter { m.idealLow...max(m.idealLow, m.idealHigh) ~= $0 }.count
                trend = Trend(values: values,
                              caption: "Last \(values.count) swings with your \(report.club) · \(inRange) in range")
            }
        }

        let judged = tone == .fault || tone == .edge
        return MetricDetailContent(
            title: m.label,
            valueText: withheld ? nil : MetricFormat.value(m),
            plusMinus: withheld ? nil : MetricPresentation.plusMinus(m),
            statusLabel: statusLabel, tone: tone,
            bandText: "Ideal " + MetricFormat.band(m),
            checkpoint: knowledge.map { "\($0.checkpoint.name) · \($0.checkpoint.shortName)" },
            whatItIs: m.definition?.summary,
            whyItMatters: knowledge?.whyItMatters,
            reading: reading,
            drill: judged ? knowledge?.drill(for: verdict) : nil,
            caveat: knowledge?.caveat,
            errorNote: errorNote,
            referenceCaption: MetricPresentation.reference(for: m, in: report, set: referenceSet)
                .map { MetricPresentation.referenceCaption($0, unit: m.unit) },
            trend: trend)
    }

    private static func lowercasedFirst(_ text: String) -> String {
        guard let first = text.first else { return text }
        return first.lowercased() + text.dropFirst()
    }
}

/// The one-line summary above the measurements.
enum ChecksPresentation {
    /// "9 checks · 6 in range · 1 on the edge · 2 to work on" (zero groups are dropped).
    static func tallyLine(_ findings: [SwingFinding]) -> String {
        let tally = SwingFindings.tally(findings)
        var parts = ["\(findings.count) \(findings.count == 1 ? "check" : "checks")"]
        if tally.pass > 0 { parts.append("\(tally.pass) in range") }
        if tally.borderline > 0 { parts.append("\(tally.borderline) on the edge") }
        if tally.fault > 0 { parts.append("\(tally.fault) to work on") }
        if tally.notJudged > 0 { parts.append("\(tally.notJudged) not measured") }
        return parts.joined(separator: " · ")
    }
}
