// WHS arithmetic, round scoring and course geometry — checked against worked examples
// from the Rules of Handicapping and known great-circle distances.
import XCTest
@testable import SwingKit

final class HandicapTests: XCTestCase {

    private let tee = TeeRating(name: "Blue", courseRating: 71.4, slopeRating: 128, par: 72, yards: 6540)

    // MARK: - Course and playing handicap

    func testCourseHandicapFormula() {
        // 14.2 × 128/113 + (71.4 − 72) = 16.085 − 0.6 = 15.485 → 15
        XCTAssertEqual(Handicap.courseHandicapExact(index: 14.2, tee: tee), 15.4849, accuracy: 0.0001)
        XCTAssertEqual(Handicap.courseHandicap(index: 14.2, tee: tee), 15)
        // A standard-slope course with rating equal to par returns the index itself.
        let neutral = TeeRating(name: "N", courseRating: 72, slopeRating: 113, par: 72)
        XCTAssertEqual(Handicap.courseHandicap(index: 10.4, tee: neutral), 10)
        XCTAssertEqual(Handicap.courseHandicap(index: 10.5, tee: neutral), 11)
    }

    func testPlusHandicapsRoundHalfUpTowardZero() {
        let neutral = TeeRating(name: "N", courseRating: 72, slopeRating: 113, par: 72)
        XCTAssertEqual(Handicap.roundHalfUp(-1.5), -1)
        XCTAssertEqual(Handicap.roundHalfUp(-1.6), -2)
        XCTAssertEqual(Handicap.roundHalfUp(1.5), 2)
        XCTAssertEqual(Handicap.courseHandicap(index: -1.5, tee: neutral), -1)
    }

    func testPlayingHandicapAppliesAllowanceToTheUnroundedCourseHandicap() {
        // 15.485 × 0.95 = 14.71 → 15 (rounding the course handicap first would also give
        // 14.25 → 14, so this pins the unrounded rule).
        XCTAssertEqual(Handicap.playingHandicap(index: 14.2, tee: tee, allowance: 0.95), 15)
        XCTAssertEqual(Handicap.playingHandicap(index: 14.2, tee: tee, allowance: 0.85), 13)
        XCTAssertEqual(Handicap.playingHandicap(index: 14.2, tee: tee), 15)
    }

    // MARK: - Stroke allocation

    func testStrokesGoToTheHardestHolesFirst() {
        let si = Array(1...18)
        XCTAssertEqual(Handicap.strokeAllocation(handicap: 0, strokeIndexes: si), [Int](repeating: 0, count: 18))
        let ten = Handicap.strokeAllocation(handicap: 10, strokeIndexes: si)
        XCTAssertEqual(ten, [Int](repeating: 1, count: 10) + [Int](repeating: 0, count: 8))
        let twentyTwo = Handicap.strokeAllocation(handicap: 22, strokeIndexes: si)
        XCTAssertEqual(twentyTwo, [Int](repeating: 2, count: 4) + [Int](repeating: 1, count: 14))
        XCTAssertEqual(twentyTwo.reduce(0, +), 22)
        XCTAssertEqual(Handicap.strokeAllocation(handicap: 36, strokeIndexes: si), [Int](repeating: 2, count: 18))
        XCTAssertEqual(Handicap.strokeAllocation(handicap: 54, strokeIndexes: si).reduce(0, +), 54)
    }

    func testAllocationFollowsStrokeIndexNotCardOrder() {
        // Hole 1 is the easiest (SI 18), hole 2 the hardest (SI 1).
        let si = [18, 1, 9, 5, 13, 3, 15, 7, 11, 2, 17, 6, 10, 14, 4, 16, 8, 12]
        let strokes = Handicap.strokeAllocation(handicap: 3, strokeIndexes: si)
        XCTAssertEqual(strokes[1], 1); XCTAssertEqual(strokes[9], 1); XCTAssertEqual(strokes[5], 1)
        XCTAssertEqual(strokes.reduce(0, +), 3)
        XCTAssertEqual(strokes[0], 0)
    }

