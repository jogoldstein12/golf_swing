// "Your game": what the saved rounds say about scoring, tee shots, greens and putting,
// in words and numbers the screen can show as they are. Pure and tested. Every figure is
// a count or an average of what the golfer entered (SwingKit's GameStatistics); a figure
// with nothing behind it is shown as missing, never as zero.
import Foundation
import SwingKit

/// How far back the figures look.
enum GameWindow: String, CaseIterable, Identifiable {
    case last5, last20, all

    var id: String { rawValue }

    var label: String {
        switch self {
        case .last5: return "Last 5"
        case .last20: return "Last 20"
        case .all: return "All"
        }
    }

    var limit: Int? {
        switch self {
        case .last5: return 5
        case .last20: return 20
        case .all: return nil
        }
    }

    /// The windows worth offering: none until there are more rounds than the smallest
    /// window holds, because every choice would show the same figures.
    static func available(for rounds: [SavedRound]) -> [GameWindow] {
        let played = rounds.filter { $0.score.holesPlayed > 0 }.count
        if played > 20 { return [.last5, .last20, .all] }
        if played > 5 { return [.last5, .all] }
        return []
    }
}

struct GameSummary: Equatable {

    /// One round on the scoring trend, oldest first.
    struct TrendPoint: Equatable, Identifiable {
        var id: Int
        var gross: Int
        /// 0 at the lowest round shown, 1 at the highest (0.5 when they are all equal).
        var fraction: Double
        var isLatest: Bool
    }

    struct Scoring: Equatable {
        /// "88.3"
        var average: String
        /// "+16.3 to par"
        var toPar: String
        /// "3 full rounds · best 87"
        var detail: String
        /// "Your last round, 87, was 1.3 under that average."
        var latestLine: String?
        var trend: [TrendPoint]
    }

    struct Fairways: Equatable {
        /// "64%", or nil when no fairway has been recorded.
        var value: String?
        var detail: String
        var left: Int
        var hit: Int
        var right: Int
        /// "Misses are mostly left: 7 of 9."
        var missLine: String?
        var early: Bool
    }

    struct Tile: Equatable, Identifiable {
        var id: String
        var label: String
        /// nil when there is nothing to count from.
        var value: String?
        var detail: String
        /// Too few chances to lean on yet.
        var early: Bool
    }

    struct ParLine: Equatable, Identifiable {
        var id: Int
        var label: String
        var value: String
        var detail: String
        /// Bar length, 0...1, against the costliest par shown.
        var fraction: Double
    }

    struct Slice: Equatable, Identifiable {
        enum Kind: String { case birdie, par, bogey, double }
        var kind: Kind
        var id: String { kind.rawValue }
        var label: String
        var count: Int
        var fraction: Double
        var percent: String
    }

    struct Leak: Equatable, Identifiable {
        var id: String
        var title: String
        /// "2.1"
        var value: String
        var detail: String
        var strokes: Double
        /// Bar length, 0...1, against the largest leak.
        var fraction: Double
    }

    /// "8 rounds · 138 holes"
    var basis: String
    var isEmpty: Bool
    /// nil until an 18-hole round is complete.
    var scoring: Scoring?
    var scoringHint: String?
    var fairways: Fairways
    var tiles: [Tile]
    var byPar: [ParLine]
    var parLine: String?
    var finishes: [Slice]
    var leaks: [Leak]
    var leakLine: String?

    static let emptyTitle = "Nothing to count yet"
    static let emptyMessage =
        "Score a hole and it shows up here. Add putts, the fairway and penalties on the scorecard to fill in the rest."
    static let leakNote =
        "Strokes per 18 holes, counted from your card. The lines overlap: a three-putt on a double bogey is in both. These are counts, not strokes gained."
    static let footnote =
        "Counted from the scores, putts, fairways and penalties you entered. Greens in regulation are worked out from score and putts. Nothing is estimated."

    /// Chances below this are flagged as an early read.
    static let steadyChances = 10

    // MARK: - Building

