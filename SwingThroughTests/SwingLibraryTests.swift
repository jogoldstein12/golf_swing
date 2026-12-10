import XCTest
@testable import SwingThrough

final class SwingLibraryTests: XCTestCase {

    private func item(_ club: String, _ score: Int, daysAgo: Double) -> GallerySwing {
        GallerySwing(id: UUID(), date: Date(timeIntervalSince1970: 1_800_000_000 - daysAgo * 86_400),
                    club: club, score: score)
    }

    private var items: [GallerySwing] {
        [item("7 Iron", 86, daysAgo: 0), item("Driver", 79, daysAgo: 1), item("7 Iron", 81, daysAgo: 2),
         item("Pitching Wedge", -1, daysAgo: 3), item("Driver", 84, daysAgo: 5), item("7 Iron", 74, daysAgo: 9)]
    }

    func testClubsAreOrderedByMostRecentUseWithCounts() {
        XCTAssertEqual(SwingLibrary.clubs(items).map(\.club), ["7 Iron", "Driver", "Pitching Wedge"])
        XCTAssertEqual(SwingLibrary.clubs(items).map(\.count), [3, 2, 1])
        XCTAssertTrue(SwingLibrary.clubs([]).isEmpty)
    }

    func testFilterAndSortAreOnlyOfferedWhenTheyDoSomething() {
        XCTAssertTrue(SwingLibrary.offersClubFilter(items))
        XCTAssertFalse(SwingLibrary.offersClubFilter([item("7 Iron", 80, daysAgo: 0), item("7 Iron", 70, daysAgo: 1)]))
        XCTAssertTrue(SwingLibrary.offersSort(items))
        XCTAssertFalse(SwingLibrary.offersSort([item("7 Iron", 80, daysAgo: 0), item("Driver", 70, daysAgo: 1),
                                                item("Driver", -1, daysAgo: 2)]))
    }

    func testFilterByClub() {
        let drivers = SwingLibrary.visible(items, club: "Driver", sort: .newest)
        XCTAssertEqual(drivers.map(\.score), [79, 84])
        XCTAssertEqual(SwingLibrary.visible(items, club: nil, sort: .newest).count, 6)
    }

    func testAClubWithNoSwingsLeftFallsBackToAll() {
        XCTAssertNil(SwingLibrary.resolvedClub("5 Wood", in: items))
        XCTAssertEqual(SwingLibrary.resolvedClub("Driver", in: items), "Driver")
        XCTAssertEqual(SwingLibrary.visible(items, club: "5 Wood", sort: .newest).count, 6,
                       "a stale filter never shows an empty gallery")
    }

    func testBestScoreSortPutsUnscoredLastAndBreaksTiesByDate() {
        var tied = items
        tied.append(item("Driver", 84, daysAgo: 20))
        let sorted = SwingLibrary.visible(tied, club: nil, sort: .best)
        XCTAssertEqual(sorted.map(\.score), [86, 84, 84, 81, 79, 74, -1])
        XCTAssertGreaterThan(sorted[1].date, sorted[2].date, "the newer of two equal scores leads")
    }

    func testNewestSortIsByDate() {
        let shuffled = Array(items.reversed())
        XCTAssertEqual(SwingLibrary.visible(shuffled, club: nil, sort: .newest).map(\.score), [86, 79, 81, -1, 84, 74])
        XCTAssertEqual(LibrarySort.newest.next, .best)
        XCTAssertEqual(LibrarySort.best.next, .newest)
    }

    func testSummaryLine() {
        XCTAssertEqual(SwingLibrary.summaryLine(items), "6 swings · best 86 · average 81")
        XCTAssertEqual(SwingLibrary.summaryLine(SwingLibrary.visible(items, club: "Driver", sort: .newest)),
                       "2 swings · best 84 · average 82")
        XCTAssertEqual(SwingLibrary.summaryLine([item("7 Iron", 80, daysAgo: 0)]), "1 swing · scored 80")
        XCTAssertEqual(SwingLibrary.summaryLine([item("7 Iron", -1, daysAgo: 0)]), "1 swing")
        XCTAssertEqual(SwingLibrary.summaryLine([]), "0 swings")
    }
}