    func testPlusHandicapGivesStrokesBackOnTheEasiestHoles() {
        let strokes = Handicap.strokeAllocation(handicap: -2, strokeIndexes: Array(1...18))
        XCTAssertEqual(strokes[17], -1); XCTAssertEqual(strokes[16], -1)
        XCTAssertEqual(strokes.reduce(0, +), -2)
        XCTAssertEqual(strokes[0], 0)
    }

    func testNineHoleCardAllocatesAcrossItsOwnNine() {
        // A back nine with odd stroke indexes: 7 strokes land on its 7 hardest holes.
        let si = [3, 11, 1, 17, 7, 13, 5, 15, 9]
        let strokes = Handicap.strokeAllocation(handicap: 7, strokeIndexes: si)
        XCTAssertEqual(strokes.reduce(0, +), 7)
        XCTAssertEqual(strokes[3], 0)   // SI 17
        XCTAssertEqual(strokes[7], 0)   // SI 15
        XCTAssertEqual(Handicap.strokeAllocation(handicap: 11, strokeIndexes: si).reduce(0, +), 11)
        XCTAssertEqual(Handicap.strokeAllocation(handicap: 5, strokeIndexes: []), [])
    }

    // MARK: - Hole scores

    func testNetDoubleBogeyAndStableford() {
        XCTAssertEqual(Handicap.netDoubleBogey(par: 4, strokes: 1), 7)
        XCTAssertEqual(Handicap.netDoubleBogey(par: 3, strokes: 0), 5)
        XCTAssertEqual(Handicap.stablefordPoints(gross: 4, par: 4, strokes: 0), 2)
        XCTAssertEqual(Handicap.stablefordPoints(gross: 5, par: 4, strokes: 1), 2)
        XCTAssertEqual(Handicap.stablefordPoints(gross: 3, par: 4, strokes: 1), 4)
        XCTAssertEqual(Handicap.stablefordPoints(gross: 9, par: 4, strokes: 1), 0)
        XCTAssertEqual(Handicap.stablefordPoints(gross: 4, par: 4, strokes: -1), 1)
    }

    // MARK: - Differential and index

    func testScoreDifferential() {
        // (113/128) × (90 − 71.4) = 16.42 → 16.4
        XCTAssertEqual(Handicap.scoreDifferential(adjustedGross: 90, tee: tee), 16.4)
        // A PCC of +1 (harder day) lowers the differential.
        XCTAssertEqual(Handicap.scoreDifferential(adjustedGross: 90, tee: tee, pcc: 1), 15.5)
    }

    func testIndexNeedsThreeScores() {
        XCTAssertNil(Handicap.index(differentials: []))
        XCTAssertNil(Handicap.index(differentials: [12.0, 14.0]))
    }

    func testIndexTableForSmallRecords() {
        XCTAssertEqual(Handicap.index(differentials: [15.3, 17.1, 20.0])?.index, 13.3)      // lowest − 2.0
        XCTAssertEqual(Handicap.index(differentials: [15.3, 17.1, 20.0, 18.0])?.index, 14.3) // lowest − 1.0
        XCTAssertEqual(Handicap.index(differentials: [15.3, 17.1, 20.0, 18.0, 16.0])?.index, 15.3)
        // Six: average of the lowest two, − 1.0 → (15.3 + 16.0)/2 − 1 = 14.65 → 14.7
        XCTAssertEqual(Handicap.index(differentials: [15.3, 17.1, 20.0, 18.0, 16.0, 19.0])?.index, 14.7)
    }

    func testIndexUsesLowestEightOfTheLatestTwenty() {
        let latest = (1...20).map { Double($0) }            // lowest 8 = 1…8, mean 4.5
        let older = [0.1, 0.2, 0.3]                          // beyond the 20-score window
        let estimate = Handicap.index(differentials: latest + older)
        XCTAssertEqual(estimate?.index, 4.5)
        XCTAssertEqual(estimate?.scoresUsed, 20)
        XCTAssertEqual(estimate?.scoresCounted, 8)
        XCTAssertEqual(estimate?.counting, (1...8).map { Double($0) })
    }

