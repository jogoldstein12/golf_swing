// The progress screen's numbers: for one club and camera view, how the score and each
// measurement have moved across swings. Pure and deterministic. Trends respect
// measurement error — a metric is only called "moving" when its average shift is larger
// than what noise alone would produce — and withheld readings are left out entirely.
import Foundation
import SwingKit

struct ProgressSummary: Equatable {
    struct Group: Equatable, Identifiable, Hashable {
        var club: String
        var view: CaptureView
        var swings: Int
        var id: String { club + "|" + view.rawValue }
    }

    enum Direction: Equatable {
        /// Every recent reading is inside the ideal band.
        case inRange
        case improving, slipping, steady
        /// Fewer than two measured readings.
        case tooFew
    }

    struct MetricTrend: Equatable, Identifiable {
        var id: MetricID
        var label: String
        var unit: String
        /// Measured readings, oldest first.
        var values: [Double]
        var idealLow: Double
        var idealHigh: Double
        var displayLow: Double
        var displayHigh: Double
        var latestText: String
        var inRangeCount: Int
        var direction: Direction
        var caption: String
    }

    /// Every club/view the golfer has swings for, most swings first.
    var groups: [Group]
    var selected: Group?
    var swingCount: Int
    /// Available scores for the selection, oldest first.
    var scores: [Int]
    var latestScore: Int?
    var bestScore: Int?
    /// Average of the most recent swings minus the average of the ones before.
    var formDelta: Int?
    var headline: String
    var trends: [MetricTrend]
    /// The recurring fault, earliest in the fault chain.
    var focus: String?
    /// The longest current in-range streak.
    var win: String?

    /// How many of the latest readings the focus and win lines look at.
    static let recentWindow = 5

    static func groups(in reports: [SwingReport]) -> [Group] {
        var counts: [String: Group] = [:]
        for report in reports {
            let key = report.club + "|" + report.view.rawValue
            counts[key, default: Group(club: report.club, view: report.view, swings: 0)].swings += 1
        }
        return counts.values.sorted {
            $0.swings != $1.swings ? $0.swings > $1.swings : $0.id < $1.id
        }
    }

    /// `selection` nil picks the group with the most swings.
    static func make(reports: [SwingReport], selection: Group? = nil) -> ProgressSummary {
        let groups = groups(in: reports)
        let selected = selection.flatMap { wanted in groups.first { $0.id == wanted.id } } ?? groups.first
        guard let selected else {
            return ProgressSummary(groups: [], selected: nil, swingCount: 0, scores: [], latestScore: nil,
                                   bestScore: nil, formDelta: nil,
                                   headline: "Record a swing to start tracking progress.", trends: [],
                                   focus: nil, win: nil)
        }
        let swings = reports
            .filter { $0.club == selected.club && $0.view == selected.view }
            .sorted { $0.date < $1.date }
        let scores = swings.filter(\.score.isAvailable).map(\.score.total)
        let formDelta = recentShift(scores.map(Double.init)).map { Int($0.rounded()) }

        let headline: String
        if swings.count == 1 {
            headline = "One swing so far. Record another to see what's moving."
        } else if let formDelta {
            let window = min(3, scores.count / 2)
            let span = window == 1 ? "your last swing" : "your last \(window) swings"
            headline = formDelta > 0 ? "Up \(formDelta) over \(span)."
                : formDelta < 0 ? "Down \(-formDelta) over \(span)."
                : "Level over \(span)."
        } else {
            headline = "\(swings.count) swings recorded — not enough scored yet to show a trend."
        }

        let trends = MetricCatalog.all.compactMap { trend(for: $0, in: swings) }
        return ProgressSummary(
            groups: groups, selected: selected, swingCount: swings.count, scores: scores,
            latestScore: scores.last, bestScore: scores.max(), formDelta: formDelta,
            headline: headline, trends: trends,
            focus: focusLine(swings: swings), win: winLine(swings: swings))
    }

    // MARK: - Pieces