    static func make(_ rounds: [SavedRound], window: GameWindow = .all) -> GameSummary {
        var played = RoundLog.recentFirst(rounds).filter { $0.score.holesPlayed > 0 }
        if let limit = window.limit { played = Array(played.prefix(limit)) }
        // Oldest first, so the full-round list reads as a trend.
        let stats = GameStatistics.make(played.reversed().map(\.score))

        let basis = "\(count(stats.rounds, "round")) · \(count(stats.holes, "hole"))"
        return GameSummary(
            basis: basis,
            isEmpty: stats.holes == 0,
            scoring: scoring(stats),
            scoringHint: stats.fullRoundGross.isEmpty && stats.holes > 0
                ? "Finish an 18-hole round to see a scoring average."
                : nil,
            fairways: fairways(stats),
            tiles: tiles(stats),
            byPar: byPar(stats),
            parLine: parLine(stats),
            finishes: finishes(stats),
            leaks: leaks(stats),
            leakLine: leakLine(stats))
    }

    private static func scoring(_ stats: GameStatistics) -> Scoring? {
        guard let average = stats.scoringAverage, let toPar = stats.averageToPar,
              let best = stats.bestRound, let latest = stats.fullRoundGross.last else { return nil }
        let shown = Array(stats.fullRoundGross.suffix(10))
        let low = shown.min() ?? latest
        let high = shown.max() ?? latest
        let trend = shown.enumerated().map { index, gross in
            TrendPoint(id: index, gross: gross,
                       fraction: high > low ? Double(gross - low) / Double(high - low) : 0.5,
                       isLatest: index == shown.count - 1)
        }
        var latestLine: String?
        if stats.fullRoundGross.count >= 2 {
            let difference = Double(latest) - average
            if abs(difference) < 0.05 {
                latestLine = "Your last round, \(latest), was right on that average."
            } else {
                latestLine = "Your last round, \(latest), was \(decimal(abs(difference))) \(difference < 0 ? "under" : "over") that average."
            }
        }
        return Scoring(
            average: decimal(average),
            toPar: signed(toPar) == "Even" ? "Even par" : "\(signed(toPar)) to par",
            detail: "\(count(stats.fullRoundGross.count, "full round")) · best \(best)",
            latestLine: latestLine,
            trend: trend)
    }

    private static func fairways(_ stats: GameStatistics) -> Fairways {
        let rate = stats.fairways
        guard let fraction = rate.fraction else {
            return Fairways(value: nil, detail: "Mark the fairway on par 4s and 5s to see this.",
                            left: 0, hit: 0, right: 0, missLine: nil, early: false)
        }
        let misses = stats.missedLeft + stats.missedRight
        var missLine: String?
        if misses >= 6 {
            let larger = max(stats.missedLeft, stats.missedRight)
            if Double(larger) / Double(misses) >= 2.0 / 3.0 {
                let side = stats.missedLeft > stats.missedRight ? "left" : "right"
                missLine = "Misses are mostly \(side): \(larger) of \(misses)."
            } else {
                missLine = "Misses go both ways: \(stats.missedLeft) left, \(stats.missedRight) right."
            }
        } else if misses > 0 {
            missLine = "\(stats.missedLeft) left, \(stats.missedRight) right. Too few misses to call a side."
        }
        return Fairways(value: percent(fraction), detail: "\(rate.count) of \(rate.of) fairways",
                        left: stats.missedLeft, hit: rate.count, right: stats.missedRight,
                        missLine: missLine, early: rate.of < steadyChances)
    }

    private static func tiles(_ stats: GameStatistics) -> [Tile] {
        let needsPutts = "Add putts on the scorecard to see this."
        func rateTile(_ id: String, _ label: String, _ rate: GameStatistics.Rate, _ noun: String, missing: String) -> Tile {
            guard let fraction = rate.fraction else {
                return Tile(id: id, label: label, value: nil, detail: missing, early: false)
            }
            return Tile(id: id, label: label, value: percent(fraction),
                        detail: "\(rate.count) of \(rate.of) \(noun)", early: rate.of < steadyChances)
        }

        var putts = Tile(id: "putts", label: "Putts a round", value: nil, detail: needsPutts, early: false)
        if let per18 = stats.puttsPer18, let perHole = stats.puttsPerHole {
            putts.value = decimal(per18)
            putts.detail = "\(String(format: "%.2f", perHole)) a hole · \(count(stats.onePutts.count, "one-putt"))"
            putts.early = stats.puttHoles < steadyChances
        }
        return [
            rateTile("greens", "Greens in regulation", stats.greens, "greens", missing: needsPutts),
            rateTile("scrambling", "Scrambling", stats.scrambling, "missed greens saved",
                     missing: stats.puttHoles > 0 ? "No missed greens yet." : needsPutts),
            putts,
            rateTile("threePutts", "Three-putts", stats.threePutts, "holes", missing: needsPutts),
        ]
    }

