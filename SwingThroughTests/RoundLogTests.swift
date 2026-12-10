import XCTest
import SwingKit
@testable import SwingThrough

final class RoundLogTests: XCTestCase {

    // MARK: Helpers

    /// An 18-hole par-72 round with every hole scored `par + over[i]`.
    static func round(over: [Int] = [Int](repeating: 1, count: 18), rating: Double? = 71.4, slope: Int? = 128,
                      index: Double? = 14.2, daysAgo: Double = 0, course: String = "Pine Hollow") -> SavedRound {
        var round = SavedRound(
            date: Date(timeIntervalSince1970: 1_800_000_000 - daysAgo * 86_400), courseName: course,
            card: RoundScoring.placeholderCard(holes: 18, par: 72),
            courseRating: rating, slopeRating: slope, handicapIndex: index)
        for (i, hole) in round.card.enumerated() where i < over.count {
            round.entries[hole.number] = HoleEntry(gross: hole.par + over[i])
        }
        return round
    }

    // MARK: Handicap in play

    func testPlayingHandicapUsesSlopeAndRating() {
        // 14.2 × 128/113 + (71.4 − 72) = 15.48 → 15
        XCTAssertEqual(Self.round().playingHandicap, 15)
    }

    func testPlayingHandicapIsNeutralWithoutARating() {
        let round = Self.round(rating: nil, slope: nil)
        XCTAssertNil(round.tee)
        XCTAssertEqual(round.playingHandicap, 14)
        XCTAssertTrue(ScorecardSummary.make(round).handicapLine.contains("course difficulty isn't applied"))
    }

    func testNineHoleCardTakesHalfTheIndex() {
        let round = SavedRound(date: Date(), courseName: "", card: RoundScoring.placeholderCard(holes: 9, par: 36),
                               handicapIndex: 14.2)
        XCTAssertEqual(round.playingHandicap, 7)      // 7.1 → 7
        XCTAssertEqual(round.title, "9-hole round")
    }

    func testNoIndexPlaysGrossOnly() {
        let round = Self.round(index: nil)
        XCTAssertNil(round.playingHandicap)
        let summary = ScorecardSummary.make(round)
        XCTAssertNil(summary.net)
        XCTAssertTrue(summary.handicapLine.contains("gross only"))
    }

    func testAnEighteenHoleRatingOnANineHoleCardIsRefused() {
        var setup = RoundSetup()
        setup.holes = 9
        setup.ratingText = "71.4"
        setup.slopeText = "128"
        XCTAssertEqual(setup.problems, ["For 9 holes, use the 9-hole course rating (near 36)."])
        setup.ratingText = "35.6"
        XCTAssertTrue(setup.problems.isEmpty)
        // 14.2 / 2 × 128/113 + (35.6 − 36) = 7.64 → 8
        setup.indexText = "14.2"
        XCTAssertEqual(setup.makeRound().playingHandicap, 8)

        var mismatched = setup.makeRound()
        mismatched.courseRating = 71.4
        XCTAssertNil(mismatched.tee, "a rating far from par never becomes a tee")
        XCTAssertEqual(mismatched.playingHandicap, 7, "falls back to the neutral share of the index")
    }

    func testWithoutAnIndexHolesCapAtParPlusFive() {
        // 17 bogeys and a 12 on a par 4. With no handicap the 12 counts as 9 (par + 5).
        var over = [Int](repeating: 1, count: 18)
        over[0] = 8
        let noIndex = Self.round(over: over, index: nil)
        XCTAssertEqual(noIndex.score.gross, 97)
        XCTAssertEqual(noIndex.score.adjustedGross, 94)
        // With a 14.2 index (15 strokes, one on hole 1) the same 12 counts as net double bogey: 7.
        XCTAssertEqual(Self.round(over: over).score.adjustedGross, 92)
    }

    func testImplausibleRatingIsNotATee() {
        XCTAssertNil(Self.round(rating: 71.4, slope: 300).tee)
        XCTAssertNotNil(Self.round(rating: 71.4, slope: 300).notCountedReason)
    }

    func testHoleLineNamesTheStrokesInPlay() {
        let round = Self.round()                       // playing handicap 15, indexes in hole order
        XCTAssertEqual(round.strokesReceived(hole: 15), 1)
        XCTAssertEqual(round.strokesReceived(hole: 16), 0)
        XCTAssertEqual(round.holeLine(15), "Par 4 · Stroke index 15 · 1 stroke")
        XCTAssertEqual(round.holeLine(16), "Par 4 · Stroke index 16")
        XCTAssertEqual(Self.round(index: 40).holeLine(1), "Par 4 · Stroke index 1 · 3 strokes")
        XCTAssertEqual(Self.round(rating: nil, slope: nil, index: -2).holeLine(18), "Par 4 · Stroke index 18 · gives 1 back")
        XCTAssertEqual(Self.round(index: nil).holeLine(1), "Par 4 · Stroke index 1")
        XCTAssertEqual(round.holeLine(99), "")
    }

