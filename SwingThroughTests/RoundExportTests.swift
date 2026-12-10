// The rounds spreadsheet file.
import XCTest
import SwingKit
@testable import SwingThrough

final class RoundExportTests: XCTestCase {

    private static let utc = TimeZone(identifier: "UTC") ?? .current

    private func round(_ name: String, day: Int, pars: [Int] = [4, 3, 5], rating: Double? = nil, slope: Int? = nil,
                       index: Double? = nil) -> SavedRound {
        let card = pars.indices.map { HoleSpec(number: $0 + 1, par: pars[$0], strokeIndex: pars.count - $0) }
        // 1 December 2026 00:00 UTC, plus whole days.
        let date = Date(timeIntervalSince1970: 1_796_083_200 + Double(day) * 86_400)
        return SavedRound(date: date, courseName: name, card: card,
                          courseRating: rating, slopeRating: slope, handicapIndex: index)
    }

    func testOneRowPerHoleScoredOldestRoundFirst() {
        var later = round("Pine Hollow", day: 9, rating: 71.4, slope: 128, index: 15.1)
        later.entries[1] = HoleEntry(gross: 5, putts: 2, fairway: .left, penalties: 1)
        later.entries[2] = HoleEntry(gross: 3, putts: 1)
        var earlier = round("Marsh Creek", day: 2)
        earlier.entries[3] = HoleEntry(gross: 6, fairway: .hit)

        let csv = RoundExport.csv([later, earlier], timeZone: Self.utc)
        XCTAssertEqual(csv, """
        date,course,course_rating,slope_rating,handicap_index,hole,par,stroke_index,gross,putts,fairway,penalties
        2026-12-03,Marsh Creek,,,,3,5,1,6,,hit,0
        2026-12-10,Pine Hollow,71.4,128,15.1,1,4,3,5,2,left,1
        2026-12-10,Pine Hollow,71.4,128,15.1,2,3,2,3,1,,0

        """)
        XCTAssertEqual(RoundExport.holeCount([later, earlier]), 3)
    }

    func testNoRoundsIsJustTheHeader() {
        XCTAssertEqual(RoundExport.csv([], timeZone: Self.utc), RoundExport.header + "\n")
        XCTAssertEqual(RoundExport.holeCount([round("Empty", day: 0)]), 0)
    }

    func testEveryRowHasTheHeadersColumnCount() {
        let columns = RoundExport.header.split(separator: ",").count
        for line in RoundExport.csv(DemoRounds.season(), timeZone: Self.utc).split(separator: "\n") {
            XCTAssertEqual(line.split(separator: ",", omittingEmptySubsequences: false).count, columns, String(line))
        }
        XCTAssertEqual(RoundExport.csv(DemoRounds.season()).split(separator: "\n").count, 1 + 137)
    }

    func testCourseNamesAreQuotedAndKeptAsText() {
        XCTAssertEqual(RoundExport.field("Pine Hollow"), "Pine Hollow")
        XCTAssertEqual(RoundExport.field("Pine Hollow, North"), "\"Pine Hollow, North\"")
        XCTAssertEqual(RoundExport.field("The \"Old\" Course"), "\"The \"\"Old\"\" Course\"")
        XCTAssertEqual(RoundExport.field("=SUM(A1)"), "'=SUM(A1)")
        XCTAssertEqual(RoundExport.field("@home, back nine"), "\"'@home, back nine\"")
        XCTAssertEqual(RoundExport.field(""), "")
    }

    func testAnUnnamedCourseUsesTheRoundsTitle() {
        var unnamed = round("  ", day: 0)
        unnamed.entries[1] = HoleEntry(gross: 4)
        XCTAssertTrue(RoundExport.csv([unnamed], timeZone: Self.utc).contains("2026-12-01,3-hole round,,,,1,4,3,4,,,0"))
    }
}
