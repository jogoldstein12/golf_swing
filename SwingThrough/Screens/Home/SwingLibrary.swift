// The gallery's filter and sort, as pure functions over what a row shows. The home
// screen maps its records to GallerySwings, asks here which to show and in what order,
// and what to say about them.
import Foundation

struct GallerySwing: Equatable, Identifiable {
    var id: UUID
    var date: Date
    var club: String
    /// 0–100, or negative when the swing wasn't scored.
    var score: Int

    var isScored: Bool { score >= 0 }
}

enum LibrarySort: String, CaseIterable, Equatable {
    case newest, best

    var label: String {
        switch self {
        case .newest: "Newest"
        case .best: "Best score"
        }
    }

    var next: LibrarySort { self == .newest ? .best : .newest }
}

enum SwingLibrary {
    struct ClubOption: Equatable, Identifiable {
        var club: String
        var count: Int
        var id: String { club }
    }

    /// Clubs in the gallery, most recently used first, with how many swings each has.
    static func clubs(_ items: [GallerySwing]) -> [ClubOption] {
        var order: [String] = []
        var counts: [String: Int] = [:]
        for item in items.sorted(by: { $0.date > $1.date }) {
            if counts[item.club] == nil { order.append(item.club) }
            counts[item.club, default: 0] += 1
        }
        return order.map { ClubOption(club: $0, count: counts[$0] ?? 0) }
    }

    /// A filter is only offered when it would do something.
    static func offersClubFilter(_ items: [GallerySwing]) -> Bool { clubs(items).count > 1 }
    static func offersSort(_ items: [GallerySwing]) -> Bool { items.filter(\.isScored).count > 2 }

    /// The club to filter by, or nil for all. A club with no swings left (deleted, or
    /// corrected to another club) falls back to all rather than showing an empty list.
    static func resolvedClub(_ club: String?, in items: [GallerySwing]) -> String? {
        guard let club, items.contains(where: { $0.club == club }) else { return nil }
        return club
    }

    /// The swings to show, in order. "Best score" puts unscored swings last; ties and
    /// "Newest" go by date.
    static func visible(_ items: [GallerySwing], club: String?, sort: LibrarySort) -> [GallerySwing] {
        let club = resolvedClub(club, in: items)
        let shown = items.filter { club == nil || $0.club == club }
        switch sort {
        case .newest:
            return shown.sorted { $0.date > $1.date }
        case .best:
            return shown.sorted { a, b in
                if a.isScored != b.isScored { return a.isScored }
                if a.isScored, a.score != b.score { return a.score > b.score }
                return a.date > b.date
            }
        }
    }

    /// "6 swings · best 88 · average 81". Unscored swings count as swings but not toward
    /// the scores; with none scored the line is just the count.
    static func summaryLine(_ items: [GallerySwing]) -> String {
        let count = "\(items.count) \(items.count == 1 ? "swing" : "swings")"
        let scores = items.filter(\.isScored).map(\.score)
        guard let best = scores.max() else { return count }
        guard scores.count > 1 else { return "\(count) · scored \(best)" }
        let average = Int((Double(scores.reduce(0, +)) / Double(scores.count)).rounded())
        return "\(count) · best \(best) · average \(average)"
    }
}
