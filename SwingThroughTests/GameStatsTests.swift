// "Your game": the words and figures built from saved rounds.
import XCTest
import SwingKit
@testable import SwingThrough

final class GameStatsTests: XCTestCase {

    private static let now = Date(timeIntervalSince1970: 1_800_000_000)

    private static func card(_ pars: [Int] = [4, 5, 3, 4, 4, 3, 5, 4, 4, 4, 3, 5, 4, 4, 3, 4, 5, 4]) -> [HoleSpec] {
        pars.indices.map { HoleSpec(number: $0 + 1, par: pars[$0], strokeIndex: $0 + 1) }
    }

    /// A round where every scored hole is `over[i]` over par, with the same extras on each.
    private static func round(daysAgo: Double = 0, over: [Int], putts: Int? = nil,
                              fairway: FairwayResult? = nil, penalties: Int? = nil) -> SavedRound {
        let holes = card()
        var round = SavedRound(date: now.addingTimeInterval(-daysAgo * 86_400), courseName: "Test", card: holes,
                               courseRating: nil, slopeRating: nil, handicapIndex: nil)
        for (i, hole) in holes.enumerated() where i < over.count {
            round.entries[hole.number] = HoleEntry(gross: hole.par + over[i], putts: putts,
                                                   fairway: hole.par > 3 ? fairway : nil, penalties: penalties)
        }
        return round
    }

    private static func level(_ over: Int, holes: Int = 18) -> [Int] { Array(repeating: over, count: holes) }

    // MARK: Empty and partial

    func testNoRoundsIsEmptyAndShowsNothingAsZero() {
        let summary = GameSummary.make([])
        XCTAssertTrue(summary.isEmpty)
        XCTAssertNil(summary.scoring)
        XCTAssertNil(summary.scoringHint, "the empty message covers it")
        XCTAssertNil(summary.fairways.value)
        XCTAssertTrue(summary.tiles.allSatisfy { $0.value == nil })
        XCTAssertTrue(summary.finishes.isEmpty)
        XCTAssertTrue(summary.leaks.isEmpty)
        XCTAssertNil(summary.leakLine)
    }

    func testARoundNotStartedCountsForNothing() {
        let summary = GameSummary.make([Self.round(over: [])])
        XCTAssertTrue(summary.isEmpty)
        XCTAssertEqual(summary.basis, "0 rounds · 0 holes")
    }

    func testAPartRoundCountsItsHolesButGivesNoScoringAverage() {
        let summary = GameSummary.make([Self.round(over: [1, 0, 1, 2, 0, 0])])
        XCTAssertFalse(summary.isEmpty)
        XCTAssertEqual(summary.basis, "1 round · 6 holes")
        XCTAssertNil(summary.scoring)
        XCTAssertEqual(summary.scoringHint, "Finish an 18-hole round to see a scoring average.")
        XCTAssertEqual(summary.finishes.map(\.count), [0, 3, 2, 1])
    }

    func testScoresAloneLeaveTheRestMissingWithAWayToFillItIn() {
        let summary = GameSummary.make([Self.round(over: Self.level(1))])
        XCTAssertNil(summary.fairways.value)
        XCTAssertEqual(summary.fairways.detail, "Mark the fairway on par 4s and 5s to see this.")
        XCTAssertEqual(summary.tiles.map(\.id), ["greens", "scrambling", "putts", "threePutts"])
        XCTAssertTrue(summary.tiles.allSatisfy { $0.value == nil && $0.detail == "Add putts on the scorecard to see this." })
        XCTAssertEqual(summary.leaks.map(\.id), ["blowUps"], "no putts or penalties recorded, so no line for them")
    }

    // MARK: Scoring

    func testScoringAverageBestAndLatest() {
        let summary = GameSummary.make([
            Self.round(daysAgo: 1, over: Self.level(1)),           // 90
            Self.round(daysAgo: 9, over: Self.level(1, holes: 17) + [3]), // 92
            Self.round(daysAgo: 20, over: Self.level(1, holes: 17) + [6]), // 95
        ])
        let scoring = try? XCTUnwrap(summary.scoring)
        XCTAssertEqual(scoring?.average, "92.3")
        XCTAssertEqual(scoring?.toPar, "+20.3 to par")
        XCTAssertEqual(scoring?.detail, "3 full rounds · best 90")
        XCTAssertEqual(scoring?.latestLine, "Your last round, 90, was 2.3 under that average.")
        XCTAssertEqual(scoring?.trend.map(\.gross), [95, 92, 90], "oldest first")
        XCTAssertEqual(scoring?.trend.map(\.fraction), [1, 0.4, 0])
        XCTAssertEqual(scoring?.trend.map(\.isLatest), [false, false, true])
    }

