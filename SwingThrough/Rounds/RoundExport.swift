// The golfer's rounds as a spreadsheet file: one row per hole scored, oldest round first.
// It holds exactly what was typed on the scorecard and nothing else. Pure and tested.
import Foundation
import SwingKit

enum RoundExport {
    static let fileName = "swing-through-rounds.csv"
    static let header = "date,course,course_rating,slope_rating,handicap_index,hole,par,stroke_index,gross,putts,fairway,penalties"

    /// How many holes the file would hold; nothing to export when it is zero.
    static func holeCount(_ rounds: [SavedRound]) -> Int {
        rounds.reduce(0) { $0 + $1.score.holesPlayed }
    }

    static func csv(_ rounds: [SavedRound], timeZone: TimeZone = .current) -> String {
        let dates = DateFormatter()
        dates.calendar = Calendar(identifier: .gregorian)
        dates.locale = Locale(identifier: "en_US_POSIX")
        dates.timeZone = timeZone
        dates.dateFormat = "yyyy-MM-dd"

        var lines = [header]
        for round in rounds.sorted(by: { $0.date < $1.date }) {
            let shared = [
                dates.string(from: round.date),
                field(round.title),
                round.courseRating.map { String(format: "%.1f", $0) } ?? "",
                round.slopeRating.map(String.init) ?? "",
                round.handicapIndex.map { String(format: "%.1f", $0) } ?? "",
            ]
            for hole in round.card {
                guard let entry = round.entries[hole.number], entry.gross > 0 else { continue }
                let own = [
                    String(hole.number), String(hole.par), String(hole.strokeIndex), String(entry.gross),
                    entry.putts.map(String.init) ?? "",
                    entry.fairway?.rawValue ?? "",
                    // The scorecard shows zero until a penalty is added, so blank means none.
                    String(entry.penalties ?? 0),
                ]
                lines.append((shared + own).joined(separator: ","))
            }
        }
        return lines.joined(separator: "\n") + "\n"
    }

    /// One text field, quoted when it has to be. A name that a spreadsheet would run as a
    /// formula is prefixed with an apostrophe so it stays text.
    static func field(_ text: String) -> String {
        var value = text
        if let first = value.first, "=+-@".contains(first) { value = "'" + value }
        guard value.contains(where: { $0 == "," || $0 == "\"" || $0.isNewline }) else { return value }
        return "\"" + value.replacingOccurrences(of: "\"", with: "\"\"") + "\""
    }
}
