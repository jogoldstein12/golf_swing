import XCTest
@testable import SwingKit

final class GameStatisticsTests: XCTestCase {

    /// 18 holes: par 4s except 3, 8, 12, 16 (par 3) and 5, 9, 14, 18 (par 5). Par 72.
    private let card: [HoleSpec] = (1...18).map { number in
        let par = [3, 8, 12, 16].contains(number) ? 3 : ([5, 9, 14, 18].contains(number) ? 5 : 4)
        return HoleSpec(number: number, par: par, strokeIndex: number)
    }

    private func score(_ entries: [Int: HoleEntry], card: [HoleSpec]? = nil) -> RoundScore {
        RoundScoring.score(card: card ?? self.card, entries: entries, handicap: nil)
    }

    /// Every hole at `over` par with two putts.
    private func level(_ over: Int) -> [Int: HoleEntry] {
        Dictionary(uniqueKeysWithValues: card.map { ($0.number, HoleEntry(gross: $0.par + over, putts: 2)) })
    }

    func testNothingPlayedIsAllEmpty() {
        let stats = GameStatistics.make([score([:])])
        XCTAssertEqual(stats.rounds, 0)
        XCTAssertEqual(stats.holes, 0)
        XCTAssertNil(stats.scoringAverage)
        XCTAssertNil(stats.puttsPer18)
        XCTAssertNil(stats.fairways.fraction)
        XCTAssertTrue(stats.byPar.isEmpty)
        XCTAssertEqual(stats.distribution.total, 0)
    }

    func testScoringAverageUsesOnlyCompleteEighteens() {
        var partial = level(0)
        partial[18] = nil
        let nine = Array(card.prefix(9))
        let nineEntries = Dictionary(uniqueKeysWithValues: nine.map { ($0.number, HoleEntry(gross: $0.par)) })
        let stats = GameStatistics.make([score(level(1)), score(level(0)), score(partial), score(nineEntries, card: nine)])

        XCTAssertEqual(stats.rounds, 4)
        XCTAssertEqual(stats.fullRoundGross, [90, 72], "the 17-hole and 9-hole rounds are not averaged in")
        XCTAssertEqual(stats.fullRoundToPar, [18, 0])
        XCTAssertEqual(stats.scoringAverage, 81)
        XCTAssertEqual(stats.averageToPar, 9)
        XCTAssertEqual(stats.bestRound, 72)
        XCTAssertEqual(stats.holes, 18 + 18 + 17 + 9, "every scored hole still counts toward hole statistics")
    }

    func testDistributionAndScoringByPar() {
        var entries = level(0)
        entries[3] = HoleEntry(gross: 2, putts: 1)      // birdie on a par 3
        entries[5] = HoleEntry(gross: 8, putts: 3)      // triple on a par 5
        entries[1] = HoleEntry(gross: 5, putts: 2)      // bogey on a par 4
        entries[2] = HoleEntry(gross: 6, putts: 2)      // double on a par 4
        let stats = GameStatistics.make([score(entries)])

        XCTAssertEqual(stats.distribution.birdieOrBetter, 1)
        XCTAssertEqual(stats.distribution.bogey, 1)
        XCTAssertEqual(stats.distribution.doubleOrWorse, 2)
        XCTAssertEqual(stats.distribution.par, 14)
        XCTAssertEqual(stats.distribution.total, 18)

        XCTAssertEqual(stats.byPar.map(\.par), [3, 4, 5])
        XCTAssertEqual(stats.byPar.map(\.holes), [4, 10, 4])
        XCTAssertEqual(stats.byPar[0].averageToPar, -0.25, accuracy: 1e-9)
        XCTAssertEqual(stats.byPar[1].averageToPar, 0.3, accuracy: 1e-9)
        XCTAssertEqual(stats.byPar[2].averageToPar, 0.75, accuracy: 1e-9)

        // Double (1 beyond bogey) + triple (2 beyond bogey).
        XCTAssertEqual(stats.strokesBeyondBogey, 3)
        XCTAssertEqual(stats.strokesBeyondBogeyPer18 ?? 0, 3, accuracy: 1e-9)
    }

    func testFairwaysCountOnlyRecordedParFoursAndFives() {
        var entries = level(0)
        entries[1] = HoleEntry(gross: 4, putts: 2, fairway: .hit)
        entries[2] = HoleEntry(gross: 4, putts: 2, fairway: .left)
        entries[4] = HoleEntry(gross: 4, putts: 2, fairway: .left)
        entries[5] = HoleEntry(gross: 5, putts: 2, fairway: .right)
        entries[3] = HoleEntry(gross: 3, putts: 2, fairway: .hit)   // par 3: ignored
        let stats = GameStatistics.make([score(entries)])

        XCTAssertEqual(stats.fairways, GameStatistics.Rate(count: 1, of: 4))
        XCTAssertEqual(stats.missedLeft, 2)
        XCTAssertEqual(stats.missedRight, 1)
        XCTAssertEqual(stats.fairways.fraction, 0.25)
    }

    func testGreensScramblingAndPutting() {
        var entries: [Int: HoleEntry] = [:]
        entries[1] = HoleEntry(gross: 4, putts: 2)      // par 4, on in 2: green hit
        entries[2] = HoleEntry(gross: 4, putts: 1)      // on in 3, one putt: missed green, saved par
        entries[4] = HoleEntry(gross: 5, putts: 2)      // on in 3: missed green, bogey
        entries[6] = HoleEntry(gross: 6, putts: 4)      // on in 2, four putts
        entries[7] = HoleEntry(gross: 5)                // no putts recorded: not judged
        let stats = GameStatistics.make([score(entries)])

        XCTAssertEqual(stats.greens, GameStatistics.Rate(count: 2, of: 4))
        XCTAssertEqual(stats.scrambling, GameStatistics.Rate(count: 1, of: 2))
        XCTAssertEqual(stats.puttHoles, 4)
        XCTAssertEqual(stats.putts, 9)
        XCTAssertEqual(stats.puttsPerHole ?? 0, 2.25, accuracy: 1e-9)
        XCTAssertEqual(stats.puttsPer18 ?? 0, 40.5, accuracy: 1e-9)
        XCTAssertEqual(stats.threePutts, GameStatistics.Rate(count: 1, of: 4))
        XCTAssertEqual(stats.onePutts, GameStatistics.Rate(count: 1, of: 4))
        XCTAssertEqual(stats.strokesOverTwoPutts, 2, "a four-putt is two strokes over a two-putt")
        XCTAssertEqual(stats.threePuttStrokesPer18 ?? 0, 9, accuracy: 1e-9)
    }

    /// A hole with no penalty recorded took none: one penalty hole in a round must not
    /// read as a penalty on every hole.
    func testPenaltiesAreSpreadOverEveryHolePlayed() {
        var entries: [Int: HoleEntry] = [:]
        entries[1] = HoleEntry(gross: 6, penalties: 1)
        entries[2] = HoleEntry(gross: 4, penalties: 0)
        entries[4] = HoleEntry(gross: 7, penalties: 2)
        entries[6] = HoleEntry(gross: 4)                // nothing recorded: none taken
        let stats = GameStatistics.make([score(entries)])

        XCTAssertEqual(stats.holes, 4)
        XCTAssertEqual(stats.penaltyHoles, 2)
        XCTAssertEqual(stats.penaltyStrokes, 3)
        XCTAssertEqual(stats.penaltyStrokesPer18 ?? 0, 13.5, accuracy: 1e-9)
    }
}