    func testOneFullRoundHasNoLatestComparisonAndSitsMidChart() {
        let scoring = GameSummary.make([Self.round(over: Self.level(0))]).scoring
        XCTAssertEqual(scoring?.average, "72.0")
        XCTAssertEqual(scoring?.toPar, "Even par")
        XCTAssertEqual(scoring?.detail, "1 full round · best 72")
        XCTAssertNil(scoring?.latestLine)
        XCTAssertEqual(scoring?.trend.map(\.fraction), [0.5])
    }

    func testTrendKeepsTheLastTenRounds() {
        let rounds = (0..<13).map { Self.round(daysAgo: Double($0), over: Self.level(1, holes: 17) + [$0]) }
        let trend = GameSummary.make(rounds).scoring?.trend
        XCTAssertEqual(trend?.count, 10)
        XCTAssertEqual(trend?.first?.gross, 89 + 9)
        XCTAssertEqual(trend?.last?.gross, 89)
    }

    // MARK: Fairways

    func testFairwayMissesNameASideOnlyWhenOneDominates() {
        // 14 driving holes a round.
        let left = GameSummary.make([Self.round(over: Self.level(1), fairway: .left)]).fairways
        XCTAssertEqual(left.value, "0%")
        XCTAssertEqual(left.detail, "0 of 14 fairways")
        XCTAssertEqual(left.missLine, "Misses are mostly left: 14 of 14.")
        XCTAssertFalse(left.early)

        let both = GameSummary.make([
            Self.round(daysAgo: 1, over: Self.level(1), fairway: .left),
            Self.round(daysAgo: 2, over: Self.level(1), fairway: .right),
        ]).fairways
        XCTAssertEqual(both.missLine, "Misses go both ways: 14 left, 14 right.")

        let few = GameSummary.make([Self.round(over: [1, 1, 1], fairway: .right)]).fairways
        XCTAssertEqual(few.missLine, "0 left, 2 right. Too few misses to call a side.")
        XCTAssertTrue(few.early, "two fairways is an early read")

        let clean = GameSummary.make([Self.round(over: Self.level(1), fairway: .hit)]).fairways
        XCTAssertEqual(clean.value, "100%")
        XCTAssertNil(clean.missLine)
    }

    // MARK: Greens and putting

    func testGreensScramblingAndPuttingTiles() {
        // Bogey with two putts everywhere: every green missed, none saved.
        let bogeys = GameSummary.make([Self.round(over: Self.level(1), putts: 2)])
        XCTAssertEqual(bogeys.tiles[0], .init(id: "greens", label: "Greens in regulation", value: "0%",
                                              detail: "0 of 18 greens", early: false))
        XCTAssertEqual(bogeys.tiles[1], .init(id: "scrambling", label: "Scrambling", value: "0%",
                                              detail: "0 of 18 missed greens saved", early: false))
        XCTAssertEqual(bogeys.tiles[2], .init(id: "putts", label: "Putts a round", value: "36.0",
                                              detail: "2.00 a hole · 0 one-putts", early: false))
        XCTAssertEqual(bogeys.tiles[3], .init(id: "threePutts", label: "Three-putts", value: "0%",
                                              detail: "0 of 18 holes", early: false))

        // Par with two putts everywhere: every green hit, so nothing to scramble from.
        let pars = GameSummary.make([Self.round(over: Self.level(0), putts: 2)])
        XCTAssertEqual(pars.tiles[0].value, "100%")
        XCTAssertNil(pars.tiles[1].value)
        XCTAssertEqual(pars.tiles[1].detail, "No missed greens yet.")

        // Par with one putt: missed green, saved.
        let saves = GameSummary.make([Self.round(over: Self.level(0, holes: 4), putts: 1)])
        XCTAssertEqual(saves.tiles[1].value, "100%")
        XCTAssertTrue(saves.tiles[1].early)
        XCTAssertEqual(saves.tiles[2].detail, "1.00 a hole · 4 one-putts")
    }

