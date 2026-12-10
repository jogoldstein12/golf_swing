// On-course rounds: the saved-round model, the words on the scorecard and the handicap
// card, and the archive they persist in. Pure (Foundation + SwingKit), so every number
// and sentence here is unit-tested; the SwiftUI screens only lay it out.
//
// The arithmetic (strokes received, net double bogey, Stableford, differentials, the
// index table) lives in SwingKit's Handicap / RoundScoring. Nothing here reads a course
// database: the golfer types what is printed on their scorecard.
import Foundation
import SwingKit

// MARK: - A saved round

struct SavedRound: Codable, Identifiable, Equatable {
    var id = UUID()
    var date: Date
    var courseName: String
    var card: [HoleSpec]
    /// Keyed by hole number. A hole with no entry hasn't been played yet.
    var entries: [Int: HoleEntry] = [:]
    /// As printed on the scorecard for the tees played; nil when not entered.
    var courseRating: Double?
    var slopeRating: Int?
    /// The golfer's handicap index on the day; nil plays the round gross only.
    var handicapIndex: Double?

    static let grossRange = 1...20
    static let parRange = 3...6

    var par: Int { card.reduce(0) { $0 + $1.par } }
    var title: String {
        let trimmed = courseName.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "\(card.count)-hole round" : trimmed
    }

    /// The rated tee, only when both numbers were entered and are ones a tee could have.
    var tee: TeeRating? {
        guard let courseRating, let slopeRating else { return nil }
        let tee = TeeRating(name: "", courseRating: courseRating, slopeRating: slopeRating, par: par)
        return tee.isPlausible && Self.ratingFits(courseRating, par: par) ? tee : nil
    }

    /// A course rating sits within a few strokes of par. An 18-hole rating typed for a
    /// 9-hole card would otherwise hand out dozens of strokes.
    static func ratingFits(_ rating: Double, par: Int) -> Bool { abs(rating - Double(par)) <= 10 }

    /// Strokes received over this card. A 9-hole card takes half the index, the way a
    /// 9-hole course handicap is worked out. Without a rating the course is treated as
    /// neutral (slope 113, rating equal to par), which the scorecard says in words.
    var playingHandicap: Int? {
        guard let handicapIndex else { return nil }
        let share = card.count <= 9 ? handicapIndex / 2 : handicapIndex
        if let tee {
            return Handicap.roundHalfUp(Handicap.courseHandicapExact(index: share, tee: tee))
        }
        return Handicap.roundHalfUp(share)
    }

    var score: RoundScore {
        RoundScoring.score(card: card, entries: entries, handicap: playingHandicap)
    }

    /// The 18-hole score differential, when this round can count toward an index.
    var differential: Double? {
        guard let tee else { return nil }
        return score.differential(tee: tee)
    }

    /// Why this round doesn't count toward the index; nil when it does.
    var notCountedReason: String? {
        if card.count != 18 { return "9-hole rounds aren't combined into an index here." }
        if !score.isComplete { return "Finish all 18 holes to count this round." }
        if courseRating == nil || slopeRating == nil { return "Add the course rating and slope to count this round." }
        if tee == nil { return "The rating or slope doesn't look like a real tee's. Check the scorecard." }
        return nil
    }

    var firstUnplayedHole: Int? {
        card.first { (entries[$0.number]?.gross ?? 0) <= 0 }?.number
    }

    func hole(_ number: Int) -> HoleSpec? { card.first { $0.number == number } }

    /// Strokes the playing handicap gives on a hole (negative for a plus handicap).
    func strokesReceived(hole number: Int) -> Int {
        guard let handicap = playingHandicap,
              let i = card.firstIndex(where: { $0.number == number }) else { return 0 }
        let strokes = Handicap.strokeAllocation(handicap: handicap, strokeIndexes: card.map(\.strokeIndex))
        return i < strokes.count ? strokes[i] : 0
    }

    /// "Par 4 · Stroke index 7 · 1 stroke" — the last part only when strokes are in play.
    func holeLine(_ number: Int) -> String {
        guard let hole = hole(number) else { return "" }
        var parts = ["Par \(hole.par)", "Stroke index \(hole.strokeIndex)"]
        let strokes = strokesReceived(hole: number)
        if strokes > 0 { parts.append("\(strokes) \(strokes == 1 ? "stroke" : "strokes")") }
        if strokes < 0 { parts.append("gives \(-strokes) back") }
        return parts.joined(separator: " · ")
    }