    func testDemoRoundsEstimateAnIndexAndLeaveOneInProgress() {
        let rounds = DemoRounds.sample(now: Date(timeIntervalSince1970: 1_800_000_000))
        XCTAssertEqual(rounds.filter { $0.differential != nil }.count, 3)
        XCTAssertNotNil(RoundLog.indexSummary(rounds).valueText)
        XCTAssertEqual(rounds.filter { RoundLog.row($0).inProgress }.count, 1)
        XCTAssertEqual(Set(rounds.map(\.id)).count, rounds.count)
    }

    // MARK: Editing

    func testFirstTapRecordsParThenSteps() {
        var round = Self.round(over: [])
        round.adjustGross(hole: 1, by: 1)
        XCTAssertEqual(round.entries[1]?.gross, round.card[0].par)
        round.adjustGross(hole: 1, by: 1)
        XCTAssertEqual(round.entries[1]?.gross, round.card[0].par + 1)
        round.adjustGross(hole: 1, by: -1)
        round.adjustGross(hole: 1, by: -1)
        XCTAssertEqual(round.entries[1]?.gross, round.card[0].par - 1)
    }

    func testGrossIsClampedToARealScore() {
        var round = Self.round(over: [])
        round.entries[1] = HoleEntry(gross: 1)
        round.adjustGross(hole: 1, by: -1)
        XCTAssertEqual(round.entries[1]?.gross, 1)
        round.entries[1] = HoleEntry(gross: 20)
        round.adjustGross(hole: 1, by: 1)
        XCTAssertEqual(round.entries[1]?.gross, 20)
        round.adjustGross(hole: 99, by: 1)            // no such hole: nothing happens
        XCTAssertNil(round.entries[99])
    }

    func testPuttsNeedAScoreAndStayBelowIt() {
        var round = Self.round(over: [])
        round.adjustPutts(hole: 1, by: 1)
        XCTAssertNil(round.entries[1], "no putts on a hole with no score")
        round.entries[1] = HoleEntry(gross: 4)
        round.adjustPutts(hole: 1, by: 1)
        XCTAssertEqual(round.entries[1]?.putts, 2, "first tap records two putts")
        round.adjustPutts(hole: 1, by: 1)
        round.adjustPutts(hole: 1, by: 1)
        XCTAssertEqual(round.entries[1]?.putts, 3, "at most gross − 1")
        // Lowering the score pulls the putts down with it.
        round.adjustGross(hole: 1, by: -1)
        round.adjustGross(hole: 1, by: -1)
        XCTAssertEqual(round.entries[1]?.gross, 2)
        XCTAssertEqual(round.entries[1]?.putts, 1)
        for _ in 0..<5 { round.adjustPutts(hole: 1, by: -1) }
        XCTAssertEqual(round.entries[1]?.putts, 0)
    }

    func testFairwayTogglesAndSkipsParThrees() {
        var round = Self.round()
        let par4 = round.card.first { $0.par == 4 }!.number
        round.toggleFairway(hole: par4, .hit)
        XCTAssertEqual(round.entries[par4]?.fairway, .hit)
        round.toggleFairway(hole: par4, .left)
        XCTAssertEqual(round.entries[par4]?.fairway, .left)
        round.toggleFairway(hole: par4, .left)
        XCTAssertNil(round.entries[par4]?.fairway)

        round.toggleFairway(hole: par4, .hit)
        round.setPar(hole: par4, to: 3)
        XCTAssertNil(round.entries[par4]?.fairway, "a par 3 has no fairway to hit")
        round.toggleFairway(hole: par4, .hit)
        XCTAssertNil(round.entries[par4]?.fairway)
    }

    func testPenaltiesClearAtZero() {
        var round = Self.round()
        round.adjustPenalties(hole: 1, by: 1)
        XCTAssertEqual(round.entries[1]?.penalties, 1)
        round.adjustPenalties(hole: 1, by: -1)
        XCTAssertNil(round.entries[1]?.penalties)
    }

    func testParIsClamped() {
        var round = Self.round()
        round.setPar(hole: 1, to: 9)
        XCTAssertEqual(round.hole(1)?.par, 6)
        round.setPar(hole: 1, to: 1)
        XCTAssertEqual(round.hole(1)?.par, 3)
    }

