// Pro reference ranges — "where do tour players land on this metric?", measured by OUR
// pipeline on pro swings, so a user's number and the reference are the same quantity
// with the same biases (e.g. the X-factor yaw compression in VALIDATION.md). A range
// copied from another system would be compared against numbers it never measured.
//
// A reference set is built offline by `swingctl reference` from `swingctl analyze`
// reports of pro footage we have the right to use, and shipped as JSON. Nothing is
// bundled until that footage exists: with no set loaded, no pro comparison is shown.
import Foundation

/// Whose tour swings a range describes. `all` pools every swing (including ones whose
/// cohort wasn't recorded).
public enum ReferenceCohort: String, Codable, CaseIterable, Sendable {
    case men, women, all
}

/// One metric's spread across the reference swings of one view and cohort.
public struct ReferenceRange: Codable, Sendable, Equatable {
    public var metric: MetricID
    public var view: CaptureView
    public var cohort: ReferenceCohort
    /// Full observed range.
    public var min: Double
    public var max: Double
    /// The typical zone: 25th–75th percentile.
    public var typicalLow: Double
    public var typicalHigh: Double
    public var median: Double
    public var swingCount: Int

    public init(metric: MetricID, view: CaptureView, cohort: ReferenceCohort,
                min: Double, max: Double, typicalLow: Double, typicalHigh: Double,
                median: Double, swingCount: Int) {
        self.metric = metric; self.view = view; self.cohort = cohort
        self.min = min; self.max = max
        self.typicalLow = typicalLow; self.typicalHigh = typicalHigh
        self.median = median; self.swingCount = swingCount
    }

    public var fullRange: ClosedRange<Double> { min...Swift.max(min, max) }
    public var typicalZone: ClosedRange<Double> { typicalLow...Swift.max(typicalLow, typicalHigh) }
}

/// A resolved lookup: the range to show, and whether it had to fall back to the pooled
/// cohort because the requested one had too few swings.
public struct ReferenceLookup: Sendable, Equatable {
    public var range: ReferenceRange
    public var requestedCohort: ReferenceCohort
    public var isPooledFallback: Bool { range.cohort != requestedCohort }
    public init(range: ReferenceRange, requestedCohort: ReferenceCohort) {
        self.range = range; self.requestedCohort = requestedCohort
    }
}

public struct ProReferenceSet: Codable, Sendable, Equatable {
    public static let currentFormat = 1

    public var format: Int
    /// What footage the ranges come from (and its licensing/consent basis).
    public var source: String
    public var generated: Date
    /// Ranges with fewer swings than this were left out when the set was built.
    public var minimumSwings: Int
    public var ranges: [ReferenceRange]

    public init(format: Int = ProReferenceSet.currentFormat, source: String, generated: Date,
                minimumSwings: Int, ranges: [ReferenceRange]) {
        self.format = format; self.source = source; self.generated = generated
        self.minimumSwings = minimumSwings; self.ranges = ranges
    }

    /// The reference range for a metric seen from `view`. A cohort without its own range
    /// falls back to the pooled (`all`) range, flagged as such. A fused report has no
    /// reference of its own; it reads each metric from the view that measured it.
    public func range(for metric: MetricID, view: CaptureView,
                      cohort: ReferenceCohort = .all) -> ReferenceLookup? {
        let view = Self.referenceView(for: metric, reportView: view)
        func find(_ c: ReferenceCohort) -> ReferenceRange? {
            ranges.first { $0.metric == metric && $0.view == view && $0.cohort == c }
        }
        if let exact = find(cohort) { return ReferenceLookup(range: exact, requestedCohort: cohort) }
        if cohort != .all, let pooled = find(.all) {
            return ReferenceLookup(range: pooled, requestedCohort: cohort)
        }
        return nil
    }

    /// The single capture view a metric's reference is keyed under. Fused reports merge
    /// a face-on pass (sway) into a down-the-line pass (everything else).
    public static func referenceView(for metric: MetricID, reportView: CaptureView) -> CaptureView {
        guard reportView == .fused else { return reportView }
        return metric == .pelvisSwayMax ? .faceOn : .downTheLine
    }

    // MARK: - JSON

    public static func decode(_ data: Data) throws -> ProReferenceSet {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let set = try decoder.decode(ProReferenceSet.self, from: data)
        guard set.format <= currentFormat else {
            throw DecodingError.dataCorrupted(.init(
                codingPath: [], debugDescription: "pro reference format \(set.format) is newer than this build reads (\(currentFormat))"))
        }
        return set
    }

