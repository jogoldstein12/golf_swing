// The state ST_SCREEN=compare opens in, which the UI test asserts on.
import XCTest
import SwingKit
@testable import SwingThrough

final class ComparePreviewTests: XCTestCase {

    func testPreviewComparesTheBundledSwingWithItsEarliestVariant() throws {
        let demo = try XCTUnwrap(DemoData.load(), "bundled sample missing from the test host")
        let earliest = try XCTUnwrap(DemoData.progressHistory().first)
        let content = ThenAndNowContent.make(now: demo.report, then: earliest, nowDate: "now", thenDate: "then")

        XCTAssertEqual(content.pairs.map(\.shortName), ["P1", "P4", "P7", "P10"])
        XCTAssertEqual(content.thenScore, "71")
        XCTAssertEqual(content.nowScore, "86")
        XCTAssertEqual(content.scoreChange, "+15")
        XCTAssertEqual(content.summary, "1 better · 8 no real change")
        XCTAssertEqual(content.changes.first?.label, "Tempo")
        XCTAssertEqual(content.changes.first?.note, "Now in range.")

        // The plane reads 3.2 degrees closer to its range, which is inside what two
        // ±2.5 degree measurements can tell apart.
        let plane = try XCTUnwrap(content.changes.first { $0.label == "Swing Plane" })
        XCTAssertEqual(plane.verdict, .same)
        XCTAssertEqual(plane.thenValue, "+7.4°")
        XCTAssertEqual(plane.nowValue, "+4.2°")
        XCTAssertTrue(plane.note.hasPrefix("Smaller than the ±3.5°"), plane.note)
        XCTAssertTrue(content.notCompared.isEmpty)
    }
}