    // MARK: Par, finishes, leaks

    func testScoringByParNamesTheCostliestOnceEachHasEnoughHoles() {
        // +1 on the par 4s and 5s, +2 on the four par 3s: too few par 3s to name from one round.
        let pars = Self.card().map(\.par)
        let over = pars.map { $0 == 3 ? 2 : 1 }
        let one = GameSummary.make([Self.round(over: over)])
        XCTAssertEqual(one.byPar.map(\.label), ["Par 3s", "Par 4s", "Par 5s"])
        XCTAssertEqual(one.byPar.map(\.value), ["+2.00", "+1.00", "+1.00"])
        XCTAssertEqual(one.byPar.map(\.detail), ["4 holes", "10 holes", "4 holes"])
        XCTAssertEqual(one.byPar.map(\.fraction), [1, 0.5, 0.5])
        XCTAssertNil(one.parLine)

        let two = GameSummary.make([Self.round(daysAgo: 1, over: over), Self.round(daysAgo: 2, over: over)])
        XCTAssertEqual(two.parLine, "Par 3s cost you the most: +2.00 a hole.")

        let flat = GameSummary.make([Self.round(daysAgo: 1, over: Self.level(1)), Self.round(daysAgo: 2, over: Self.level(1))])
        XCTAssertNil(flat.parLine, "nothing stands out when every par costs the same")
    }

    func testUnderParAveragesGetNoBar() {
        let summary = GameSummary.make([Self.round(over: Self.level(-1))])
        XCTAssertEqual(summary.byPar.map(\.value), ["-1.00", "-1.00", "-1.00"])
        XCTAssertEqual(summary.byPar.map(\.fraction), [0, 0, 0])
    }

    func testFinishesAddUp() {
        let summary = GameSummary.make([Self.round(over: [-1, 0, 0, 1, 1, 1, 2, 3, 0, 0])])
        XCTAssertEqual(summary.finishes.map(\.label), ["Birdie or better", "Par", "Bogey", "Double or worse"])
        XCTAssertEqual(summary.finishes.map(\.count), [1, 4, 3, 2])
        XCTAssertEqual(summary.finishes.map(\.percent), ["10%", "40%", "30%", "20%"])
        XCTAssertEqual(summary.finishes.map(\.fraction).reduce(0, +), 1, accuracy: 1e-9)
    }

    func testLeaksAreSortedAndTheLargestIsNamed() {
        // 18 holes: sixteen bogeys with two putts, two triples with four putts and a penalty.
        var round = Self.round(over: Self.level(1, holes: 16) + [3, 3], putts: 2)
        for hole in [17, 18] {
            round.entries[hole]?.putts = 4
            round.entries[hole]?.penalties = 1
        }
        let summary = GameSummary.make([round])
        XCTAssertEqual(summary.leaks.map(\.id), ["blowUps", "threePutts", "penalties"])
        XCTAssertEqual(summary.leaks.map(\.value), ["4.0", "4.0", "2.0"])
        XCTAssertEqual(summary.leaks.map(\.fraction), [1, 1, 0.5])
        XCTAssertEqual(summary.leaks[2].detail, "Penalty strokes · 2 holes with a penalty")
        XCTAssertEqual(summary.leakLine, "The most strokes here: holes past bogey, about 4.0 a round.")
    }

    /// The scorecard stores "no penalty" as nothing at all, so one penalty in a round is
    /// one stroke over all eighteen holes, not eighteen a round.
    func testOnePenaltyIsSpreadOverEveryHolePlayed() {
        var round = Self.round(over: Self.level(1))
        round.adjustPenalties(hole: 4, by: 1)
        let leak = GameSummary.make([round]).leaks.first { $0.id == "penalties" }
        XCTAssertEqual(leak?.value, "1.0")
        XCTAssertEqual(leak?.detail, "Penalty strokes · 1 hole with a penalty")

        round.adjustPenalties(hole: 4, by: -1)
        XCTAssertNil(round.entries[4]?.penalties)
        XCTAssertNil(GameSummary.make([round]).leaks.first { $0.id == "penalties" }, "no penalty entered, no line")
    }