    func testStrokeIndexSwapKeepsAPermutation() {
        var round = Self.round()
        round.setStrokeIndex(hole: 1, to: 7)
        XCTAssertEqual(round.hole(1)?.strokeIndex, 7)
        XCTAssertEqual(round.hole(7)?.strokeIndex, 1, "the hole that held 7 takes the old index")
        XCTAssertTrue(RoundScoring.hasValidStrokeIndexes(round.card))
        round.setStrokeIndex(hole: 1, to: 40)         // out of range: ignored
        XCTAssertEqual(round.hole(1)?.strokeIndex, 7)
    }

    func testFirstUnplayedHole() {
        var round = Self.round(over: [0, 0, 0])
        XCTAssertEqual(round.firstUnplayedHole, 4)
        round.clear(hole: 2)
        XCTAssertEqual(round.firstUnplayedHole, 2)
        XCTAssertNil(Self.round().firstUnplayedHole)
    }

    // MARK: Scorecard words

    func testSummaryOfACompleteRound() {
        var round = Self.round()                      // 18 bogeys: 90, +18
        round.entries[1]?.putts = 2
        let summary = ScorecardSummary.make(round)
        XCTAssertEqual(summary.progress, "Final")
        XCTAssertEqual(summary.gross, "90")
        XCTAssertEqual(summary.toPar, "+18")
        XCTAssertEqual(summary.net, "Net 75 (+3)")    // 15 strokes
        XCTAssertEqual(summary.nines, "Out 45 · In 45")
        XCTAssertEqual(summary.stats, ["Putts 2", "Greens 0/1"])
        // 15 holes are net pars (2 pts), 3 are net bogeys (1 pt).
        XCTAssertEqual(summary.points, "33 Stableford points")
    }

    func testSummaryInProgressAndNotStarted() {
        let started = ScorecardSummary.make(Self.round(over: [0, 1, -1]))
        XCTAssertEqual(started.progress, "Thru 3")
        XCTAssertNil(started.nines)
        let blank = ScorecardSummary.make(Self.round(over: []))
        XCTAssertEqual(blank.progress, "Not started")
        XCTAssertEqual(blank.gross, "–")
        XCTAssertNil(blank.toPar)
        XCTAssertNil(blank.points)
    }

    func testScoreNames() {
        XCTAssertEqual(ScoreName.name(gross: 1, par: 3), "Hole in one")
        XCTAssertEqual(ScoreName.name(gross: 2, par: 5), "Albatross")
        XCTAssertEqual(ScoreName.name(gross: 3, par: 5), "Eagle")
        XCTAssertEqual(ScoreName.name(gross: 3, par: 4), "Birdie")
        XCTAssertEqual(ScoreName.name(gross: 4, par: 4), "Par")
        XCTAssertEqual(ScoreName.name(gross: 5, par: 4), "Bogey")
        XCTAssertEqual(ScoreName.name(gross: 6, par: 4), "Double bogey")
        XCTAssertEqual(ScoreName.name(gross: 7, par: 4), "Triple bogey")
        XCTAssertEqual(ScoreName.name(gross: 9, par: 4), "+5")
    }

    // MARK: Index

    func testDifferentialNeedsACompleteRatedEighteen() {
        // Adjusted gross 90 (no hole above net double bogey): (90 − 71.4) × 113/128 = 16.42 → 16.4
        XCTAssertEqual(Self.round().differential ?? 0, 16.4, accuracy: 0.001)
        XCTAssertNil(Self.round().notCountedReason)

        XCTAssertNil(Self.round(over: [1, 1]).differential)
        XCTAssertEqual(Self.round(over: [1, 1]).notCountedReason, "Finish all 18 holes to count this round.")
        XCTAssertNil(Self.round(rating: nil, slope: nil).differential)
        XCTAssertEqual(Self.round(rating: nil, slope: nil).notCountedReason,
                       "Add the course rating and slope to count this round.")
    }

    func testIndexSummaryCountsDownThenEstimates() {
        XCTAssertNil(RoundLog.indexSummary([]).valueText)
        XCTAssertTrue(RoundLog.indexSummary([]).caption.hasPrefix("Three complete 18-hole rounds"))

        let two = [Self.round(daysAgo: 1), Self.round(daysAgo: 2), Self.round(over: [1], daysAgo: 0)]
        XCTAssertEqual(RoundLog.indexSummary(two).caption, "1 more counting round to estimate an index.")

        // Three rounds: lowest differential − 2.0.  16.4 − 2.0 = 14.4
        let three = two + [Self.round(daysAgo: 3)]
        let summary = RoundLog.indexSummary(three)
        XCTAssertEqual(summary.valueText, "14.4")
        XCTAssertEqual(summary.caption, "From your last 3 rounds: the lowest differential counts.")
        XCTAssertTrue(summary.note.contains("not an official Handicap Index"))
    }

