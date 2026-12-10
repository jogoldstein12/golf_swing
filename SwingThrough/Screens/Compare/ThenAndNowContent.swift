// Then and now: the previous swing with the same club and view beside this one. Which
// checkpoints to show side by side, and for each measurement taken in both swings,
// whether it really changed. Pure and tested.
//
// The rule that matters: a change no bigger than the two measurements' combined error is
// reported as no real change, whichever way it points. A measurement withheld in either
// swing is never compared.
import Foundation
import SwingKit

struct ThenAndNowContent: Equatable {

    enum Verdict: Equatable {
        /// Changed by more than the error, the right way.
        case better
        /// Changed by more than the error, the wrong way.
        case worse
        /// Changed by more than the error, with no better or worse to it (still in range).
        case moved
        /// Inside the error: the two swings can't be told apart on this.
        case same
    }

    /// One checkpoint found in both swings.
    struct Pair: Equatable, Identifiable {
        var position: SwingPosition
        /// "P4"
        var shortName: String
        /// "Top"
        var title: String
        /// Seconds into each video.
        var thenTime: Double
        var nowTime: Double
        var id: Int { position.rawValue }
    }

    struct Change: Equatable, Identifiable {
        var id: String
        var label: String
        var thenValue: String
        var nowValue: String
        /// "+4°", "-0.3", or "0" when the two read the same.
        var changeText: String
        var verdict: Verdict
        var note: String
    }

    var club: String
    var viewText: String
    var thenDate: String
    var nowDate: String
    /// "81", "86" and "+5": only when both swings were scored.
    var thenScore: String?
    var nowScore: String?
    var scoreChange: String?
    var pairs: [Pair]
    /// Real changes first (better, worse, moved), then what stayed the same.
    var changes: [Change]
    /// "2 better · 1 worse · 5 no real change"
    var summary: String
    /// Measured in only one of the two swings, so left out.
    var notCompared: [String]

    static let errorNote =
        "A change counts only when it is bigger than the error of the two measurements combined. Anything smaller is shown as no real change."

    static func make(now: SwingReport, then: SwingReport, nowDate: String, thenDate: String,
                     selection: KeyFrameContent.Selection = .headline) -> ThenAndNowContent {
        let wanted: [SwingPosition] = selection == .headline ? SwingPosition.headline : SwingPosition.allCases
        func time(_ position: SwingPosition, in report: SwingReport) -> Double? {
            report.checkpoints.first { $0.position == position && $0.time.isFinite && $0.time >= 0 }?.time
        }
        let pairs = wanted.compactMap { position -> Pair? in
            guard let thenTime = time(position, in: then), let nowTime = time(position, in: now) else { return nil }
            return Pair(position: position, shortName: position.shortName, title: position.name,
                        thenTime: thenTime, nowTime: nowTime)
        }

        var changes: [Change] = []
        var notCompared: [String] = []
        for metric in now.metrics {
            let current = SwingComparison.measuredMetric(metric.label, in: now)
            let previous = SwingComparison.measuredMetric(metric.label, in: then)
            if let current, let previous {
                changes.append(change(now: current, then: previous))
            } else if current != nil || previous != nil {
                notCompared.append(metric.label)
            }
        }
        for metric in then.metrics where !now.metrics.contains(where: { $0.label == metric.label }) {
            if SwingComparison.measuredMetric(metric.label, in: then) != nil { notCompared.append(metric.label) }
        }

        func rank(_ verdict: Verdict) -> Int {
            switch verdict {
            case .better: return 0
            case .worse: return 1
            case .moved: return 2
            case .same: return 3
            }
        }
        let ordered = changes.enumerated()
            .sorted { a, b in
                rank(a.element.verdict) != rank(b.element.verdict)
                    ? rank(a.element.verdict) < rank(b.element.verdict) : a.offset < b.offset
            }
            .map(\.element)

        let scored = now.score.isAvailable && then.score.isAvailable
        let scoreDelta = SwingComparison.scoreDelta(current: now, previous: then)
        return ThenAndNowContent(
            club: now.club,
            viewText: now.view == .faceOn ? "Face on" : "Down the line",
            thenDate: thenDate, nowDate: nowDate,
            thenScore: scored ? "\(then.score.total)" : nil,
            nowScore: scored ? "\(now.score.total)" : nil,
            scoreChange: scoreDelta.map { $0 == 0 ? "No change" : ($0 > 0 ? "+\($0)" : "\($0)") },
            pairs: pairs,
            changes: ordered,
            summary: summary(ordered),
            notCompared: notCompared)
    }

    // MARK: - One measurement

    /// The error on the difference of two measurements: their errors combined in
    /// quadrature. nil when either carries no error figure, because then no size of
    /// change can honestly be called real or not.
    static func combinedError(_ a: MetricValue, _ b: MetricValue) -> Double? {
        guard let first = a.error?.plusMinus, let second = b.error?.plusMinus else { return nil }
        return (first * first + second * second).squareRoot()
    }

    static func change(now: MetricValue, then: MetricValue) -> Change {
        let delta = now.value - then.value
        let unit = now.unit == ":1" ? "" : now.unit
        let nowText = MetricFormat.value(now)
        let thenText = MetricFormat.value(then)
        let magnitude = MetricFormat.number(abs(delta))
        let changeText = magnitude == "0" ? "0" : (delta > 0 ? "+" : "-") + magnitude + unit

        func result(_ verdict: Verdict, _ note: String) -> Change {
            Change(id: now.label, label: now.label, thenValue: thenText, nowValue: nowText,
                   changeText: changeText, verdict: verdict, note: note)
        }

        if nowText == thenText {
            return result(.same, "The same reading in both swings.")
        }
        let error = combinedError(now, then)
        if let error, abs(delta) <= error {
            return result(.same, "Smaller than the ±\(MetricFormat.number(error))\(unit) two swings can be told apart by.")
        }
        let caution = error == nil ? " No error figure for this one, so treat a small change with care." : ""
        let compared = SwingComparison.MetricDelta(
            label: now.label, unit: now.unit, previous: then.value, current: now.value,
            idealLow: now.idealLow, idealHigh: now.idealHigh, higherIsBetter: now.higherIsBetter)
        switch compared.improved {
        case true?:
            let note = now.higherIsBetter == nil
                ? (now.inBand ? "Now in range." : "Closer to the range.")
                : "Moved the right way."
            return result(.better, note + caution)
        case false?:
            let note = now.higherIsBetter == nil
                ? (then.inBand ? "Was in range, now out of it." : "Further from the range.")
                : "Moved the wrong way."
            return result(.worse, note + caution)
        case nil:
            return result(.moved, (now.inBand ? "Changed, and still in range." : "Changed, and no closer to the range.") + caution)
        }
    }

    static func summary(_ changes: [Change]) -> String {
        guard !changes.isEmpty else { return "Nothing was measured in both swings." }
        func count(_ verdict: Verdict) -> Int { changes.filter { $0.verdict == verdict }.count }
        var parts: [String] = []
        if count(.better) > 0 { parts.append("\(count(.better)) better") }
        if count(.worse) > 0 { parts.append("\(count(.worse)) worse") }
        if count(.moved) > 0 { parts.append("\(count(.moved)) changed") }
        if count(.same) > 0 { parts.append("\(count(.same)) no real change") }
        return parts.joined(separator: " · ")
    }
}
