// swingctl reference — builds a pro reference set (ProReferenceSet JSON) from reports that
// `swingctl analyze --json` produced on pro swings. The ranges are only as good as the
// footage: use clips you have the right to use, and say so in --source.
//
//   swingctl reference <manifest> --source "<footage + usage rights>"
//                      [--min-swings n] [--out pro_reference.json]
//
// The manifest lists one swing per line, `<men|women|all> <report.json>`; relative report
// paths resolve against the manifest's folder and `#` starts a comment.
import Foundation
import SwingKit

private let referenceUsage = "usage: swingctl reference <manifest> --source \"<footage + usage rights>\" [--min-swings n] [--out pro_reference.json]"

func runReference(_ args: [String]) -> Never {
    guard let manifestPath = args.first, !manifestPath.hasPrefix("--") else { die(referenceUsage) }
    func value(_ name: String) -> String? {
        guard let i = args.firstIndex(of: name), i + 1 < args.count else { return nil }
        return args[i + 1]
    }
    guard let source = value("--source")?.trimmingCharacters(in: .whitespaces), !source.isEmpty else {
        die("--source is required: describe the footage and the right to use it\n" + referenceUsage)
    }
    var minimumSwings = ProReferenceBuilder.defaultMinimumSwings
    if let raw = value("--min-swings") {
        guard let n = Int(raw), n >= 1 else { die("--min-swings must be a positive integer") }
        minimumSwings = n
    }
    let outPath = value("--out") ?? "pro_reference.json"

    let manifestURL = URL(fileURLWithPath: manifestPath)
    let entries: [(cohort: ReferenceCohort, path: String)]
    do {
        entries = try ProReferenceBuilder.parseManifest(String(contentsOf: manifestURL, encoding: .utf8))
    } catch {
        die("couldn't read manifest \(manifestPath): \(error)")
    }
    guard !entries.isEmpty else { die("manifest \(manifestPath) lists no reports") }

    let base = manifestURL.deletingLastPathComponent()
    var samples: [ProReferenceSample] = []
    var notScored = 0
    for entry in entries {
        let url = entry.path.hasPrefix("/")
            ? URL(fileURLWithPath: entry.path)
            : base.appendingPathComponent(entry.path)
        do {
            let report = try JSONDecoder().decode(SwingReport.self, from: Data(contentsOf: url))
            if !report.score.isAvailable { notScored += 1 }
            samples.append(ProReferenceSample(report: report, cohort: entry.cohort))
        } catch {
            die("couldn't decode SwingReport from \(entry.path): \(error)")
        }
    }

    let set = ProReferenceBuilder.build(samples: samples, source: source, minimumSwings: minimumSwings)
    do {
        try set.encoded().write(to: URL(fileURLWithPath: outPath), options: .atomic)
    } catch {
        die("failed writing \(outPath): \(error)")
    }

    print("\(samples.count) reports read; \(notScored) skipped (score not available, so not clean evidence)")
    print("ranges with at least \(set.minimumSwings) clean swings: \(set.ranges.count)")
    for r in set.ranges {
        let unit = MetricCatalog.definition(r.metric)?.unit ?? ""
        print(String(format: "  %-24@ %-12@ %-6@ n=%3d  typical %.1f–%.1f%@  (range %.1f–%.1f, median %.1f)",
                     r.metric.rawValue, r.view.rawValue, r.cohort.rawValue, r.swingCount,
                     r.typicalLow, r.typicalHigh, unit, r.min, r.max, r.median))
    }
    if set.ranges.isEmpty {
        print("  none — add more clean swings or lower --min-swings")
    }
    print("\nreference -> \(outPath)")
    exit(0)
}