    func testIndexUsesTheMostRecentTwenty() {
        // 21 rounds; the oldest is far the best and must fall out of the record.
        var rounds = (0..<20).map { Self.round(daysAgo: Double($0)) }
        rounds.append(Self.round(over: [Int](repeating: 0, count: 18), daysAgo: 400))
        let estimate = RoundLog.indexEstimate(rounds)
        XCTAssertEqual(estimate?.scoresUsed, 20)
        XCTAssertEqual(estimate?.index ?? 0, 16.4, accuracy: 0.001)
    }

    func testRows() {
        let done = RoundLog.row(Self.round())
        XCTAssertEqual(done.scoreText, "90")
        XCTAssertEqual(done.toParText, "+18")
        XCTAssertEqual(done.detail, "Net 75 · 33 pts · Diff 16.4")
        XCTAssertFalse(done.inProgress)

        let partial = RoundLog.row(Self.round(over: [0, 0, 1], index: nil, course: " "))
        XCTAssertEqual(partial.title, "18-hole round")
        XCTAssertEqual(partial.scoreText, "13 thru 3")
        XCTAssertTrue(partial.inProgress)
        XCTAssertFalse(partial.detail.contains("Net"))

        let blank = RoundLog.row(Self.round(over: []))
        XCTAssertEqual(blank.scoreText, "Not started")
        XCTAssertEqual(blank.detail, "18 holes · par 72")
    }

    // MARK: Setup

    func testSetupParsesWhatGolfersType() {
        XCTAssertEqual(RoundSetup.decimal("71,4"), 71.4)
        XCTAssertEqual(RoundSetup.decimal(" 71.4 "), 71.4)
        XCTAssertNil(RoundSetup.decimal("seventy"))
        XCTAssertEqual(RoundSetup.index("+1.2"), -1.2)
        XCTAssertEqual(RoundSetup.index("12"), 12)
        XCTAssertNil(RoundSetup.index(""))
    }

    func testSetupProblems() {
        var setup = RoundSetup()
        XCTAssertTrue(setup.problems.isEmpty, "everything is optional")

        setup.ratingText = "71.4"
        XCTAssertEqual(setup.problems, ["Enter both the course rating and the slope, or leave both blank."])
        setup.slopeText = "128"
        XCTAssertTrue(setup.problems.isEmpty)
        setup.slopeText = "300"
        XCTAssertEqual(setup.problems, ["Slope runs from 55 to 155. Check the scorecard."])
        setup.ratingText = "40"
        setup.slopeText = "128"
        XCTAssertEqual(setup.problems, ["Course rating sits near par (72). Check the scorecard."])
        setup.ratingText = "71.4"
        setup.slopeText = "128"

        setup.parText = "20"
        XCTAssertEqual(setup.problems, ["Par for 18 holes is between 54 and 90."])
        setup.parText = "71"
        setup.indexText = "72"
        XCTAssertEqual(setup.problems, ["Handicap index runs from +10 to 54."])
        setup.indexText = "+2.0"
        XCTAssertTrue(setup.problems.isEmpty)
    }

    func testSetupMakesARound() {
        var setup = RoundSetup()
        setup.courseName = "  Pine Hollow "
        setup.holes = 9
        setup.indexText = "18.0"
        let round = setup.makeRound(date: Date(timeIntervalSince1970: 0))
        XCTAssertEqual(round.courseName, "Pine Hollow")
        XCTAssertEqual(round.card.count, 9)
        XCTAssertEqual(round.par, 36)
        XCTAssertEqual(round.playingHandicap, 9)
        XCTAssertTrue(round.entries.isEmpty)
    }

    func testSetupPrefillsTheIndex() {
        XCTAssertEqual(RoundSetup.prefilled(from: []).indexText, "")
        // Fewer than three counting rounds: reuse the index typed last time.
        XCTAssertEqual(RoundSetup.prefilled(from: [Self.round(index: 9.9, daysAgo: 0), Self.round(index: 20, daysAgo: 5)]).indexText, "9.9")
        // Enough rounds: use the estimate.
        let three = (0..<3).map { Self.round(daysAgo: Double($0)) }
        XCTAssertEqual(RoundSetup.prefilled(from: three).indexText, "14.4")
    }

