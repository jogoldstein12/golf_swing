// World Handicap System arithmetic: course and playing handicap, stroke allocation, net
// double bogey, Stableford, score differentials, and a handicap index from recent rounds.
//
// These are the published WHS formulas, computed on-device from numbers the golfer
// enters. The index this produces is an ESTIMATE for the golfer's own tracking: only an
// authorized golf association issues an official Handicap Index, and three parts of the
// official calculation are deliberately not reproduced because they need data this app
// doesn't have — the daily Playing Conditions Calculation (accepted as an input, default
// 0), the soft/hard cap against a 365-day low index, and the expected-score treatment of
// 9-hole rounds (9-hole rounds are scored but left out of the index).
import Foundation

public struct TeeRating: Codable, Equatable, Hashable, Sendable {
    public var name: String
    /// Course Rating for this tee (e.g. 71.4).
    public var courseRating: Double
    /// Slope Rating, 55–155; 113 is a course of standard difficulty.
    public var slopeRating: Int
    public var par: Int
    public var yards: Int?

    public init(name: String, courseRating: Double, slopeRating: Int, par: Int, yards: Int? = nil) {
        self.name = name; self.courseRating = courseRating
        self.slopeRating = slopeRating; self.par = par; self.yards = yards
    }

    public static let slopeRange = 55...155
    public static let standardSlope = 113

    /// True when the numbers are ones a rated tee could actually have.
    public var isPlausible: Bool {
        Self.slopeRange.contains(slopeRating) && (27...80).contains(courseRating) && (27...78).contains(par)
    }
}

public enum Handicap {
    /// The highest Handicap Index the system issues.
    public static let maximumIndex = 54.0

    /// Rounds to the nearest whole number with .5 going UP (toward +∞), as WHS specifies
    /// — so a plus handicap of −1.5 becomes −1, not −2.
    public static func roundHalfUp(_ x: Double) -> Int { Int((x + 0.5).rounded(.down)) }

    /// To one decimal, .05 going up. The nudge keeps a value that is exactly on a
    /// half-tenth in decimal (14.65) from falling the wrong way on binary noise.
    static func roundToTenth(_ x: Double) -> Double { Double(roundHalfUp(x * 10 + 1e-9)) / 10 }

    /// Course Handicap before rounding: Index × (Slope ÷ 113) + (Course Rating − Par).
    /// A plus index is passed as a negative number.
    public static func courseHandicapExact(index: Double, tee: TeeRating) -> Double {
        index * Double(tee.slopeRating) / Double(TeeRating.standardSlope) + (tee.courseRating - Double(tee.par))
    }

    public static func courseHandicap(index: Double, tee: TeeRating) -> Int {
        roundHalfUp(courseHandicapExact(index: index, tee: tee))
    }

    /// Playing Handicap: the UNROUNDED course handicap × the format's allowance (0.95 for
    /// individual stroke play, 0.85 four-ball, 1.0 casual), then rounded.
    public static func playingHandicap(index: Double, tee: TeeRating, allowance: Double = 1) -> Int {
        roundHalfUp(courseHandicapExact(index: index, tee: tee) * allowance)
    }

    /// Strokes received on each hole, in the order `strokeIndexes` is given. Strokes go
    /// to the hardest holes first (stroke index 1), wrapping for handicaps above the
    /// hole count; a plus handicap GIVES strokes back starting at the easiest hole.
    /// Works for any hole count, so a 9-hole card allocates across its own nine.
    public static func strokeAllocation(handicap: Int, strokeIndexes: [Int]) -> [Int] {
        let n = strokeIndexes.count
        guard n > 0 else { return [] }
        // Rank 0 = hardest hole on this card; ties keep card order.
        let order = strokeIndexes.enumerated().sorted {
            $0.element != $1.element ? $0.element < $1.element : $0.offset < $1.offset
        }.map(\.offset)
        var rank = [Int](repeating: 0, count: n)
        for (r, holeOffset) in order.enumerated() { rank[holeOffset] = r }

        let magnitude = abs(handicap)
        let (base, extra) = (magnitude / n, magnitude % n)
        return rank.map { r in
            if handicap >= 0 { return base + (r < extra ? 1 : 0) }
            return -(base + (r >= n - extra ? 1 : 0))
        }
    }

