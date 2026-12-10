// What a shared round's image is built from.
import XCTest
import SwingKit
@testable import SwingThrough

final class RoundCardContentTests: XCTestCase {

    private static func round(pars: [Int] = [4, 5, 3, 4, 4, 3, 5, 4, 4, 4, 3, 5, 4, 4, 3, 4, 5, 4],
                              over: [Int], name: String = "Pine Hollow", index: Double? = nil) -> SavedRound {
        let card = pars.indices.map { HoleSpec(number: $0 + 1, par: pars[$0], strokeIndex: $0 + 1) }
        var round = SavedRound(date: Date(timeIntervalSince1970: 1_800_000_000), courseName: name, card: card,
                               courseRating: nil, slopeRating: nil, handicapIndex: index)
        for (i, hole) in card.enumerated() where i < over.count {
            round.entries[hole.number] = HoleEntry(gross: hole.par + over[i])
        }
        return round
    }

    func testNothingToShareBeforeAHoleIsScored() {
        XCTAssertNil(RoundCardContent.make(Self.round(over: []), dateText: "10 December 2026"))
    }

    func testAFinishedRoundHasBothNinesAndItsTotals() throws {
        let over = [1, 0, -1, 2, 0, 1, -2, 1, 0, 1, 1, 0, 3, 0, 1, 0, 1, 1]
        let content = try XCTUnwrap(RoundCardContent.make(Self.round(over: over), dateText: "10 December 2026"))

        XCTAssertEqual(content.title, "Pine Hollow")
        XCTAssertEqual(content.dateText, "10 December 2026")
        XCTAssertEqual(content.progress, "Final")
        XCTAssertEqual(content.gross, "82")
        XCTAssertEqual(content.toPar, "+10")
        XCTAssertEqual(content.lines, ["27 Stableford points"])
        XCTAssertNil(content.statsLine, "no putts, fairways or penalties were entered")

        XCTAssertEqual(content.rows.map(\.label), ["Out", "In"])
        XCTAssertEqual(content.rows.map(\.par), [36, 36])
        XCTAssertEqual(content.rows.map(\.gross), [38, 44])
        XCTAssertEqual(content.rows[0].cells.map(\.id), Array(1...9))
        XCTAssertEqual(content.rows[1].cells.map(\.id), Array(10...18))
        XCTAssertEqual(content.rows[0].cells.map(\.gross), [5, 5, 2, 6, 4, 4, 3, 5, 4])
        XCTAssertEqual(content.rows[0].cells.map(\.mark),
                       [.bogey, .par, .birdie, .double, .par, .bogey, .eagle, .bogey, .par])
        XCTAssertEqual(content.rows[1].cells[3].mark, .double, "a triple is marked like a double")
    }

    func testARoundInProgressLeavesUnplayedHolesAndPartTotalsBlank() throws {
        let content = try XCTUnwrap(RoundCardContent.make(Self.round(over: [1, 0, 1, 2, 0, 0]), dateText: "Today"))
        XCTAssertEqual(content.progress, "Thru 6")
        XCTAssertEqual(content.gross, "27")
        XCTAssertEqual(content.toPar, "+4")
        XCTAssertEqual(content.rows.map(\.gross), [nil, nil], "six holes are not a nine")
        XCTAssertEqual(content.rows[0].cells.map(\.gross), [5, 5, 4, 6, 4, 3, nil, nil, nil])
        XCTAssertEqual(content.rows[0].cells.suffix(3).map(\.mark), [.notPlayed, .notPlayed, .notPlayed])
        XCTAssertTrue(content.rows[1].cells.allSatisfy { $0.gross == nil })
    }

    func testAFrontNineCompleteShowsItsTotalWhileTheBackWaits() throws {
        let content = try XCTUnwrap(RoundCardContent.make(Self.round(over: Array(repeating: 1, count: 9)), dateText: "Today"))
        XCTAssertEqual(content.rows.map(\.gross), [45, nil])
    }

    func testANineHoleCardIsOneRowCalledTotal() throws {
        let round = Self.round(pars: [4, 3, 5, 4, 4, 3, 4, 5, 4], over: Array(repeating: 0, count: 9))
        let content = try XCTUnwrap(RoundCardContent.make(round, dateText: "Today"))
        XCTAssertEqual(content.rows.map(\.label), ["Total"])
        XCTAssertEqual(content.rows.map(\.gross), [36])
        XCTAssertEqual(content.toPar, "E")
    }

    func testAnOddLengthCardLabelsRowsByTheirHoles() throws {
        let round = Self.round(pars: Array(repeating: 4, count: 12), over: Array(repeating: 1, count: 12))
        let content = try XCTUnwrap(RoundCardContent.make(round, dateText: "Today"))
        XCTAssertEqual(content.rows.map(\.label), ["1–9", "10–12"])
        XCTAssertEqual(content.rows.map { $0.cells.count }, [9, 3])
        XCTAssertEqual(content.rows.map(\.gross), [45, 15])
    }

    func testHandicapAndRecordedExtrasAppear() throws {
        var round = Self.round(over: Array(repeating: 1, count: 18), index: 18.0)
        for hole in 1...18 { round.adjustPutts(hole: hole, by: 1) }
        let content = try XCTUnwrap(RoundCardContent.make(round, dateText: "Today"))
        XCTAssertEqual(content.lines, ["Net 72 (E)", "36 Stableford points"])
        XCTAssertEqual(content.statsLine, "Putts 36 · Greens 0/18")
    }

    func testAnUnnamedCourseFallsBackToTheCardLength() throws {
        let content = try XCTUnwrap(RoundCardContent.make(Self.round(over: [0], name: "  "), dateText: "Today"))
        XCTAssertEqual(content.title, "18-hole round")
    }

    func testAccessibilitySummaryReadsLikeASentence() throws {
        let finished = try XCTUnwrap(RoundCardContent.make(Self.round(over: Array(repeating: 1, count: 18)), dateText: "10 December 2026"))
        XCTAssertEqual(finished.accessibilitySummary, "Pine Hollow, 10 December 2026. 90, +18 to par. 18 Stableford points.")
        let partial = try XCTUnwrap(RoundCardContent.make(Self.round(over: [0, 0]), dateText: "Today"))
        XCTAssertEqual(partial.accessibilitySummary, "Pine Hollow, Today. 9 thru 2, even par. 4 Stableford points.")
    }

    func testMarks() {
        XCTAssertEqual(RoundCardContent.Mark.of(gross: 0, par: 4), .notPlayed)
        XCTAssertEqual(RoundCardContent.Mark.of(gross: 1, par: 3), .eagle)
        XCTAssertEqual(RoundCardContent.Mark.of(gross: 2, par: 5), .eagle)
        XCTAssertEqual(RoundCardContent.Mark.of(gross: 3, par: 4), .birdie)
        XCTAssertEqual(RoundCardContent.Mark.of(gross: 4, par: 4), .par)
        XCTAssertEqual(RoundCardContent.Mark.of(gross: 5, par: 4), .bogey)
        XCTAssertEqual(RoundCardContent.Mark.of(gross: 9, par: 4), .double)
    }
}
