// What goes on the share card — and, as importantly, what cannot. The card is built only
// from this value: strings derived from measurements. It has no field that could carry a
// video frame, a pose coordinate, a file path or a location, so the rendered image can't
// leak one (docs/BETA_FEATURES_SPEC.md, B5: image only, no video, no coordinates).
import Foundation
import SwingKit

struct ShareCardContent: Equatable {
    struct Row: Equatable {
        var label: String
        var value: String
        var tone: ReadingTone
    }

    var club: String
    var viewText: String
    var dateText: String
    /// nil when the swing wasn't scored — the card then says so instead of a number.
    var score: String?
    /// The one thing to take away: the top coaching goal, else the verdict.
    var headline: String
    var rows: [Row]
    var checksLine: String
    var footer: String

    static let maxRows = 4

    static func make(report: SwingReport, dateText: String) -> ShareCardContent {
        let findings = SwingFindings.evaluate(report)
        // Findings arrive faults-first in chain order; keep that order, measured values only.
        let rows = findings.compactMap { finding -> Row? in
            guard let id = finding.metricID, let m = report.metric(id), m.verdict != .notJudged else { return nil }
            return Row(label: m.label, value: MetricFormat.value(m), tone: MetricDetailContent.status(for: m).tone)
        }
        let headline: String
        if !report.score.isAvailable {
            headline = "Not enough of this swing could be measured for a score."
        } else if let goal = report.coaching?.goals.first {
            headline = goal.title
        } else {
            headline = report.coaching?.verdict ?? "Measured on my phone."
        }
        return ShareCardContent(
            club: report.club,
            viewText: report.view == .faceOn ? "Face on" : "Down the line",
            dateText: dateText,
            score: report.score.isAvailable ? String(report.score.total) : nil,
            headline: headline,
            rows: Array(rows.prefix(maxRows)),
            checksLine: ChecksPresentation.tallyLine(findings),
            footer: "Measured on-device with Swing Through")
    }

    /// Plain-text alternative for the share sheet and VoiceOver.
    var accessibilitySummary: String {
        var parts = ["\(club) swing, \(dateText)."]
        parts.append(score.map { "Swing Score \($0) out of 100." } ?? "Not scored.")
        parts.append(headline)
        parts.append(contentsOf: rows.map { "\($0.label) \($0.value)." })
        return parts.joined(separator: " ")
    }
}
