// Key frames: the swing's checkpoints as stills, each with the measurements that were
// taken there. Pure content — which frames, at what times, with which readings — so the
// rule that a withheld measurement never appears is unit-tested.
import Foundation
import SwingKit

struct KeyFrameContent: Equatable {
    struct Reading: Equatable {
        var label: String
        var value: String
        var tone: ReadingTone
    }

    struct Frame: Equatable, Identifiable {
        var position: SwingPosition
        /// "P4"
        var shortName: String
        /// "Top"
        var title: String
        /// Seconds into the video.
        var time: Double
        /// "2.91s"
        var timeText: String
        var readings: [Reading]

        var id: Int { position.rawValue }
        var accessibilityLabel: String {
            let numbers = readings.map { "\($0.label) \($0.value)" }
            return ([title + " at " + timeText] + numbers).joined(separator: ", ")
        }
    }

    enum Selection: Equatable {
        /// Address, Top, Impact, Finish.
        case headline
        /// Every detected checkpoint, P1–P10.
        case all
    }

    var club: String
    var viewText: String
    var dateText: String
    var frames: [Frame]
    /// How many checkpoints the report detected in total, whichever selection is shown.
    var detectedCount: Int

    static let maxReadingsPerFrame = 2

    static func make(report: SwingReport, dateText: String, selection: Selection) -> KeyFrameContent {
        let wanted: [SwingPosition] = selection == .headline ? SwingPosition.headline : SwingPosition.allCases
        let detected = report.checkpoints.filter { $0.time.isFinite && $0.time >= 0 }
        let frames = wanted.compactMap { position -> Frame? in
            guard let mark = detected.first(where: { $0.position == position }) else { return nil }
            return Frame(position: position, shortName: position.shortName, title: position.name,
                         time: mark.time, timeText: String(format: "%.2fs", mark.time),
                         readings: readings(at: position, in: report))
        }
        return KeyFrameContent(
            club: report.club, viewText: report.view == .faceOn ? "Face on" : "Down the line",
            dateText: dateText, frames: frames,
            detectedCount: Set(detected.map(\.position)).count)
    }

    /// The order to decode stills in: the four headline frames first, because they are
    /// what the sheet opens on, then the rest in swing order.
    static func decodeOrder(_ frames: [Frame]) -> [Frame] {
        let headline = Set(SwingPosition.headline)
        return frames.filter { headline.contains($0.position) } + frames.filter { !headline.contains($0.position) }
    }

    /// The measurements best seen at a checkpoint. Out-of-range readings lead, so the
    /// frame shows what to look at; a withheld measurement is left out entirely. Tempo is
    /// a ratio of two intervals, not something visible in a still, so it never appears.
    static func readings(at position: SwingPosition, in report: SwingReport) -> [Reading] {
        let candidates = report.metrics.filter { metric in
            guard let id = metric.metricID, id != .tempoRatio,
                  SwingKnowledge.knowledge(id)?.checkpoint == position else { return false }
            return metric.verdict != .notJudged
        }
        func rank(_ tone: ReadingTone) -> Int {
            switch tone {
            case .fault: 0
            case .edge: 1
            case .good: 2
            case .muted: 3
            }
        }
        return candidates
            .map { Reading(label: $0.label, value: MetricFormat.value($0), tone: MetricDetailContent.status(for: $0).tone) }
            .enumerated()
            .sorted { a, b in
                rank(a.element.tone) != rank(b.element.tone) ? rank(a.element.tone) < rank(b.element.tone) : a.offset < b.offset
            }
            .prefix(maxReadingsPerFrame)
            .map(\.element)
    }
}

/// Grid arithmetic for the contact sheet image, kept apart from SwiftUI so the exported
/// image's size is predictable.
enum ContactSheetLayout {
    static let width: Double = 360
    static let padding: Double = 22
    static let spacing: Double = 12
    static let columns = 2
    static let headerHeight: Double = 74
    static let footerHeight: Double = 40
    /// Caption block under each still: name line plus up to two readings, each of which
    /// may wrap to a second line.
    static let captionHeight: Double = 80
    /// Space between a still and its caption.
    static let captionGap: Double = 8

    static var cellWidth: Double { (width - 2 * padding - Double(columns - 1) * spacing) / Double(columns) }

    static func rows(for count: Int) -> Int { (max(0, count) + columns - 1) / columns }

    /// Still height for a video of the given aspect (width / height), clamped so a very
    /// tall or very wide clip can't produce an unusable sheet.
    static func stillHeight(aspect: Double) -> Double {
        let safe = aspect.isFinite && aspect > 0 ? min(1.9, max(0.5, aspect)) : 0.5625
        return (cellWidth / safe).rounded()
    }

    /// One cell: the still, the gap, the caption.
    static func cellHeight(aspect: Double) -> Double {
        stillHeight(aspect: aspect) + captionGap + captionHeight
    }

    static func height(count: Int, aspect: Double) -> Double {
        let rows = Double(rows(for: count))
        guard rows > 0 else { return headerHeight + footerHeight + 2 * padding }
        return 2 * padding + headerHeight + rows * cellHeight(aspect: aspect)
            + (rows - 1) * spacing + footerHeight
    }
}
