import XCTest
import SwingKit
@testable import SwingThrough

final class KeyFrameContentTests: XCTestCase {

    private func report(_ metrics: [MetricValue], checkpoints: [(SwingPosition, Double)]) -> SwingReport {
        var report = MetricDetailTests.report(metrics)
        report.checkpoints = checkpoints.enumerated().map {
            CheckpointMark(position: $0.element.0, time: $0.element.1, frameIndex: $0.offset)
        }
        return report
    }

    private let allTen: [(SwingPosition, Double)] = SwingPosition.allCases.map { ($0, 1.0 + Double($0.rawValue) * 0.31) }

    func testHeadlineSelectionIsTheFourNamedCheckpoints() {
        let content = KeyFrameContent.make(report: report([], checkpoints: allTen), dateText: "9 June 2026",
                                           selection: .headline)
        XCTAssertEqual(content.frames.map(\.shortName), ["P1", "P4", "P7", "P10"])
        XCTAssertEqual(content.frames.map(\.title), ["Address", "Top", "Impact", "Finish"])
        XCTAssertEqual(content.frames[1].timeText, "2.24s")
        XCTAssertEqual(content.detectedCount, 10)
        XCTAssertEqual(content.viewText, "Down the line")
    }

    func testAllSelectionKeepsCardOrderAndSkipsMissingCheckpoints() {
        let some: [(SwingPosition, Double)] = [(.p7, 3.4), (.p1, 1.2), (.p4, 2.9)]
        let content = KeyFrameContent.make(report: report([], checkpoints: some), dateText: "", selection: .all)
        XCTAssertEqual(content.frames.map(\.position), [.p1, .p4, .p7])
        XCTAssertEqual(content.detectedCount, 3)
        let headline = KeyFrameContent.make(report: report([], checkpoints: some), dateText: "", selection: .headline)
        XCTAssertEqual(headline.frames.map(\.position), [.p1, .p4, .p7], "no Finish frame when P10 wasn't detected")
    }

    func testHeadlineFramesAreDecodedFirst() {
        let all = KeyFrameContent.make(report: report([], checkpoints: allTen), dateText: "", selection: .all).frames
        XCTAssertEqual(KeyFrameContent.decodeOrder(all).map(\.shortName),
                       ["P1", "P4", "P7", "P10", "P2", "P3", "P5", "P6", "P8", "P9"])
        XCTAssertTrue(KeyFrameContent.decodeOrder([]).isEmpty)
    }

    func testACheckpointWithAnUnusableTimeIsDropped() {
        let content = KeyFrameContent.make(
            report: report([], checkpoints: [(.p1, 1.2), (.p4, .nan), (.p7, -1)]), dateText: "", selection: .all)
        XCTAssertEqual(content.frames.map(\.position), [.p1])
        XCTAssertEqual(content.detectedCount, 1)
    }

    func testReadingsSitOnTheCheckpointTheyWereTakenAt() {
        let metrics = [
            MetricDetailTests.metric(.spineAngleP1, 34),
            MetricDetailTests.metric(.shoulderTurnP4, 92),
            MetricDetailTests.metric(.swingPlaneP5, 4.2),
            MetricDetailTests.metric(.pelvisThrustP7, 2.0),
        ]
        let content = KeyFrameContent.make(report: report(metrics, checkpoints: allTen), dateText: "", selection: .all)
        func readings(_ p: SwingPosition) -> [KeyFrameContent.Reading] {
            content.frames.first { $0.position == p }?.readings ?? []
        }
        XCTAssertEqual(readings(.p1), [.init(label: "Spine Angle", value: "34°", tone: .good)])
        XCTAssertEqual(readings(.p4), [.init(label: "Shoulder Turn", value: "92°", tone: .good)])
        XCTAssertEqual(readings(.p5), [.init(label: "Swing Plane", value: "+4.2°", tone: .fault)])
        XCTAssertEqual(readings(.p7).map(\.tone), [.fault])
        XCTAssertTrue(readings(.p10).isEmpty)
    }

    func testFaultsLeadAndAFrameCarriesAtMostTwoReadings() {
        // Three measurements live at P4; hip turn is the fault and must lead.
        let metrics = [
            MetricDetailTests.metric(.shoulderTurnP4, 92),
            MetricDetailTests.metric(.hipTurnP4, 12),
            MetricDetailTests.metric(.tempoRatio, 3.0),
        ]
        let readings = KeyFrameContent.readings(at: .p4, in: report(metrics, checkpoints: allTen))
        XCTAssertEqual(readings.map(\.label), ["Hip Turn", "Shoulder Turn"])
        XCTAssertFalse(readings.contains { $0.label == "Tempo" }, "tempo isn't visible in a still")
        XCTAssertLessThanOrEqual(readings.count, KeyFrameContent.maxReadingsPerFrame)
    }

    func testAWithheldMeasurementNeverAppearsOnAFrame() {
        let withheld = MetricDetailTests.metric(.shoulderTurnP4, 4.2, provenance: .unavailable)
        XCTAssertTrue(KeyFrameContent.readings(at: .p4, in: report([withheld], checkpoints: allTen)).isEmpty)
    }

    func testFrameAccessibilityLabelReadsTheNumbers() {
        let content = KeyFrameContent.make(
            report: report([MetricDetailTests.metric(.spineAngleP1, 34)], checkpoints: allTen), dateText: "",
            selection: .headline)
        XCTAssertEqual(content.frames[0].accessibilityLabel, "Address at 1.31s, Spine Angle 34°")
    }

    func testContactSheetLayout() {
        XCTAssertEqual(ContactSheetLayout.cellWidth, 152)
        XCTAssertEqual(ContactSheetLayout.rows(for: 4), 2)
        XCTAssertEqual(ContactSheetLayout.rows(for: 9), 5)
        XCTAssertEqual(ContactSheetLayout.rows(for: 0), 0)
        // A 9:16 portrait clip: stills are 152 × 270.
        XCTAssertEqual(ContactSheetLayout.stillHeight(aspect: 9.0 / 16.0), 270)
        // 2 rows: 44 + 74 + 2 × (270 + 62) + 12 + 40
        XCTAssertEqual(ContactSheetLayout.cellHeight(aspect: 9.0 / 16.0), 340, "still, gap and caption")
        XCTAssertEqual(ContactSheetLayout.height(count: 4, aspect: 9.0 / 16.0), 850)
        // Degenerate aspects are clamped rather than producing a sliver or a tower.
        XCTAssertEqual(ContactSheetLayout.stillHeight(aspect: 0), 270)
        XCTAssertEqual(ContactSheetLayout.stillHeight(aspect: 10), 80)
        XCTAssertEqual(ContactSheetLayout.height(count: 0, aspect: 1), 158)
    }
}