    private static func byPar(_ stats: GameStatistics) -> [ParLine] {
        let worst = stats.byPar.map(\.averageToPar).max() ?? 0
        return stats.byPar.map { group in
            ParLine(id: group.par, label: "Par \(group.par)s", value: signed(group.averageToPar, places: 2),
                    detail: count(group.holes, "hole"),
                    fraction: worst > 0 ? max(0, group.averageToPar) / worst : 0)
        }
    }

    /// Names the costliest par only once each par has a round's worth of holes behind it.
    private static func parLine(_ stats: GameStatistics) -> String? {
        let steady = stats.byPar.filter { $0.holes >= 6 }
        guard steady.count >= 2, steady.count == stats.byPar.count,
              let worst = steady.max(by: { $0.averageToPar < $1.averageToPar }),
              let best = steady.min(by: { $0.averageToPar < $1.averageToPar }),
              worst.averageToPar - best.averageToPar >= 0.1 else { return nil }
        return "Par \(worst.par)s cost you the most: \(signed(worst.averageToPar, places: 2)) a hole."
    }

    private static func finishes(_ stats: GameStatistics) -> [Slice] {
        let distribution = stats.distribution
        guard distribution.total > 0 else { return [] }
        func slice(_ kind: Slice.Kind, _ label: String, _ count: Int) -> Slice {
            let fraction = Double(count) / Double(distribution.total)
            return Slice(kind: kind, label: label, count: count, fraction: fraction, percent: percent(fraction))
        }
        return [
            slice(.birdie, "Birdie or better", distribution.birdieOrBetter),
            slice(.par, "Par", distribution.par),
            slice(.bogey, "Bogey", distribution.bogey),
            slice(.double, "Double or worse", distribution.doubleOrWorse),
        ]
    }

    private static func leaks(_ stats: GameStatistics) -> [Leak] {
        var found: [(id: String, title: String, strokes: Double, detail: String)] = []
        if let strokes = stats.strokesBeyondBogeyPer18 {
            found.append(("blowUps", "Holes past bogey", strokes,
                          "Strokes beyond bogey · \(count(stats.holes, "hole"))"))
        }
        if let strokes = stats.threePuttStrokesPer18 {
            found.append(("threePutts", "Three-putts", strokes,
                          "Putts beyond two · \(count(stats.puttHoles, "hole")) with putts"))
        }
        // No line when no penalty was ever entered: that may be a clean card or a golfer
        // who doesn't track them, and "0.0" would claim the first.
        if stats.penaltyStrokes > 0, let strokes = stats.penaltyStrokesPer18 {
            found.append(("penalties", "Penalties", strokes,
                          "Penalty strokes · \(count(stats.penaltyHoles, "hole")) with a penalty"))
        }
        let largest = found.map(\.strokes).max() ?? 0
        return found.sorted { $0.strokes > $1.strokes }.map {
            Leak(id: $0.id, title: $0.title, value: decimal($0.strokes), detail: $0.detail,
                 strokes: $0.strokes, fraction: largest > 0 ? $0.strokes / largest : 0)
        }
    }

    /// Points at the largest leak once there is a round's worth of holes and it is worth
    /// at least half a stroke a round.
    private static func leakLine(_ stats: GameStatistics) -> String? {
        guard stats.holes >= 18, let top = leaks(stats).first, top.strokes >= 0.5 else { return nil }
        return "The most strokes here: \(top.title.lowercased()), about \(top.value) a round."
    }

    // MARK: - Formatting

    static func count(_ value: Int, _ noun: String) -> String {
        "\(value) \(noun)\(value == 1 ? "" : "s")"
    }

    static func decimal(_ value: Double) -> String {
        String(format: "%.1f", value)
    }

    static func percent(_ fraction: Double) -> String {
        "\(Int((fraction * 100).rounded()))%"
    }

    /// "+0.8", "-0.3", or "Even" when it rounds to nothing.
    static func signed(_ value: Double, places: Int = 1) -> String {
        let text = String(format: "%.\(places)f", abs(value))
        if Double(text) == 0 { return "Even" }
        return (value > 0 ? "+" : "-") + text
    }
}
