// Scoring a round from a card: gross, net, Stableford, the handicap-adjusted gross, the
// score differential, and the simple on-course stats (fairways, greens, putts). Pure
// arithmetic on what the golfer entered — nothing is estimated.
import Foundation

public struct HoleSpec: Codable, Equatable, Hashable, Sendable {
    public var number: Int
    public var par: Int
    /// Stroke index (handicap ranking): 1 is the hardest hole on the card.
    public var strokeIndex: Int
    public var yards: Int?

    public init(number: Int, par: Int, strokeIndex: Int, yards: Int? = nil) {
        self.number = number; self.par = par; self.strokeIndex = strokeIndex; self.yards = yards
    }
}

public enum FairwayResult: String, Codable, CaseIterable, Sendable {
    case hit, left, right
}

/// What the golfer recorded on one hole. Only `gross` is required.
public struct HoleEntry: Codable, Equatable, Sendable {
    public var gross: Int
    public var putts: Int?
    /// nil on a par 3, or when not recorded.
    public var fairway: FairwayResult?
    public var penalties: Int?

    public init(gross: Int, putts: Int? = nil, fairway: FairwayResult? = nil, penalties: Int? = nil) {
        self.gross = gross; self.putts = putts; self.fairway = fairway; self.penalties = penalties
    }
}

public struct HoleResult: Equatable, Sendable {
    public var hole: HoleSpec
    public var entry: HoleEntry
    /// Handicap strokes received on this hole (negative = given back, plus handicap).
    public var strokes: Int
    /// The most this hole can count for handicap purposes: net double bogey with a
    /// handicap, par + 5 for a golfer who doesn't have one yet (WHS Rule 3.1).
    public var maximumScore: Int
    public var net: Int { entry.gross - strokes }
    public var stableford: Int { Handicap.stablefordPoints(gross: entry.gross, par: hole.par, strokes: strokes) }
    /// The score that counts for handicap purposes (capped at `maximumScore`).
    public var adjusted: Int { min(entry.gross, maximumScore) }
    public var toPar: Int { entry.gross - hole.par }
    /// On the green in regulation: reached in par − 2 strokes or fewer. nil without putts.
    public var greenInRegulation: Bool? {
        entry.putts.map { entry.gross - $0 <= hole.par - 2 }
    }
}

public struct RoundScore: Equatable, Sendable {
    /// Holes with a score, in card order.
    public var holes: [HoleResult]
    /// Number of holes on the card.
    public var holesOnCard: Int
    /// The course or playing handicap the strokes were allocated from, if any.
    public var handicap: Int?

    public var holesPlayed: Int { holes.count }
    public var isComplete: Bool { holesPlayed == holesOnCard && holesOnCard > 0 }
    public var gross: Int { holes.reduce(0) { $0 + $1.entry.gross } }
    public var parPlayed: Int { holes.reduce(0) { $0 + $1.hole.par } }
    /// Gross relative to par over the holes played.
    public var toPar: Int { gross - parPlayed }
    public var net: Int { holes.reduce(0) { $0 + $1.net } }
    public var netToPar: Int { net - parPlayed }
    public var stableford: Int { holes.reduce(0) { $0 + $1.stableford } }
    public var adjustedGross: Int { holes.reduce(0) { $0 + $1.adjusted } }

    // MARK: Stats (each nil when nothing was recorded for it)

    public var putts: Int? {
        let recorded = holes.compactMap(\.entry.putts)
        return recorded.isEmpty ? nil : recorded.reduce(0, +)
    }
    /// Greens in regulation as (hit, of) over the holes with putts recorded.
    public var greens: (hit: Int, of: Int)? {
        let judged = holes.compactMap(\.greenInRegulation)
        return judged.isEmpty ? nil : (judged.filter { $0 }.count, judged.count)
    }
    /// Fairways as (hit, of) over the par 4s and 5s with a fairway recorded.
    public var fairways: (hit: Int, of: Int)? {
        let judged = holes.filter { $0.hole.par > 3 }.compactMap(\.entry.fairway)
        return judged.isEmpty ? nil : (judged.filter { $0 == .hit }.count, judged.count)
    }
    public var penalties: Int? {
        let recorded = holes.compactMap(\.entry.penalties)
        return recorded.isEmpty ? nil : recorded.reduce(0, +)
    }

    /// The 18-hole score differential — only for a complete 18-hole card on a rated tee.
    public func differential(tee: TeeRating, pcc: Double = 0) -> Double? {
        guard isComplete, holesOnCard == 18, tee.isPlausible else { return nil }
        return Handicap.scoreDifferential(adjustedGross: adjustedGross, tee: tee, pcc: pcc)
    }

    /// "E", "+7", "-2".
    public static func formatToPar(_ toPar: Int) -> String {
        toPar == 0 ? "E" : (toPar > 0 ? "+\(toPar)" : "\(toPar)")
    }
}

public enum RoundScoring {
    /// Scores a card. `entries` is keyed by hole number; holes without an entry (or with
    /// a non-positive score) are simply not played yet. Strokes are allocated across the
    /// whole card from `handicap` (nil = gross only, every hole receives 0, and the
    /// handicap-adjusted score caps each hole at par + 5 instead of net double bogey).
    public static func score(card: [HoleSpec], entries: [Int: HoleEntry], handicap: Int?) -> RoundScore {
        let strokes = Handicap.strokeAllocation(handicap: handicap ?? 0, strokeIndexes: card.map(\.strokeIndex))
        let results = zip(card, strokes).compactMap { hole, strokes -> HoleResult? in
            guard let entry = entries[hole.number], entry.gross > 0 else { return nil }
            let maximum = handicap == nil
                ? Handicap.maximumScoreWithoutHandicap(par: hole.par)
                : Handicap.netDoubleBogey(par: hole.par, strokes: strokes)
            return HoleResult(hole: hole, entry: entry, strokes: strokes, maximumScore: maximum)
        }
        return RoundScore(holes: results, holesOnCard: card.count, handicap: handicap)
    }

    /// A neutral card for a course whose hole details aren't known: `holes` par 4s with
    /// stroke indexes in hole order, adjusted so the pars sum to `par` where possible
    /// (extra strokes become par 5s, missing ones par 3s, spread through the card).
    public static func placeholderCard(holes: Int = 18, par: Int? = nil) -> [HoleSpec] {
        guard holes > 0 else { return [] }
        var pars = [Int](repeating: 4, count: holes)
        let delta = max(-holes, min(holes, (par ?? holes * 4) - holes * 4))
        if delta != 0 {
            // Spread the changed holes evenly rather than bunching them at the start.
            let count = abs(delta)
            for k in 0..<count {
                let slot = min(holes - 1, Int((Double(k) + 0.5) * Double(holes) / Double(count)))
                pars[slot] += delta > 0 ? 1 : -1
            }
        }
        return (1...holes).map { HoleSpec(number: $0, par: pars[$0 - 1], strokeIndex: $0) }
    }

    /// True when a card's stroke indexes are a clean 1…n ranking.
    public static func hasValidStrokeIndexes(_ card: [HoleSpec]) -> Bool {
        card.map(\.strokeIndex).sorted() == Array(1...max(1, card.count)) && !card.isEmpty
    }
}
