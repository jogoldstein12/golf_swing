import Foundation
import XCTest
@testable import SwingAgent
import SwingKit

enum Sample {
    static func metric(_ id: MetricID, _ value: Double, provenance: MeasurementProvenance = .measured,
                       warnings: [String] = []) -> MetricValue {
        let def = MetricCatalog.definition(id)!
        return MetricValue(
            def, value: value,
            quality: MeasurementQuality(confidence: 0.9, coverage: 1, provenance: provenance, warnings: warnings),
            error: provenance == .measured
                ? def.tolerance.map { MeasurementError(plusMinus: $0, basis: .validationTolerance) } : nil)
    }

    static let inOrder: [KinematicSequence.Peak] = [
        .init(segment: .pelvis, time: 0.05, peakDegPerSec: 500),
        .init(segment: .torso, time: 0.09, peakDegPerSec: 750),
        .init(segment: .leadArm, time: 0.12, peakDegPerSec: 1400),
        .init(segment: .club, time: 0.15, peakDegPerSec: 2400),
    ]

    static let armsEarly: [KinematicSequence.Peak] = [
        .init(segment: .pelvis, time: 0.05, peakDegPerSec: 500),
        .init(segment: .leadArm, time: 0.08, peakDegPerSec: 900),
        .init(segment: .torso, time: 0.10, peakDegPerSec: 700),
        .init(segment: .club, time: 0.14, peakDegPerSec: 2200),
    ]

    /// A steep, short-turn swing with X-factor withheld.
    static func report(club: String = "7 Iron", plane: Double = 5.0, shoulderTurn: Double = 70,
                       peaks: [KinematicSequence.Peak] = inOrder, scoreAvailable: Bool = true) -> SwingReport {
        SwingReport(
            club: club, view: .downTheLine, duration: 3.2, frameRate: 60, frames: [],
            checkpoints: [CheckpointMark(position: .p1, time: 1.0, frameIndex: 60),
                          CheckpointMark(position: .p4, time: 1.9, frameIndex: 114),
                          CheckpointMark(position: .p7, time: 2.2, frameIndex: 132)],
            plane: PlaneAnalysis(basePlaneAngle: 58, deviationByPosition: [.p5: plane],
                                 stateByPosition: [.p5: plane > 1.5 ? .over : .on], basis: .shaftDetected),
            sequence: KinematicSequence(peaks: peaks),
            pelvisDOF: [.p4: SixDOF(turn: 44), .p7: SixDOF(sway: 0.5, thrust: 0.4)],
            chestDOF: [.p4: SixDOF(turn: shoulderTurn), .p7: SixDOF(bend: 1)],
            metrics: [
                metric(.swingPlaneP5, plane),
                metric(.tempoRatio, 3.0),
                metric(.shoulderTurnP4, shoulderTurn),
                metric(.hipTurnP4, 44),
                metric(.xFactorP5, 95, provenance: .unavailable, warnings: ["Separation couldn't be trusted on this clip."]),
            ],
            markers: [],
            score: SwingScore(total: 71, components: [
                .init(label: "Sequence", score: 1, weight: 0.25),
                .init(label: "Plane", score: 0.4, weight: 0.25, metricIDs: [.swingPlaneP5]),
                .init(label: "Posture", score: 0.9, weight: 0.2),
                .init(label: "Tempo", score: 1, weight: 0.15, metricIDs: [.tempoRatio]),
                .init(label: "Turn / 6DOF", score: 0.6, weight: 0.15, metricIDs: [.shoulderTurnP4, .hipTurnP4]),
            ], availability: scoreAvailable ? .available : .insufficientData),
            handedness: .right)
    }

    static func write(_ report: SwingReport, in directory: URL, name: String = "report.json") throws -> String {
        let url = directory.appendingPathComponent(name)
        try JSONEncoder().encode(report).write(to: url)
        return url.path
    }
}

class AgentTestCase: XCTestCase {
    var directory: URL!

    override func setUpWithError() throws {
        directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("swing-agent-tests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: directory)
    }

    func tool(_ name: String, analyze: AgentToolbox.Analyze? = nil) throws -> AgentTool {
        try XCTUnwrap(AgentToolbox.tools(analyze: analyze).first { $0.name == name }, name)
    }

    func call(_ name: String, _ arguments: JSONValue, analyze: AgentToolbox.Analyze? = nil) async throws -> JSONValue {
        try await tool(name, analyze: analyze).handler(arguments)
    }

    func assertToolError(_ name: String, _ arguments: JSONValue, contains text: String,
                         analyze: AgentToolbox.Analyze? = nil,
                         file: StaticString = #filePath, line: UInt = #line) async {
        do {
            _ = try await call(name, arguments, analyze: analyze)
            XCTFail("expected \(name) to fail", file: file, line: line)
        } catch let error as ToolError {
            XCTAssertTrue(error.message.contains(text), error.message, file: file, line: line)
        } catch {
            XCTFail("expected a ToolError, got \(error)", file: file, line: line)
        }
    }
}
