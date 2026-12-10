// The golfer's rounds, held in memory and mirrored to one JSON file in Application
// Support (RoundArchive). Rounds are deliberately not in the SwiftData store: they need
// no migration, and a problem with this file can never take the swing library with it.
import Foundation
import Observation
import SwingKit

@Observable
@MainActor
final class RoundStore {
    private(set) var rounds: [SavedRound]
    /// A rounds file was there but couldn't be read. It has been set aside, not replaced.
    private(set) var foundUnreadableFile = false
    /// The last write failed; what's on screen is newer than what's on disk.
    private(set) var saveFailed = false
    private let url: URL?

    nonisolated static var defaultURL: URL {
        URL.applicationSupportDirectory
            .appendingPathComponent("Rounds", isDirectory: true)
            .appendingPathComponent("rounds.json")
    }

    init(url: URL) {
        self.url = url
        let loaded = RoundArchive.load(from: url)
        rounds = loaded.rounds
        foundUnreadableFile = loaded.unreadable
    }

    /// Dev/screenshot hook: an in-memory log that never touches disk.
    init(preview rounds: [SavedRound]) {
        url = nil
        self.rounds = rounds
    }

    var recentFirst: [SavedRound] { RoundLog.recentFirst(rounds) }

    func round(_ id: UUID) -> SavedRound? { rounds.first { $0.id == id } }

    func add(_ round: SavedRound) {
        rounds.append(round)
        persist()
    }

    func update(_ id: UUID, _ change: (inout SavedRound) -> Void) {
        guard let i = rounds.firstIndex(where: { $0.id == id }) else { return }
        var round = rounds[i]
        change(&round)
        guard round != rounds[i] else { return }
        rounds[i] = round
        persist()
    }

    func delete(_ id: UUID) {
        rounds.removeAll { $0.id == id }
        persist()
    }

    private func persist() {
        guard let url else { return }
        do {
            try RoundArchive.save(rounds, to: url)
            saveFailed = false
        } catch {
            saveFailed = true
        }
    }
}