    // MARK: Archive

    func testArchiveRoundTrips() throws {
        var round = Self.round()
        round.entries[3] = HoleEntry(gross: 5, putts: 2, fairway: .left, penalties: 1)
        let back = try RoundArchive.decode(RoundArchive.encode([round]))
        XCTAssertEqual(back, [round])
    }

    func testArchiveSavesLoadsAndSetsAsideAnUnreadableFile() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("rounds-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: dir) }
        let url = dir.appendingPathComponent("rounds.json")

        XCTAssertEqual(RoundArchive.load(from: url).rounds, [])
        XCTAssertFalse(RoundArchive.load(from: url).unreadable, "a missing file is just an empty log")

        let round = Self.round()
        try RoundArchive.save([round], to: url)
        XCTAssertEqual(RoundArchive.load(from: url).rounds, [round])

        let garbage = Data("{\"version\": 9, \"rounds\": \"no\"}".utf8)
        try garbage.write(to: url)
        let loaded = RoundArchive.load(from: url)
        XCTAssertTrue(loaded.unreadable)
        XCTAssertTrue(loaded.rounds.isEmpty)
        XCTAssertEqual(try Data(contentsOf: RoundArchive.unreadableCopyURL(for: url)), garbage,
                       "the unreadable file is kept beside the log")
    }

    // MARK: Shot distance

    private func fix(_ lat: Double, _ lon: Double, accuracy: Double) -> LocationFix {
        LocationFix(point: GeoPoint(latitude: lat, longitude: lon), accuracyMeters: accuracy)
    }

    func testShotReadingStates() {
        XCTAssertEqual(ShotMeasure.reading(start: nil, current: nil), .waitingForFix)
        XCTAssertEqual(ShotMeasure.reading(start: nil, current: fix(40, -75, accuracy: -1)), .waitingForFix,
                       "a negative accuracy means the fix is invalid")
        XCTAssertEqual(ShotMeasure.reading(start: nil, current: fix(40, -75, accuracy: 30)),
                       .tooUncertain(plusMinusYards: 33))
        XCTAssertEqual(ShotMeasure.reading(start: nil, current: fix(40, -75, accuracy: 5)),
                       .readyToMark(plusMinusYards: 6))
    }

    func testShotDistanceCarriesBothErrors() {
        // 0.001° of latitude is 111.19 m = 121.6 yd.
        let reading = ShotMeasure.reading(start: fix(40, -75, accuracy: 3), current: fix(40.001, -75, accuracy: 4))
        // √(3² + 4²) = 5 m = 5.47 yd → 6
        XCTAssertEqual(reading, .distance(yards: 122, plusMinusYards: 6))
        let words = ShotMeasure.words(reading)
        XCTAssertEqual(words.headline, "122")
        XCTAssertEqual(words.unit, "yd")
        XCTAssertTrue(words.caption.hasPrefix("±6 yd from GPS."))
    }

    /// The reading ST_SCREEN=shot shows, which the UI test asserts on.
    func testPreviewShotReading() {
        let reading = ShotMeasure.reading(start: fix(40.0, -75.0, accuracy: 3), current: fix(40.0013, -75.0, accuracy: 4))
        XCTAssertEqual(reading, .distance(yards: 158, plusMinusYards: 6))
    }

    /// The state ST_SCREEN=scorecard opens in, which the UI test asserts on.
    func testPreviewScorecardState() {
        let round = DemoRounds.sample().first { $0.id == DemoRounds.inProgressID }
        XCTAssertEqual(round?.firstUnplayedHole, 7)
        XCTAssertEqual(round?.hole(7)?.par, 5)
        XCTAssertEqual(round?.score.gross, 27)
    }

    func testShotDistanceIsWithheldWhenTheFixGoesLoose() {
        let reading = ShotMeasure.reading(start: fix(40, -75, accuracy: 3), current: fix(40.001, -75, accuracy: 40))
        XCTAssertEqual(reading, .tooUncertain(plusMinusYards: 44))
        XCTAssertNil(ShotMeasure.words(reading).unit, "no number while the position can't be trusted")
    }

    func testShortDistanceSaysItIsInsideTheError() {
        let reading = ShotMeasure.reading(start: fix(40, -75, accuracy: 5), current: fix(40.00001, -75, accuracy: 5))
        guard case .distance(let yards, let plusMinus) = reading else { return XCTFail("expected a distance") }
        XCTAssertLessThanOrEqual(yards, plusMinus)
        XCTAssertTrue(ShotMeasure.words(reading).caption.hasPrefix("Still inside GPS error"))
    }
}