    // MARK: Editing

    /// The first tap on either stepper records a par; after that it moves by `delta`.
    mutating func adjustGross(hole number: Int, by delta: Int) {
        guard let hole = hole(number) else { return }
        guard var entry = entries[number], entry.gross > 0 else {
            entries[number] = HoleEntry(gross: hole.par)
            return
        }
        entry.gross = min(Self.grossRange.upperBound, max(Self.grossRange.lowerBound, entry.gross + delta))
        if let putts = entry.putts { entry.putts = min(putts, Self.maxPutts(gross: entry.gross)) }
        entries[number] = entry
    }

    /// At least one stroke has to get the ball to the green, except for a hole-out.
    static func maxPutts(gross: Int) -> Int { max(0, gross - 1) }

    /// Putts need a score first. The first tap records two; after that it moves by `delta`.
    mutating func adjustPutts(hole number: Int, by delta: Int) {
        guard var entry = entries[number], entry.gross > 0 else { return }
        let next = entry.putts.map { $0 + delta } ?? 2
        entry.putts = min(Self.maxPutts(gross: entry.gross), max(0, next))
        entries[number] = entry
    }

    mutating func adjustPenalties(hole number: Int, by delta: Int) {
        guard var entry = entries[number], entry.gross > 0 else { return }
        let next = max(0, min(entry.gross - 1, (entry.penalties ?? 0) + delta))
        entry.penalties = next == 0 ? nil : next
        entries[number] = entry
    }

    /// Tapping the result that is already set clears it. Par 3s have no fairway.
    mutating func toggleFairway(hole number: Int, _ result: FairwayResult) {
        guard let hole = hole(number), hole.par > 3,
              var entry = entries[number], entry.gross > 0 else { return }
        entry.fairway = entry.fairway == result ? nil : result
        entries[number] = entry
    }

    mutating func clear(hole number: Int) { entries[number] = nil }

    mutating func setPar(hole number: Int, to par: Int) {
        guard let i = card.firstIndex(where: { $0.number == number }) else { return }
        card[i].par = min(Self.parRange.upperBound, max(Self.parRange.lowerBound, par))
        if card[i].par <= 3, var entry = entries[number] {
            entry.fairway = nil
            entries[number] = entry
        }
    }

    /// Stroke indexes stay a clean 1…n ranking: the hole that held `index` takes this
    /// hole's old one.
    mutating func setStrokeIndex(hole number: Int, to index: Int) {
        guard (1...card.count).contains(index),
              let i = card.firstIndex(where: { $0.number == number }) else { return }
        let old = card[i].strokeIndex
        if let j = card.firstIndex(where: { $0.strokeIndex == index && $0.number != number }) {
            card[j].strokeIndex = old
        }
        card[i].strokeIndex = index
    }
}

// MARK: - Starting a round

struct RoundSetup: Equatable {
    var courseName = ""
    var holes = 18
    var parText = ""
    var ratingText = ""
    var slopeText = ""
    var indexText = ""

    var defaultPar: Int { holes * 4 }
    var par: Int? { Int(parText.trimmingCharacters(in: .whitespaces)) }
    var courseRating: Double? { Self.decimal(ratingText) }
    var slopeRating: Int? { Int(slopeText.trimmingCharacters(in: .whitespaces)) }
    var handicapIndex: Double? { Self.index(indexText) }