    func testNoLeakIsNamedFromAFewHolesOrASmallCount() {
        XCTAssertNil(GameSummary.make([Self.round(over: [3, 3, 3])]).leakLine, "three holes is not a round")
        XCTAssertNil(GameSummary.make([Self.round(over: Self.level(1), putts: 2)]).leakLine, "nothing leaks")
    }

    // MARK: Windows

    func testWindowsAreOfferedOnlyWhenTheyWouldDiffer() {
        func rounds(_ count: Int) -> [SavedRound] {
            (0..<count).map { Self.round(daysAgo: Double($0), over: Self.level(1)) }
        }
        XCTAssertEqual(GameWindow.available(for: rounds(5)), [])
        XCTAssertEqual(GameWindow.available(for: rounds(6)), [.last5, .all])
        XCTAssertEqual(GameWindow.available(for: rounds(21)), [.last5, .last20, .all])
        XCTAssertEqual(GameWindow.available(for: rounds(5) + [Self.round(over: [])]), [], "an unstarted round doesn't count")
    }

    func testAWindowTakesTheMostRecentRounds() {
        let rounds = (0..<8).map { Self.round(daysAgo: Double($0), over: Self.level(1, holes: 17) + [$0]) }
        let recent = GameSummary.make(rounds.shuffled(), window: .last5)
        XCTAssertEqual(recent.basis, "5 rounds · 90 holes")
        XCTAssertEqual(recent.scoring?.trend.map(\.gross), [93, 92, 91, 90, 89])
        XCTAssertEqual(GameSummary.make(rounds, window: .last20).basis, "8 rounds · 144 holes")
    }

    // MARK: Formatting

    func testFormatting() {
        XCTAssertEqual(GameSummary.signed(0.84), "+0.8")
        XCTAssertEqual(GameSummary.signed(-0.25, places: 2), "-0.25")
        XCTAssertEqual(GameSummary.signed(0.04), "Even")
        XCTAssertEqual(GameSummary.signed(-0.04), "Even")
        XCTAssertEqual(GameSummary.percent(0.645), "65%")
        XCTAssertEqual(GameSummary.count(1, "hole"), "1 hole")
        XCTAssertEqual(GameSummary.count(0, "hole"), "0 holes")
    }

    // MARK: The seeded season

    /// The state ST_SCREEN=game opens in, which the UI test asserts on.
    func testPreviewSeason() {
        let rounds = DemoRounds.season(now: Self.now)
        XCTAssertEqual(rounds.count, 8)
        XCTAssertEqual(Set(rounds.map(\.id)).count, 8)
        XCTAssertEqual(GameWindow.available(for: rounds), [.last5, .all])
        for round in rounds {
            for (number, entry) in round.entries {
                XCTAssertLessThanOrEqual(entry.putts ?? 0, SavedRound.maxPutts(gross: entry.gross), "hole \(number)")
            }
        }
        let summary = GameSummary.make(rounds)
        XCTAssertEqual(summary.basis, "8 rounds · 137 holes")
        XCTAssertEqual(summary.scoring?.average, "88.7")
        XCTAssertEqual(summary.scoring?.detail, "7 full rounds · best 82")
        XCTAssertEqual(summary.scoring?.trend.map(\.gross), [94, 92, 91, 89, 87, 86, 82])
        XCTAssertEqual(summary.fairways.value, "58%")
        XCTAssertEqual(summary.fairways.missLine, "Misses are mostly left: 35 of 44.")
        XCTAssertEqual(summary.tiles.map(\.value), ["28%", "10%", "36.8", "13%"])
        XCTAssertEqual(summary.finishes.map(\.count), [2, 36, 78, 21])
        XCTAssertEqual(summary.leaks.map(\.value), ["3.2", "2.4", "0.8"])
        XCTAssertEqual(summary.leakLine, "The most strokes here: holes past bogey, about 3.2 a round.")

        let recent = GameSummary.make(rounds, window: .last5)
        XCTAssertEqual(recent.basis, "5 rounds · 83 holes")
        XCTAssertEqual(recent.scoring?.average, "86.0")
        XCTAssertEqual(recent.leakLine, "The most strokes here: three-putts, about 2.4 a round.")
    }
}
