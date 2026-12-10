// What goes on a shared round: the course name and date the golfer typed, and the scores
// they entered, laid out as a scorecard. Built only from this value, which has no field
// for a location, a shot position or anything from a swing video, so the image can't
// carry one. Pure and tested.
import Foundation
import SwingKit

struct RoundCardContent: Equatable {

    /// How a hole finished against par, for the scorecard's traditional marks: a circle
    /// for a birdie, two for an eagle or better, a square for a bogey, two for a double
    /// or worse.
    enum Mark: Equatable {
        case notPlayed, eagle, birdie, par, bogey, double

        static func of(gross: Int, par: Int) -> Mark {
            guard gross > 0 else { return .notPlayed }
            switch gross - par {
            case ...(-2): return .eagle
            case -1: return .birdie
            case 0: return .par
            case 1: return .bogey
            default: return .double
            }
        }
    }

    struct Cell: Equatable, Identifiable {
        /// The hole number.
        var id: Int
        var par: Int
        /// nil until the hole is scored.
        var gross: Int?
        var mark: Mark
    }

    /// One row of the card: up to nine holes and their totals.
    struct Row: Equatable, Identifiable {
        var id: Int
        /// "Out", "In", or "Total" on a card with a single row.
        var label: String
        var cells: [Cell]
        var par: Int
        /// The strokes on this row, or nil until every hole on it is scored: a part
        /// total under "Out" would read as the nine.
        var gross: Int?
    }

    var title: String
    var dateText: String
    /// "Final", or "Thru 7".
    var progress: String
    var gross: String
    /// "+14", "E", "-2".
    var toPar: String
    /// "Net 72 (E)" and "32 Stableford points", when they apply.
    var lines: [String]
    var rows: [Row]
    /// "Putts 31 · Fairways 7/14 · Greens 9/18": only what was recorded.
    var statsLine: String?
    var footer: String

    static let holesPerRow = 9

    /// nil for a round with no hole scored: there is nothing to share yet.
    static func make(_ round: SavedRound, dateText: String) -> RoundCardContent? {
        let summary = ScorecardSummary.make(round)
        guard round.score.holesPlayed > 0, let toPar = summary.toPar else { return nil }

        let chunks = stride(from: 0, to: round.card.count, by: holesPerRow).map {
            Array(round.card[$0..<min($0 + holesPerRow, round.card.count)])
        }
        let rows = chunks.enumerated().map { index, holes -> Row in
            let cells = holes.map { hole -> Cell in
                let gross = round.entries[hole.number]?.gross ?? 0
                return Cell(id: hole.number, par: hole.par, gross: gross > 0 ? gross : nil,
                            mark: Mark.of(gross: gross, par: hole.par))
            }
            let scores = cells.compactMap(\.gross)
            let label: String
            if chunks.count == 1 {
                label = "Total"
            } else if round.card.count == 18 {
                label = index == 0 ? "Out" : "In"
            } else {
                label = "\(holes.first?.number ?? 0)–\(holes.last?.number ?? 0)"
            }
            return Row(id: index, label: label, cells: cells, par: holes.map(\.par).reduce(0, +),
                       gross: scores.count == cells.count ? scores.reduce(0, +) : nil)
        }

        return RoundCardContent(
            title: round.title,
            dateText: dateText,
            progress: summary.progress,
            gross: summary.gross,
            toPar: toPar,
            lines: [summary.net, summary.points].compactMap { $0 },
            rows: rows,
            statsLine: summary.stats.isEmpty ? nil : summary.stats.joined(separator: " · "),
            footer: "Scored with Swing Through")
    }

    /// Plain-text alternative for the share sheet and VoiceOver.
    var accessibilitySummary: String {
        var parts = ["\(title), \(dateText)."]
        let score = toPar == "E" ? "even par" : "\(toPar) to par"
        parts.append(progress == "Final" ? "\(gross), \(score)." : "\(gross) \(progress.lowercased()), \(score).")
        parts.append(contentsOf: lines.map { "\($0)." })
        if let statsLine { parts.append("\(statsLine).") }
        return parts.joined(separator: " ")
    }
}
