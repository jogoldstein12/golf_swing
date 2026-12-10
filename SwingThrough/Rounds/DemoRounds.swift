// Dev-only rounds for ST_SCREEN=rounds|scorecard: three finished, rated rounds (enough to
// estimate an index) and one in progress. ST_SCREEN=game uses `season`, a longer log with
// putts, fairways both ways and penalties. Never written to the golfer's log.
import Foundation
import SwingKit

enum DemoRounds {
    static let inProgressID = UUID(uuidString: "5A1F0C2E-7B3D-4E8A-9C61-0D2B4F6A8E10") ?? UUID()

    private static var holes: [HoleSpec] {
        let card = [4, 5, 3, 4, 4, 3, 5, 4, 4, 4, 3, 5, 4, 4, 3, 4, 5, 4]
        let strokeIndexes = [7, 3, 15, 1, 11, 17, 5, 9, 13, 8, 16, 4, 2, 12, 18, 10, 6, 14]
        return card.indices.map { HoleSpec(number: $0 + 1, par: card[$0], strokeIndex: strokeIndexes[$0]) }
    }

    /// Seven finished rounds and one in progress, scores coming down over two months.
    /// Putts, fairways and penalties follow fixed patterns so the figures never change.
    static func season(now: Date = Date()) -> [SavedRound] {
        let holes = Self.holes
        let rounds: [(course: String, daysAgo: Double, over: [Int])] = [
            ("Pine Hollow", 2, [0, 1, 0, 1, -1, 0, 1, 0, 1, 1, 0]),
            ("Pine Hollow", 6, [1, 0, 0, 1, 1, 0, 1, 0, 1, 1, 0, 2, 1, 0, 0, 1, -1, 1]),
            ("Marsh Creek", 13, [1, 1, 0, 2, 0, 1, 0, 1, 1, 0, 1, 1, 2, 0, 1, 1, 0, 1]),
            ("Pine Hollow", 20, [0, 1, 1, 1, 2, 0, 1, 1, 0, 1, 0, 1, 1, 1, 0, 3, 1, 0]),
            ("Marsh Creek", 29, [1, 2, 0, 1, 1, 1, 0, 1, 2, 1, 1, 0, 1, 1, 1, 0, 2, 1]),
            ("Pine Hollow", 37, [2, 1, 1, 0, 1, 1, 2, 1, 0, 1, 1, 1, 3, 1, 0, 1, 1, 1]),
            ("Fox Run", 48, [1, 1, 2, 1, 1, 0, 1, 3, 1, 1, 0, 2, 1, 1, 1, 2, 0, 1]),
            ("Pine Hollow", 60, [2, 1, 1, 2, 1, 1, 1, 0, 2, 1, 1, 1, 2, 1, 1, 0, 2, 2]),
        ]
        return rounds.enumerated().map { r, spec in
            var round = SavedRound(date: now.addingTimeInterval(-spec.daysAgo * 86_400), courseName: spec.course,
                                   card: holes, courseRating: 71.4, slopeRating: 128, handicapIndex: 14.0 + Double(r) * 0.4)
            for (i, hole) in holes.enumerated() where i < spec.over.count {
                let over = spec.over[i]
                let putts: Int
                switch over {
                case ..<0: putts = 1
                case 0: putts = (i + r) % 3 == 0 ? 1 : 2
                case 1: putts = (i + 2 * r) % 9 == 0 ? 3 : 2
                default: putts = (i + r) % 2 == 0 ? 3 : 2
                }
                var fairway: FairwayResult?
                if hole.par > 3 {
                    switch (i + 2 * r) % 5 {
                    case 0: fairway = .left
                    case 3: fairway = r % 3 == 0 ? .right : .left
                    default: fairway = .hit
                    }
                }
                round.entries[hole.number] = HoleEntry(
                    gross: hole.par + over, putts: putts, fairway: fairway,
                    penalties: over >= 2 && (i + r) % 3 == 0 ? 1 : nil)
            }
            return round
        }
    }

    static func sample(now: Date = Date()) -> [SavedRound] {
        let holes = Self.holes

        func round(_ name: String, daysAgo: Double, over: [Int], rating: Double, slope: Int, index: Double) -> SavedRound {
            var round = SavedRound(date: now.addingTimeInterval(-daysAgo * 86_400), courseName: name, card: holes,
                                   courseRating: rating, slopeRating: slope, handicapIndex: index)
            for (i, hole) in holes.enumerated() where i < over.count {
                let gross = hole.par + over[i]
                round.entries[hole.number] = HoleEntry(
                    gross: gross, putts: over[i] > 1 ? 3 : 2,
                    fairway: hole.par > 3 ? (i % 3 == 0 ? .left : .hit) : nil)
            }
            return round
        }

        var current = round("Pine Hollow", daysAgo: 0, over: [1, 0, 1, 2, 0, 0], rating: 71.4, slope: 128, index: 15.1)
        current.id = inProgressID
        return [
            current,
            round("Pine Hollow", daysAgo: 6, over: [1, 1, 0, 2, 1, 0, 1, 1, 0, 1, 1, 2, 1, 0, 1, 1, 0, 1],
                  rating: 71.4, slope: 128, index: 15.4),
            round("Marsh Creek", daysAgo: 15, over: [1, 2, 1, 1, 0, 1, 1, 1, 2, 1, 0, 1, 2, 1, 1, 1, 1, 0],
                  rating: 70.2, slope: 121, index: 15.9),
            round("Pine Hollow", daysAgo: 27, over: [2, 1, 1, 1, 1, 0, 2, 1, 1, 0, 1, 1, 1, 2, 0, 1, 1, 1],
                  rating: 71.4, slope: 128, index: 16.3),
        ]
    }
}
