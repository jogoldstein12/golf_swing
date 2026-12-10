// Statistics across rounds: scoring, fairways, greens, putting and where strokes go.
// Everything here is a count or an average of what the golfer entered. Nothing is
// modelled: there are no strokes-gained figures, because those need shot distances the
// scorecard doesn't have.
import Foundation

public struct GameStatistics: Equatable, Sendable {

    /// `count` out of `of` chances. `fraction` is nil with no chances.
    public struct Rate: Equatable, Sendable {
        public var count: Int
        public var of: Int
        public init(count: Int, of: Int) { self.count = count; self.of = of }
        public var fraction: Double? { of > 0 ? Double(count) / Double(of) : nil }
    }

    /// Scoring on holes of one par.
    public struct ParGroup: Equatable, Sendable {
        public var par: Int
        public var holes: Int
        /// Mean strokes over par on these holes.
        public var averageToPar: Double
    }

    /// How holes finished against par.
    public struct Distribution: Equatable, Sendable {
        public var birdieOrBetter = 0
        public var par = 0
        public var bogey = 0
        public var doubleOrWorse = 0
        public var total: Int { birdieOrBetter + par + bogey + doubleOrWorse }
    }

    /// Rounds with at least one hole scored.
    public var rounds: Int
    /// Holes scored across those rounds.
    public var holes: Int

    /// Complete 18-hole rounds, in the order given: gross, and gross to par.
    public var fullRoundGross: [Int]
    public var fullRoundToPar: [Int]
    public var scoringAverage: Double? { Self.mean(fullRoundGross) }
    public var averageToPar: Double? { Self.mean(fullRoundToPar) }
    public var bestRound: Int? { fullRoundGross.min() }

    /// Par 3s, 4s and 5s (and anything else on the card), in par order.
    public var byPar: [ParGroup]
    public var distribution: Distribution

    /// Fairways hit on par 4s and 5s where one was recorded, and which way the misses went.
    public var fairways: Rate
    public var missedLeft: Int
    public var missedRight: Int

    /// Greens in regulation over holes with putts recorded.
    public var greens: Rate
    /// Par or better after missing the green, over holes with putts recorded.
    public var scrambling: Rate

    /// Holes with putts recorded, and the putts on them.
    public var puttHoles: Int
    public var putts: Int
    public var threePutts: Rate
    public var onePutts: Rate
    /// Putts beyond two on the holes that took three or more.
    public var strokesOverTwoPutts: Int

    /// Holes that took at least one penalty stroke, and the strokes on them. A hole with
    /// no penalty recorded counts as none: the scorecard shows zero until one is added.
    public var penaltyHoles: Int
    public var penaltyStrokes: Int

    /// Strokes beyond bogey on holes that finished double bogey or worse.
    public var strokesBeyondBogey: Int

    // MARK: Derived, per 18 holes

    public var puttsPerHole: Double? { puttHoles > 0 ? Double(putts) / Double(puttHoles) : nil }
    public var puttsPer18: Double? { puttsPerHole.map { $0 * 18 } }
    public var threePuttStrokesPer18: Double? { Self.per18(strokesOverTwoPutts, holes: puttHoles) }
    public var penaltyStrokesPer18: Double? { Self.per18(penaltyStrokes, holes: holes) }
    public var strokesBeyondBogeyPer18: Double? { Self.per18(strokesBeyondBogey, holes: holes) }

    private static func per18(_ strokes: Int, holes: Int) -> Double? {
        holes > 0 ? Double(strokes) / Double(holes) * 18 : nil
    }

    private static func mean(_ values: [Int]) -> Double? {
        values.isEmpty ? nil : Double(values.reduce(0, +)) / Double(values.count)
    }

    /// Aggregates scored rounds. Order is kept for the full-round lists, so pass oldest
    /// first to read them as a trend.
    public static func make(_ scores: [RoundScore]) -> GameStatistics {
        let played = scores.filter { $0.holesPlayed > 0 }
        let holes = played.flatMap(\.holes)
        let full = played.filter { $0.isComplete && $0.holesOnCard == 18 }

        var distribution = Distribution()
        var parTotals: [Int: (holes: Int, toPar: Int)] = [:]
        var strokesBeyondBogey = 0
        for hole in holes {
            switch hole.toPar {
            case ..<0: distribution.birdieOrBetter += 1
            case 0: distribution.par += 1
            case 1: distribution.bogey += 1
            default: distribution.doubleOrWorse += 1
            }
            strokesBeyondBogey += max(0, hole.toPar - 1)
            let sofar = parTotals[hole.hole.par] ?? (0, 0)
            parTotals[hole.hole.par] = (sofar.holes + 1, sofar.toPar + hole.toPar)
        }
        let byPar = parTotals.keys.sorted().map { par -> ParGroup in
            let total = parTotals[par] ?? (1, 0)
            return ParGroup(par: par, holes: total.holes, averageToPar: Double(total.toPar) / Double(total.holes))
        }

        let fairwayResults = holes.filter { $0.hole.par > 3 }.compactMap(\.entry.fairway)
        let putted = holes.filter { $0.entry.putts != nil }
        let puttCounts = putted.compactMap(\.entry.putts)
        let missedGreens = putted.filter { $0.greenInRegulation == false }
        let penalties = holes.compactMap(\.entry.penalties).filter { $0 > 0 }

        return GameStatistics(
            rounds: played.count,
            holes: holes.count,
            fullRoundGross: full.map(\.gross),
            fullRoundToPar: full.map(\.toPar),
            byPar: byPar,
            distribution: distribution,
            fairways: Rate(count: fairwayResults.filter { $0 == .hit }.count, of: fairwayResults.count),
            missedLeft: fairwayResults.filter { $0 == .left }.count,
            missedRight: fairwayResults.filter { $0 == .right }.count,
            greens: Rate(count: putted.filter { $0.greenInRegulation == true }.count, of: putted.count),
            scrambling: Rate(count: missedGreens.filter { $0.toPar <= 0 }.count, of: missedGreens.count),
            puttHoles: putted.count,
            putts: puttCounts.reduce(0, +),
            threePutts: Rate(count: puttCounts.filter { $0 >= 3 }.count, of: putted.count),
            onePutts: Rate(count: puttCounts.filter { $0 <= 1 }.count, of: putted.count),
            strokesOverTwoPutts: puttCounts.reduce(0) { $0 + max(0, $1 - 2) },
            penaltyHoles: penalties.count,
            penaltyStrokes: penalties.reduce(0, +),
            strokesBeyondBogey: strokesBeyondBogey)
    }
}