    func testIndexRuleCoversEveryRecordSize() {
        let expected: [Int: Int] = [3: 1, 4: 1, 5: 1, 6: 2, 7: 2, 8: 2, 9: 3, 10: 3, 11: 3, 12: 4,
                                    13: 4, 14: 4, 15: 5, 16: 5, 17: 6, 18: 6, 19: 7, 20: 8]
        for (count, lowest) in expected {
            XCTAssertEqual(Handicap.indexRule(count: count)?.lowest, lowest, "\(count) scores")
        }
        XCTAssertNil(Handicap.indexRule(count: 2))
    }

    func testIndexIsCappedAt54AndFormatsPlusIndexes() {
        XCTAssertEqual(Handicap.index(differentials: [70, 72, 75, 71, 73])?.index, 54.0)
        XCTAssertEqual(Handicap.formatIndex(12.44), "12.4")
        XCTAssertEqual(Handicap.formatIndex(-1.2), "+1.2")
        XCTAssertEqual(Handicap.formatIndex(0), "0.0")
        XCTAssertEqual(Handicap.formatHandicap(-2), "+2")
        XCTAssertEqual(Handicap.formatHandicap(14), "14")
    }

    // MARK: - Round scoring

    private func card() -> [HoleSpec] {
        let pars = [4, 5, 3, 4, 4, 3, 5, 4, 4, 4, 3, 5, 4, 4, 3, 4, 5, 4]   // par 72
        let si = [7, 3, 15, 1, 11, 17, 5, 9, 13, 8, 16, 4, 2, 12, 18, 10, 6, 14]
        return (0..<18).map { HoleSpec(number: $0 + 1, par: pars[$0], strokeIndex: si[$0]) }
    }

    func testFullRoundTotals() {
        let card = card()
        // Bogey golf with one blow-up on hole 4 (par 4, SI 1): a 10.
        var entries: [Int: HoleEntry] = [:]
        for hole in card { entries[hole.number] = HoleEntry(gross: hole.par + 1) }
        entries[4] = HoleEntry(gross: 10)
        let round = RoundScoring.score(card: card, entries: entries, handicap: 18)

        XCTAssertTrue(round.isComplete)
        XCTAssertEqual(round.gross, 72 + 18 + 5)            // 95
        XCTAssertEqual(round.toPar, 23)
        XCTAssertEqual(round.net, 95 - 18)
        // One stroke a hole: every bogey is a net par (2 pts); the 10 scores 0.
        XCTAssertEqual(round.stableford, 17 * 2)
        // The 10 is capped at net double bogey: 4 + 2 + 1 = 7.
        XCTAssertEqual(round.adjustedGross, 95 - 3)
        XCTAssertEqual(round.differential(tee: tee), Handicap.scoreDifferential(adjustedGross: 92, tee: tee))
        XCTAssertEqual(RoundScore.formatToPar(round.toPar), "+23")
        XCTAssertEqual(RoundScore.formatToPar(0), "E")
        XCTAssertEqual(RoundScore.formatToPar(-2), "-2")
    }

    func testPartialRoundScoresOnlyHolesPlayedAndHasNoDifferential() {
        let card = card()
        let entries = [1: HoleEntry(gross: 5), 2: HoleEntry(gross: 5), 3: HoleEntry(gross: 0)]
        let round = RoundScoring.score(card: card, entries: entries, handicap: nil)
        XCTAssertEqual(round.holesPlayed, 2)
        XCTAssertFalse(round.isComplete)
        XCTAssertEqual(round.gross, 10)
        XCTAssertEqual(round.toPar, 1)
        XCTAssertEqual(round.net, 10)
        XCTAssertNil(round.differential(tee: tee))
    }

    func testNineHoleCardIsScoredButGivesNoIndexDifferential() {
        let nine = Array(card().prefix(9))
        var entries: [Int: HoleEntry] = [:]
        for hole in nine { entries[hole.number] = HoleEntry(gross: hole.par) }
        let round = RoundScoring.score(card: nine, entries: entries, handicap: 9)
        XCTAssertTrue(round.isComplete)
        XCTAssertEqual(round.stableford, 9 * 3)
        XCTAssertNil(round.differential(tee: tee))
    }