    public static func load(from url: URL) throws -> ProReferenceSet {
        try decode(Data(contentsOf: url))
    }

    public func encoded() throws -> Data {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try encoder.encode(self)
    }
}

// MARK: - Building a reference set

/// One analyzed pro swing and whose tour it belongs to (`.all` = not recorded).
public struct ProReferenceSample: Sendable {
    public var report: SwingReport
    public var cohort: ReferenceCohort
    public init(report: SwingReport, cohort: ReferenceCohort) {
        self.report = report; self.cohort = cohort
    }
}

public enum ProReferenceBuilder {
    /// A range from fewer swings than this is too thin to call "where pros land."
    public static let defaultMinimumSwings = 10

    /// Builds ranges per (metric, view, cohort). Only clean evidence counts: the report's
    /// score must be available (its read passed the confidence gates) and each metric
    /// must be `.measured` and finite — an estimate or a withheld value never shapes a
    /// reference. Every sample also feeds the pooled `all` cohort.
    public static func build(samples: [ProReferenceSample], source: String,
                             minimumSwings: Int = defaultMinimumSwings,
                             generated: Date = Date()) -> ProReferenceSet {
        struct Key: Hashable { var metric: MetricID; var view: CaptureView; var cohort: ReferenceCohort }
        var values: [Key: [Double]] = [:]

        for sample in samples where sample.report.score.isAvailable {
            for metric in sample.report.metrics {
                guard let id = metric.metricID,
                      (metric.quality?.provenance ?? .measured) == .measured,
                      metric.value.isFinite else { continue }
                let view = ProReferenceSet.referenceView(for: id, reportView: sample.report.view)
                var cohorts: Set<ReferenceCohort> = [.all]
                cohorts.insert(sample.cohort)
                for cohort in cohorts {
                    values[Key(metric: id, view: view, cohort: cohort), default: []].append(metric.value)
                }
            }
        }

        let floor = max(1, minimumSwings)
        let ranges = values.compactMap { key, xs -> ReferenceRange? in
            guard xs.count >= floor else { return nil }
            let sorted = xs.sorted()
            return ReferenceRange(
                metric: key.metric, view: key.view, cohort: key.cohort,
                min: sorted[0], max: sorted[sorted.count - 1],
                typicalLow: percentile(sorted, 0.25), typicalHigh: percentile(sorted, 0.75),
                median: percentile(sorted, 0.5), swingCount: sorted.count)
        }.sorted {
            ($0.metric, $0.view.rawValue, $0.cohort.rawValue) < ($1.metric, $1.view.rawValue, $1.cohort.rawValue)
        }
        return ProReferenceSet(source: source, generated: generated,
                               minimumSwings: floor, ranges: ranges)
    }

    /// Linear-interpolated percentile of an ascending, non-empty array (p in 0…1).
    static func percentile(_ sorted: [Double], _ p: Double) -> Double {
        precondition(!sorted.isEmpty)
        let position = Double(sorted.count - 1) * min(1, max(0, p))
        let lower = Int(position.rounded(.down))
        let upper = min(sorted.count - 1, lower + 1)
        let fraction = position - Double(lower)
        return sorted[lower] + (sorted[upper] - sorted[lower]) * fraction
    }

    /// Parses a `swingctl reference` manifest: one `<cohort> <report.json>` per line
    /// (whitespace-separated; `#` starts a comment). Throws on an unknown cohort so a
    /// typo can't silently drop swings from a gendered range.
    public static func parseManifest(_ text: String) throws -> [(cohort: ReferenceCohort, path: String)] {
        var out: [(ReferenceCohort, String)] = []
        for (index, raw) in text.split(separator: "\n", omittingEmptySubsequences: false).enumerated() {
            let line = raw.split(separator: "#", maxSplits: 1, omittingEmptySubsequences: false)
                .first.map(String.init)?.trimmingCharacters(in: .whitespaces) ?? ""
            guard !line.isEmpty else { continue }
            let parts = line.split(maxSplits: 1, whereSeparator: { $0 == " " || $0 == "\t" })
            guard parts.count == 2,
                  let cohort = ReferenceCohort(rawValue: String(parts[0]).lowercased()) else {
                throw ManifestError(line: index + 1, text: line)
            }
            out.append((cohort, String(parts[1]).trimmingCharacters(in: .whitespaces)))
        }
        return out
    }

    public struct ManifestError: Error, CustomStringConvertible {
        public var line: Int
        public var text: String
        public var description: String {
            "manifest line \(line): expected \"<men|women|all> <report.json>\", got \"\(text)\""
        }
    }
}