    /// "71,4" and "71.4" both read as 71.4.
    static func decimal(_ text: String) -> Double? {
        let cleaned = text.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ",", with: ".")
        guard !cleaned.isEmpty, let value = Double(cleaned), value.isFinite else { return nil }
        return value
    }

    /// A plus index is typed "+1.2" and stored negative, the way the arithmetic wants it.
    static func index(_ text: String) -> Double? {
        let trimmed = text.trimmingCharacters(in: .whitespaces)
        guard let value = decimal(trimmed.hasPrefix("+") ? String(trimmed.dropFirst()) : trimmed) else { return nil }
        return trimmed.hasPrefix("+") ? -value : value
    }

    /// What has to be fixed before the round can start. Empty when it can.
    var problems: [String] {
        var out: [String] = []
        let blank: (String) -> Bool = { $0.trimmingCharacters(in: .whitespaces).isEmpty }
        let parIsValid = blank(parText) || par.map { (holes * 3...holes * 5).contains($0) } == true
        if !parIsValid {
            out.append("Par for \(holes) holes is between \(holes * 3) and \(holes * 5).")
        }
        let rating = courseRating, slope = slopeRating
        if !blank(ratingText) && rating == nil { out.append("Course rating should be a number like 71.4.") }
        if !blank(slopeText) && slope == nil { out.append("Slope should be a whole number like 128.") }
        if blank(ratingText) != blank(slopeText) {
            out.append("Enter both the course rating and the slope, or leave both blank.")
        }
        if let rating, let slope, parIsValid {
            let roundPar = par ?? defaultPar
            let tee = TeeRating(name: "", courseRating: rating, slopeRating: slope, par: roundPar)
            if !SavedRound.ratingFits(rating, par: roundPar) {
                out.append(holes == 9
                    ? "For 9 holes, use the 9-hole course rating (near \(roundPar))."
                    : "Course rating sits near par (\(roundPar)). Check the scorecard.")
            } else if !tee.isPlausible {
                out.append("Slope runs from 55 to 155. Check the scorecard.")
            }
        }
        if !blank(indexText) {
            let inRange = handicapIndex.map { (-10...Handicap.maximumIndex).contains($0) } == true
            if !inRange { out.append("Handicap index runs from +10 to 54.") }
        }
        return out
    }

    func makeRound(date: Date = Date()) -> SavedRound {
        SavedRound(
            date: date, courseName: courseName.trimmingCharacters(in: .whitespacesAndNewlines),
            card: RoundScoring.placeholderCard(holes: holes, par: par ?? defaultPar),
            courseRating: courseRating, slopeRating: slopeRating, handicapIndex: handicapIndex)
    }

    /// A new round starts from what the golfer is most likely to type again: the index
    /// their rounds estimate, or else the one they entered last time.
    static func prefilled(from rounds: [SavedRound]) -> RoundSetup {
        var setup = RoundSetup()
        if let estimate = RoundLog.indexEstimate(rounds) {
            setup.indexText = Handicap.formatIndex(estimate.index)
        } else if let last = RoundLog.recentFirst(rounds).compactMap(\.handicapIndex).first {
            setup.indexText = Handicap.formatIndex(last)
        }
        return setup
    }
}

// MARK: - The log

enum RoundLog {
    static func recentFirst(_ rounds: [SavedRound]) -> [SavedRound] {
        rounds.sorted { $0.date > $1.date }
    }

    /// The index the counting rounds estimate; nil with fewer than three.
    static func indexEstimate(_ rounds: [SavedRound]) -> Handicap.IndexEstimate? {
        Handicap.index(differentials: recentFirst(rounds).compactMap(\.differential))
    }

    struct IndexSummary: Equatable {
        /// "14.2", or nil while there aren't enough counting rounds.
        var valueText: String?
        var caption: String
        var note: String
    }

    static let estimateNote =
        "An estimate from the rounds saved here, not an official Handicap Index: no playing-conditions adjustment or caps are applied."

    static func indexSummary(_ rounds: [SavedRound]) -> IndexSummary {
        let counting = rounds.compactMap(\.differential).count
        guard let estimate = indexEstimate(rounds) else {
            let needed = 3 - counting
            let caption = counting == 0
                ? "Three complete 18-hole rounds with a course rating and slope estimate an index."
                : "\(needed) more counting \(needed == 1 ? "round" : "rounds") to estimate an index."
            return IndexSummary(valueText: nil, caption: caption, note: estimateNote)
        }
        let rounds = "\(estimate.scoresUsed) \(estimate.scoresUsed == 1 ? "round" : "rounds")"
        let best = estimate.scoresCounted == 1 ? "lowest differential counts" : "lowest \(estimate.scoresCounted) differentials count"
        return IndexSummary(valueText: Handicap.formatIndex(estimate.index),
                            caption: "From your last \(rounds): the \(best).",
                            note: estimateNote)
    }

    struct Row: Equatable, Identifiable {
        var id: UUID
        var title: String
        /// "86", or "41 thru 9" for a round still in progress, or "Not started".
        var scoreText: String
        var toParText: String?
        var detail: String
        var inProgress: Bool
    }

