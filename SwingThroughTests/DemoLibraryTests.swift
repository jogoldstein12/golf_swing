import SwiftData
import XCTest
@testable import SwingThrough

final class DemoLibraryTests: XCTestCase {

    /// The seeded gallery is what the filter's UI test and screenshots rely on.
    @MainActor
    func testSeededGalleryHoldsSixSampleSwingsAcrossThreeClubs() throws {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let container = try XCTUnwrap(DemoLibrary.container(now: now))
        let records = try container.mainContext.fetch(FetchDescriptor<SwingRecord>())

        XCTAssertEqual(records.count, 6)
        XCTAssertTrue(records.allSatisfy(\.isSample), "nothing in the demo gallery reads a stored report")
        XCTAssertEqual(Set(records.map(\.id)).count, 6)
        XCTAssertEqual(records.map(\.date).max(), now)

        let items = records.map { GallerySwing(id: $0.id, date: $0.date, club: $0.club, score: $0.score) }
        XCTAssertEqual(SwingLibrary.clubs(items).map(\.club), ["7 Iron", "Driver", "Pitching Wedge"])
        XCTAssertEqual(SwingLibrary.summaryLine(items), "6 swings · best 86 · average 81")
        XCTAssertEqual(SwingLibrary.summaryLine(SwingLibrary.visible(items, club: "Driver", sort: .newest)),
                       "2 swings · best 84 · average 82")
    }
}