    /// mean(latest k) − mean(the k before), k = min(3, n/2). nil with fewer than two.
    static func recentShift(_ values: [Double]) -> Double? {
        let k = min(3, values.count / 2)
        guard k >= 1 else { return nil }
        let recent = values.suffix(k), earlier = values.dropLast(k).suffix(k)
        return recent.reduce(0, +) / Double(k) - earlier.reduce(0, +) / Double(k)
    }

    private static func miss(_ value: Double, _ def: MetricDefinition) -> Double {
        value < def.ideal.lowerBound ? def.ideal.lowerBound - value : max(0, value - def.ideal.upperBound)
    }

    static func trend(for def: MetricDefinition, in swings: [SwingReport]) -> MetricTrend? {
        let readings = swings.compactMap { $0.metric(def.id) }.filter { $0.verdict != .notJudged }
        guard let latest = readings.last else { return nil }
        let values = readings.map(\.value)
        let inRange = values.filter { def.ideal.contains($0) }.count

        let direction: Direction
        let k = min(3, values.count / 2)
        if values.count < 2 {
            direction = .tooFew
        } else if values.suffix(max(k, 1)).allSatisfy({ def.ideal.contains($0) }) {
            direction = .inRange
        } else {
            let misses = values.map { miss($0, def) }
            let shift = recentShift(misses) ?? 0          // negative = closer to the band
            // An average of k readings carries the single-reading error ÷ √k. Without a
            // characterised error, fall back to a tenth of the ideal band's width.
            let noise = (def.tolerance ?? (def.ideal.upperBound - def.ideal.lowerBound) * 0.1) / Double(max(k, 1)).squareRoot()
            direction = shift < -noise ? .improving : shift > noise ? .slipping : .steady
        }

        let count = "\(inRange) of \(values.count) in range"
        let caption: String
        switch direction {
        case .tooFew: caption = "One reading so far"
        case .inRange: caption = "In range lately · \(count)"
        case .improving: caption = "Moving toward ideal · \(count)"
        case .slipping: caption = "Moving away from ideal · \(count)"
        case .steady: caption = "Holding steady · \(count)"
        }
        return MetricTrend(
            id: def.id, label: def.label, unit: def.unit, values: values,
            idealLow: def.ideal.lowerBound, idealHigh: def.ideal.upperBound,
            displayLow: def.display.lowerBound, displayHigh: def.display.upperBound,
            latestText: MetricFormat.value(latest), inRangeCount: inRange,
            direction: direction, caption: caption)
    }

    /// The metric that has been a CONFIRMED fault (outside its band by more than its
    /// error) in at least 60% of the recent readings — earliest chain link wins.
    static func focusLine(swings: [SwingReport]) -> String? {
        var best: (tier: Int, rate: Double, text: String)?
        for def in MetricCatalog.all {
            let recent = swings.compactMap { $0.metric(def.id) }.filter { $0.verdict != .notJudged }.suffix(recentWindow)
            guard recent.count >= 3 else { continue }
            let faults = recent.filter { $0.verdict == .low || $0.verdict == .high }.count
            let rate = Double(faults) / Double(recent.count)
            guard rate >= 0.6 else { continue }
            let tier = SwingKnowledge.knowledge(def.id)?.chainTier ?? 6
            if best == nil || tier < best!.tier || (tier == best!.tier && rate > best!.rate) {
                best = (tier, rate, "\(def.label) has been outside its ideal band in \(faults) of your last \(recent.count) swings — that's the pattern to work on.")
            }
        }
        return best?.text
    }

    /// The longest run of in-range readings ending at the latest swing (three or more).
    static func winLine(swings: [SwingReport]) -> String? {
        var best: (streak: Int, label: String)?
        for def in MetricCatalog.all {
            let readings = swings.compactMap { $0.metric(def.id) }.filter { $0.verdict != .notJudged }
            var streak = 0
            for reading in readings.reversed() {
                guard reading.verdict == .within else { break }
                streak += 1
            }
            if streak >= 3, streak > (best?.streak ?? 0) { best = (streak, def.label) }
        }
        return best.map { "\($0.label) has been in range \($0.streak) swings running." }
    }
}