    static func row(_ round: SavedRound) -> Row {
        let score = round.score
        guard score.holesPlayed > 0 else {
            return Row(id: round.id, title: round.title, scoreText: "Not started", toParText: nil,
                       detail: "\(round.card.count) holes · par \(round.par)", inProgress: true)
        }
        var detail: [String] = []
        if score.handicap != nil { detail.append("Net \(score.net)") }
        detail.append("\(score.stableford) pts")
        if let differential = round.differential {
            detail.append("Diff " + String(format: "%.1f", differential))
        }
        return Row(
            id: round.id, title: round.title,
            scoreText: score.isComplete ? "\(score.gross)" : "\(score.gross) thru \(score.holesPlayed)",
            toParText: RoundScore.formatToPar(score.toPar),
            detail: detail.joined(separator: " · "),
            inProgress: !score.isComplete)
    }
}

// MARK: - Scorecard words

enum ScoreName {
    /// "Birdie", "Par", "Double bogey"… for a gross score against par.
    static func name(gross: Int, par: Int) -> String {
        if gross == 1 { return "Hole in one" }
        switch gross - par {
        case ...(-4): return "Condor"
        case -3: return "Albatross"
        case -2: return "Eagle"
        case -1: return "Birdie"
        case 0: return "Par"
        case 1: return "Bogey"
        case 2: return "Double bogey"
        case 3: return "Triple bogey"
        default: return "+\(gross - par)"
        }
    }
}

struct ScorecardSummary: Equatable {
    /// "Not started", "Thru 7", "Final".
    var progress: String
    var gross: String
    var toPar: String?
    /// "Net 72 (E)" when a handicap is in play.
    var net: String?
    var points: String?
    /// "Out 41 · In 45" once a nine is complete on an 18-hole card.
    var nines: String?
    /// "Putts 31", "Fairways 7/14", "Greens 9/18", "Penalties 2": only what was recorded.
    var stats: [String]
    /// How the strokes were worked out, in words.
    var handicapLine: String

    static func make(_ round: SavedRound) -> ScorecardSummary {
        let score = round.score
        let handicapLine: String
        if let handicap = round.playingHandicap {
            let basis = round.tee == nil
                ? "No rating entered, so course difficulty isn't applied."
                : "From your index, the slope and the course rating."
            handicapLine = "Playing handicap \(Handicap.formatHandicap(handicap)). \(basis)"
        } else {
            handicapLine = "No handicap index entered, so this round is gross only."
        }
        guard score.holesPlayed > 0 else {
            return ScorecardSummary(progress: "Not started", gross: "–", toPar: nil, net: nil, points: nil,
                                    nines: nil, stats: [], handicapLine: handicapLine)
        }
        var stats: [String] = []
        if let putts = score.putts { stats.append("Putts \(putts)") }
        if let fairways = score.fairways { stats.append("Fairways \(fairways.hit)/\(fairways.of)") }
        if let greens = score.greens { stats.append("Greens \(greens.hit)/\(greens.of)") }
        if let penalties = score.penalties { stats.append("Penalties \(penalties)") }
        return ScorecardSummary(
            progress: score.isComplete ? "Final" : "Thru \(score.holesPlayed)",
            gross: "\(score.gross)",
            toPar: RoundScore.formatToPar(score.toPar),
            net: score.handicap == nil ? nil : "Net \(score.net) (\(RoundScore.formatToPar(score.netToPar)))",
            points: "\(score.stableford) Stableford \(score.stableford == 1 ? "point" : "points")",
            nines: nines(round),
            stats: stats,
            handicapLine: handicapLine)
    }

    private static func nines(_ round: SavedRound) -> String? {
        guard round.card.count == 18 else { return nil }
        func total(_ holes: ClosedRange<Int>) -> Int? {
            let scores = holes.compactMap { round.entries[$0]?.gross }.filter { $0 > 0 }
            return scores.count == holes.count ? scores.reduce(0, +) : nil
        }
        let parts = [total(1...9).map { "Out \($0)" }, total(10...18).map { "In \($0)" }].compactMap { $0 }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }
}

// MARK: - Archive

/// Rounds persist as one small JSON file. A file that can't be read is set aside, never
/// overwritten, so a bad write or a future format can't silently erase a golfer's rounds.
enum RoundArchive {
    static let version = 1

