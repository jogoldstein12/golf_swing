// A seeded gallery for the `ST_SCREEN=library` dev screen: six swings across three clubs,
// held in memory, so the gallery's filter and sort can be screenshot and UI-tested
// without touching the golfer's own swings. Every row is marked as a sample and opens
// the bundled sample swing; only the gallery rows differ.
import Foundation
import SwiftData
import SwingKit

enum DemoLibrary {
    struct Swing {
        var club: String
        /// 0–100, or negative for a swing that wasn't scored.
        var score: Int
        var daysAgo: Double
        var faceOn = false
    }

    static let swings: [Swing] = [
        Swing(club: "7 Iron", score: 86, daysAgo: 0),
        Swing(club: "Driver", score: 79, daysAgo: 1),
        Swing(club: "7 Iron", score: 81, daysAgo: 2),
        Swing(club: "Pitching Wedge", score: -1, daysAgo: 3, faceOn: true),
        Swing(club: "Driver", score: 84, daysAgo: 5),
        Swing(club: "7 Iron", score: 74, daysAgo: 9),
    ]

    /// An in-memory container holding the sample gallery, or nil if it can't be built.
    static func container(now: Date = Date()) -> ModelContainer? {
        let schema = Schema(versionedSchema: SwingThroughSchemaV3.self)
        let configuration = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)
        guard let container = try? ModelContainer(
            for: schema,
            migrationPlan: SwingThroughMigrationPlan.self,
            configurations: configuration
        ) else { return nil }
        let context = ModelContext(container)
        for swing in swings {
            context.insert(SwingRecord(
                id: UUID(), date: now.addingTimeInterval(-swing.daysAgo * 86_400),
                club: swing.club, score: swing.score,
                viewRaw: (swing.faceOn ? CaptureView.faceOn : CaptureView.downTheLine).rawValue,
                reportFileName: "", videoFileName: nil, isSample: true))
        }
        try? context.save()
        return container
    }
}