    /// The most a hole can count toward a handicap score: par + 2 + strokes received.
    public static func netDoubleBogey(par: Int, strokes: Int) -> Int { par + 2 + strokes }

    /// The hole maximum for a golfer with no handicap yet: par + 5 (WHS Rule 3.1a).
    public static func maximumScoreWithoutHandicap(par: Int) -> Int { par + 5 }

    /// Stableford points for a hole: 2 for net par, +1 per stroke better, never below 0.
    public static func stablefordPoints(gross: Int, par: Int, strokes: Int) -> Int {
        max(0, 2 + par - (gross - strokes))
    }

    /// Score Differential: (113 ÷ Slope) × (Adjusted Gross − Course Rating − PCC), to one
    /// decimal. `pcc` is the day's Playing Conditions Calculation (−1…+3), 0 if unknown.
    public static func scoreDifferential(adjustedGross: Int, tee: TeeRating, pcc: Double = 0) -> Double {
        roundToTenth(Double(TeeRating.standardSlope) / Double(tee.slopeRating)
                     * (Double(adjustedGross) - tee.courseRating - pcc))
    }

    /// How many of the lowest differentials count, and the adjustment applied, for a
    /// record of `count` scores (WHS Rule 5.2a). nil below the three-score minimum.
    public static func indexRule(count: Int) -> (lowest: Int, adjustment: Double)? {
        switch count {
        case ..<3: nil
        case 3: (1, -2.0)
        case 4: (1, -1.0)
        case 5: (1, 0)
        case 6: (2, -1.0)
        case 7...8: (2, 0)
        case 9...11: (3, 0)
        case 12...14: (4, 0)
        case 15...16: (5, 0)
        case 17...18: (6, 0)
        case 19: (7, 0)
        default: (8, 0)
        }
    }

    public struct IndexEstimate: Equatable, Sendable {
        /// The estimated index (a plus index is negative).
        public var index: Double
        /// How many differentials were in the record (at most 20) and how many counted.
        public var scoresUsed: Int
        public var scoresCounted: Int
        /// The differentials that counted, lowest first.
        public var counting: [Double]
    }

    /// A handicap index from 18-hole score differentials given MOST RECENT FIRST. Uses the
    /// latest 20; nil with fewer than three. No soft or hard cap is applied (see header).
    public static func index(differentials recentFirst: [Double]) -> IndexEstimate? {
        let record = Array(recentFirst.filter(\.isFinite).prefix(20))
        guard let rule = indexRule(count: record.count) else { return nil }
        let counting = Array(record.sorted().prefix(rule.lowest))
        let average = counting.reduce(0, +) / Double(counting.count)
        let index = min(maximumIndex, roundToTenth(average + rule.adjustment))
        return IndexEstimate(index: index, scoresUsed: record.count,
                             scoresCounted: counting.count, counting: counting)
    }

    /// "12.4", or "+1.2" for a plus index (which is stored negative).
    public static func formatIndex(_ index: Double) -> String {
        let rounded = roundToTenth(index)
        if rounded < 0 { return "+" + String(format: "%.1f", -rounded) }
        return String(format: "%.1f", rounded)
    }

    /// "14", or "+2" for a plus course/playing handicap.
    public static func formatHandicap(_ handicap: Int) -> String {
        handicap < 0 ? "+\(-handicap)" : "\(handicap)"
    }
}

// MARK: - Tee choice

public enum TeeAdvisor {
    /// A widely used rule of thumb: play a course about 28× your average drive. It is a
    /// starting point for picking a set of tees, not a rating.
    public static let yardsPerDriverYard = 28.0

    public static func suggestedYardage(driverCarryYards: Double) -> Int {
        Int((driverCarryYards * yardsPerDriverYard / 50).rounded() * 50)
    }

    /// The tee whose length is closest to the suggested yardage (tees without a yardage
    /// are ignored; nil when none has one).
    public static func recommend(from tees: [TeeRating], driverCarryYards: Double) -> TeeRating? {
        let target = Double(suggestedYardage(driverCarryYards: driverCarryYards))
        return tees.filter { $0.yards != nil }
            .min { abs(Double($0.yards!) - target) < abs(Double($1.yards!) - target) }
    }
}