    private struct File: Codable {
        var version: Int
        var rounds: [SavedRound]
    }

    static func encode(_ rounds: [SavedRound]) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        return try encoder.encode(File(version: version, rounds: rounds))
    }

    static func decode(_ data: Data) throws -> [SavedRound] {
        try JSONDecoder().decode(File.self, from: data).rounds
    }

    static func unreadableCopyURL(for url: URL) -> URL {
        url.deletingPathExtension().appendingPathExtension("unreadable.json")
    }

    /// `unreadable` is true when a file was there but couldn't be decoded; it has been
    /// copied beside itself before anything can replace it.
    static func load(from url: URL) -> (rounds: [SavedRound], unreadable: Bool) {
        guard let data = try? Data(contentsOf: url) else { return ([], false) }
        if let rounds = try? decode(data) { return (rounds, false) }
        let copy = unreadableCopyURL(for: url)
        try? FileManager.default.removeItem(at: copy)
        try? FileManager.default.copyItem(at: url, to: copy)
        return ([], true)
    }

    static func save(_ rounds: [SavedRound], to url: URL) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(),
                                                withIntermediateDirectories: true)
        try encode(rounds).write(to: url, options: .atomic)
    }
}

// MARK: - Shot distance

/// One GPS reading. Accuracy is the radius, in meters, the phone itself reports.
struct LocationFix: Equatable {
    var point: GeoPoint
    var accuracyMeters: Double
}

/// What the shot-distance screen can honestly say right now.
enum ShotReading: Equatable {
    /// No current position yet.
    case waitingForFix
    /// The position is too loose to measure from; the number is withheld.
    case tooUncertain(plusMinusYards: Int)
    /// A usable position, but the ball hasn't been marked.
    case readyToMark(plusMinusYards: Int)
    case distance(yards: Int, plusMinusYards: Int)
}

enum ShotMeasure {
    /// Past this radius a walked distance is mostly GPS noise, so nothing is shown.
    static let maxAccuracyMeters = 12.0
    static let yardsPerMeter = 1.0936133

    static func isUsable(_ fix: LocationFix) -> Bool {
        fix.point.isValid && fix.accuracyMeters >= 0 && fix.accuracyMeters <= maxAccuracyMeters
    }

    private static func yards(_ meters: Double) -> Int { Int((meters * yardsPerMeter).rounded(.up)) }

    static func reading(start: LocationFix?, current: LocationFix?) -> ShotReading {
        guard let current, current.point.isValid, current.accuracyMeters >= 0 else { return .waitingForFix }
        guard isUsable(current) else { return .tooUncertain(plusMinusYards: yards(current.accuracyMeters)) }
        guard let start else { return .readyToMark(plusMinusYards: yards(current.accuracyMeters)) }
        // Two independent position errors: the uncertainty of the gap is their root sum.
        let combined = (start.accuracyMeters * start.accuracyMeters
                        + current.accuracyMeters * current.accuracyMeters).squareRoot()
        let distance = CourseGeometry.yards(from: start.point, to: current.point)
        return .distance(yards: Int(distance.rounded()), plusMinusYards: yards(combined))
    }

    struct Words: Equatable {
        /// The big line: "142", "Finding you…", "GPS too loose".
        var headline: String
        /// "yd" when the headline is a distance.
        var unit: String?
        var caption: String
    }

    static func words(_ reading: ShotReading) -> Words {
        switch reading {
        case .waitingForFix:
            return Words(headline: "Finding you…", unit: nil,
                         caption: "Waiting for a GPS position. Open sky helps.")
        case .tooUncertain(let plusMinus):
            return Words(headline: "GPS too loose", unit: nil,
                         caption: "Your position is only good to ±\(plusMinus) yd right now, so no distance is shown. Give it a moment in the open.")
        case .readyToMark(let plusMinus):
            return Words(headline: "Ready", unit: nil,
                         caption: "Stand where the shot was played and mark it. Position good to ±\(plusMinus) yd.")
        case .distance(let yards, let plusMinus):
            let caption = yards <= plusMinus
                ? "Still inside GPS error (±\(plusMinus) yd). Walk to the ball."
                : "±\(plusMinus) yd from GPS. Straight line from the mark to where you stand."
            return Words(headline: "\(yards)", unit: "yd", caption: caption)
        }
    }
}