    func testStatsCountOnlyWhatWasRecorded() {
        let card = card()
        let entries: [Int: HoleEntry] = [
            1: HoleEntry(gross: 4, putts: 2, fairway: .hit),                 // par 4, GIR
            2: HoleEntry(gross: 6, putts: 2, fairway: .left, penalties: 1),  // par 5, on in 4 → no GIR
            3: HoleEntry(gross: 3, putts: 2, fairway: .hit),                 // par 3: fairway ignored, GIR
            4: HoleEntry(gross: 5),                                          // nothing recorded
        ]
        let round = RoundScoring.score(card: card, entries: entries, handicap: nil)
        XCTAssertEqual(round.putts, 6)
        XCTAssertEqual(round.greens?.hit, 2); XCTAssertEqual(round.greens?.of, 3)
        XCTAssertEqual(round.fairways?.hit, 1); XCTAssertEqual(round.fairways?.of, 2)
        XCTAssertEqual(round.penalties, 1)

        let bare = RoundScoring.score(card: card, entries: [1: HoleEntry(gross: 4)], handicap: nil)
        XCTAssertNil(bare.putts); XCTAssertNil(bare.greens); XCTAssertNil(bare.fairways); XCTAssertNil(bare.penalties)
    }

    func testPlaceholderCard() {
        let standard = RoundScoring.placeholderCard(holes: 18, par: 72)
        XCTAssertEqual(standard.count, 18)
        XCTAssertEqual(standard.map(\.par).reduce(0, +), 72)
        XCTAssertTrue(RoundScoring.hasValidStrokeIndexes(standard))
        XCTAssertEqual(RoundScoring.placeholderCard(holes: 18, par: 70).map(\.par).reduce(0, +), 70)
        XCTAssertEqual(RoundScoring.placeholderCard(holes: 18, par: 70).filter { $0.par == 3 }.count, 2)
        XCTAssertEqual(RoundScoring.placeholderCard(holes: 18, par: 73).filter { $0.par == 5 }.count, 1)
        XCTAssertEqual(RoundScoring.placeholderCard(holes: 9, par: 35).map(\.par).reduce(0, +), 35)
        XCTAssertEqual(RoundScoring.placeholderCard(holes: 0), [])
        XCTAssertFalse(RoundScoring.hasValidStrokeIndexes([HoleSpec(number: 1, par: 4, strokeIndex: 2)]))
    }

    // MARK: - Tees

    func testTeeAdvice() {
        XCTAssertEqual(TeeAdvisor.suggestedYardage(driverCarryYards: 230), 6450)
        let tees = [
            TeeRating(name: "Black", courseRating: 74.1, slopeRating: 139, par: 72, yards: 7100),
            TeeRating(name: "Blue", courseRating: 71.4, slopeRating: 128, par: 72, yards: 6540),
            TeeRating(name: "White", courseRating: 69.0, slopeRating: 121, par: 72, yards: 6010),
            TeeRating(name: "Unmeasured", courseRating: 67, slopeRating: 113, par: 72),
        ]
        XCTAssertEqual(TeeAdvisor.recommend(from: tees, driverCarryYards: 230)?.name, "Blue")
        XCTAssertEqual(TeeAdvisor.recommend(from: tees, driverCarryYards: 200)?.name, "White")
        XCTAssertEqual(TeeAdvisor.recommend(from: tees, driverCarryYards: 290)?.name, "Black")
        XCTAssertNil(TeeAdvisor.recommend(from: [tees[3]], driverCarryYards: 230))
        XCTAssertTrue(tees[0].isPlausible)
        XCTAssertFalse(TeeRating(name: "x", courseRating: 72, slopeRating: 200, par: 72).isPlausible)
    }

    // MARK: - Geometry

    func testHaversineAgainstKnownDistances() {
        // One degree of latitude is 111.195 km on the mean-radius sphere.
        let a = GeoPoint(latitude: 40, longitude: -75), b = GeoPoint(latitude: 41, longitude: -75)
        XCTAssertEqual(CourseGeometry.meters(from: a, to: b), 111_195, accuracy: 5)
        XCTAssertEqual(CourseGeometry.meters(from: a, to: a), 0, accuracy: 1e-6)
        // 0.001° of latitude ≈ 111.2 m ≈ 121.6 yd — a short iron.
        let green = GeoPoint(latitude: 40.001, longitude: -75)
        XCTAssertEqual(CourseGeometry.yards(from: a, to: green), 121.6, accuracy: 0.1)
    }

    func testBearings() {
        let o = GeoPoint(latitude: 40, longitude: -75)
        XCTAssertEqual(CourseGeometry.bearing(from: o, to: GeoPoint(latitude: 41, longitude: -75)), 0, accuracy: 1e-6)
        XCTAssertEqual(CourseGeometry.bearing(from: o, to: GeoPoint(latitude: 39, longitude: -75)), 180, accuracy: 1e-6)
        XCTAssertEqual(CourseGeometry.bearing(from: o, to: GeoPoint(latitude: 40, longitude: -74.99)), 90, accuracy: 0.01)
        XCTAssertEqual(CourseGeometry.bearing(from: o, to: GeoPoint(latitude: 40, longitude: -75.01)), 270, accuracy: 0.01)
        XCTAssertEqual(CourseGeometry.compassPoint(0), "N")
        XCTAssertEqual(CourseGeometry.compassPoint(359), "N")
        XCTAssertEqual(CourseGeometry.compassPoint(22.5), "NNE")
        XCTAssertEqual(CourseGeometry.compassPoint(225), "SW")
        XCTAssertEqual(CourseGeometry.compassPoint(-90), "W")
    }

    func testDestinationRoundTripsWithDistanceAndBearing() {
        let origin = GeoPoint(latitude: 33.5031, longitude: -82.0199)
        for bearing in [0.0, 47, 135, 260, 359] {
            let p = CourseGeometry.destination(from: origin, bearing: bearing, yards: 187)
            XCTAssertEqual(CourseGeometry.yards(from: origin, to: p), 187, accuracy: 0.01)
            XCTAssertEqual(CourseGeometry.bearing(from: origin, to: p), bearing, accuracy: 0.01)
            XCTAssertTrue(p.isValid)
        }
    }

    func testLayupLeavesTheRequestedDistance() {
        let tee = GeoPoint(latitude: 33.5031, longitude: -82.0199)
        let pin = CourseGeometry.destination(from: tee, bearing: 30, yards: 520)
        let layup = CourseGeometry.layupPoint(from: tee, to: pin, leaveYards: 100)
        XCTAssertNotNil(layup)
        XCTAssertEqual(CourseGeometry.yards(from: layup!, to: pin), 100, accuracy: 0.05)
        XCTAssertEqual(CourseGeometry.yards(from: tee, to: layup!), 420, accuracy: 0.05)
        XCTAssertNil(CourseGeometry.layupPoint(from: tee, to: pin, leaveYards: 600))
    }

    func testPlaysLike() {
        XCTAssertEqual(CourseGeometry.playsLikeYards(yards: 150, elevationChangeFeet: 30), 160)
        XCTAssertEqual(CourseGeometry.playsLikeYards(yards: 150, elevationChangeFeet: -15), 145)
        XCTAssertEqual(CourseGeometry.playsLikeYards(yards: 150, elevationChangeFeet: 0), 150)
        XCTAssertEqual(CourseGeometry.playsLikeYards(yards: 5, elevationChangeFeet: -60), 0)
    }

    func testHoleMaximumWithoutAHandicapIsParPlusFive() {
        let card = RoundScoring.placeholderCard(holes: 18, par: 72)
        var entries: [Int: HoleEntry] = [:]
        for hole in card { entries[hole.number] = HoleEntry(gross: 5) }
        entries[1] = HoleEntry(gross: 12)
        // No handicap: the 12 counts as 9. Gross 97 → adjusted 94.
        let gross = RoundScoring.score(card: card, entries: entries, handicap: nil)
        XCTAssertEqual(gross.holes[0].maximumScore, 9)
        XCTAssertEqual(gross.adjustedGross, 94)
        // Scratch (handicap 0) is a handicap: net double bogey applies, the 12 counts as 6.
        let scratch = RoundScoring.score(card: card, entries: entries, handicap: 0)
        XCTAssertEqual(scratch.holes[0].maximumScore, 6)
        XCTAssertEqual(scratch.adjustedGross, 91)
    }
}
