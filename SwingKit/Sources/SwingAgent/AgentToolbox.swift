// The tools an agent gets over MCP. Everything runs on this machine: swing video is
// analysed locally and only measurements are returned; the handicap and distance tools
// are plain arithmetic on the numbers passed in. No tool reaches a network.
import Foundation
import SwingKit

public enum AgentToolbox {
    /// Runs the measurement pipeline on a video. Injected by the host (swingctl on
    /// macOS, where Vision and AVFoundation exist) so the rest stays portable.
    public typealias Analyze = @Sendable (URL, CaptureView) async throws -> SwingReport

    public static let serverInstructions = """
    Swing Through measures a golf swing from phone video, entirely on this machine — video is never uploaded. \
    Start with analyze_swing on a video file (it saves a report and returns the measurements), then use \
    get_swing_findings for the pass/fault checks and get_coaching_plan for prioritized drills; pass the report_path \
    from one call to the next. compare_swings puts two reports side by side. list_metrics and explain_metric describe \
    what each number means. The handicap and distance tools are standalone World Handicap System and great-circle arithmetic. \
    Every analysis result includes agent_guidance: follow it when describing the numbers.
    """

    public static func server(version: String, analyze: Analyze?) -> MCPServer {
        MCPServer(name: "swing-through", title: "Swing Through", version: version,
                  instructions: serverInstructions, tools: tools(analyze: analyze))
    }

    public static func tools(analyze: Analyze?) -> [AgentTool] {
        var tools: [AgentTool] = []
        if let analyze { tools.append(analyzeSwing(analyze)) }
        tools += [swingSummary, swingFindings, coachingPlan, compareSwings, listMetrics, explainMetric,
                  proReference, courseHandicap, scoreRound, gameStats, handicapIndex, shotDistance, recommendTees]
        return tools
    }

    // MARK: - Files

    static func expand(_ path: String) -> URL {
        URL(fileURLWithPath: NSString(string: path).expandingTildeInPath)
    }

    static func loadReport(_ path: String) throws -> SwingReport {
        let url = expand(path)
        guard let data = try? Data(contentsOf: url) else {
            throw ToolError("No readable file at \(url.path). Pass the report_path returned by analyze_swing.")
        }
        do { return try JSONDecoder().decode(SwingReport.self, from: data) }
        catch { throw ToolError("\(url.lastPathComponent) is not a swing report (it should be the JSON analyze_swing saved).") }
    }

    private static let reportPathProperty = Schema.string(
        "Path to a swing report JSON, as returned by analyze_swing (or written by `swingctl analyze --json`).")

    // MARK: - Swing analysis

    static func analyzeSwing(_ analyze: @escaping Analyze) -> AgentTool {
        AgentTool(
            name: "analyze_swing", title: "Analyze a swing video",
            description: "Measures a golf swing from a video file on this machine: checkpoints, swing plane, kinematic sequence, tempo, turn and posture, each with its measurement error, plus a Swing Score when enough could be measured. The video is processed locally and never uploaded. Saves the full report as JSON and returns its path with the measurements. Takes roughly as long as the clip is to a few times longer.",
            inputSchema: Schema.object([
                "video_path": Schema.string("Path to a video of one swing (mp4/mov). Trim to a single swing for best results."),
                "view": Schema.string("Camera angle: dtl = down the line (camera behind the golfer, looking at the target), faceon = facing the golfer's chest. Default dtl.", oneOf: ["dtl", "faceon"]),
                "club": Schema.string("Club used, e.g. \"7 Iron\" or \"Driver\". Optional; recorded on the report."),
                "report_path": Schema.string("Where to save the report JSON. Optional; defaults to a file in the system temporary directory."),
            ], required: ["video_path"]),
            readOnly: false
        ) { raw in
            let args = ToolArguments(raw)
            let video = expand(try args.string("video_path"))
            guard FileManager.default.isReadableFile(atPath: video.path) else {
                throw ToolError("No readable video at \(video.path).")
            }
            let view: CaptureView
            switch args.optionalString("view") ?? "dtl" {
            case "dtl": view = .downTheLine
            case "faceon": view = .faceOn
            case let other: throw ToolError("view must be \"dtl\" or \"faceon\", not \"\(other)\".")
            }
            var report: SwingReport
            do { report = try await analyze(video, view) }
            catch { throw ToolError("The swing couldn't be analyzed: \(error.localizedDescription)") }
            if let club = args.optionalString("club") { report.club = club }

            let destination: URL
            if let path = args.optionalString("report_path") {
                destination = expand(path)
            } else {
                let folder = FileManager.default.temporaryDirectory.appendingPathComponent("swing-through-reports", isDirectory: true)
                try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
                let stem = video.deletingPathExtension().lastPathComponent
                destination = folder.appendingPathComponent("\(stem)-\(report.id.uuidString.prefix(8)).json")
            }
            do {
                let encoder = JSONEncoder()
                encoder.outputFormatting = [.sortedKeys]
                try encoder.encode(report).write(to: destination, options: .atomic)
            } catch {
                throw ToolError("Analysis succeeded but the report couldn't be saved to \(destination.path): \(error.localizedDescription)")
            }
            return [
                "report_path": .string(destination.path),
                "swing": ReportJSON.summary(report),
                "findings": ReportJSON.findings(report),
                "agent_guidance": .string(ReportJSON.guidance),
            ]
        }
    }

    static let swingSummary = AgentTool(
        name: "get_swing_summary", title: "Swing measurements",
        description: "The measurements in a saved swing report: score (with the points each component cost), every metric with its ideal band, measurement error and verdict, the kinematic sequence, checkpoints and plane. Metrics that couldn't be trusted are reported as withheld with the reason, never as numbers.",
        inputSchema: Schema.object(["report_path": reportPathProperty], required: ["report_path"])
    ) { raw in
        let report = try loadReport(try ToolArguments(raw).string("report_path"))
        return ["swing": ReportJSON.summary(report), "agent_guidance": .string(ReportJSON.guidance)]
    }

    static let swingFindings = AgentTool(
        name: "get_swing_findings", title: "Swing fault checks",
        description: "Pass / borderline / fault / not-judged checks for a saved swing report: the kinematic sequence plus every metric, ordered with confirmed faults first and the earliest link of the fault chain leading. Each fault says what it usually means and names a drill. A value outside its band by less than its measurement error is borderline, not a fault.",
        inputSchema: Schema.object(["report_path": reportPathProperty], required: ["report_path"])
    ) { raw in
        let report = try loadReport(try ToolArguments(raw).string("report_path"))
        guard case .object(var out) = ReportJSON.findings(report) else { return [:] }
        out["agent_guidance"] = .string(ReportJSON.guidance)
        return .object(out)
    }

    static let coachingPlan = AgentTool(
        name: "get_coaching_plan", title: "Coaching plan",
        description: "A prioritized practice plan for a saved swing report: a one-line verdict and two to four goals in fault-chain order, each with the measured current value, the target, a drill and a feel cue. Deterministic and computed locally from the measurements.",
        inputSchema: Schema.object([
            "report_path": reportPathProperty,
            "skill_level": Schema.string("The golfer's level, to pitch the wording. Optional.", oneOf: ["beginner", "intermediate", "advanced"]),
        ], required: ["report_path"])
    ) { raw in
        let args = ToolArguments(raw)
        let report = try loadReport(try args.string("report_path"))
        let context = CoachingContext(skillLevel: args.optionalString("skill_level"), club: report.club)
        let plan: CoachingPlan
        do { plan = try await RuleBasedCoach().coach(report, context: context) }
        catch { throw ToolError("A plan couldn't be built from this report: \(error.localizedDescription)") }
        return ["plan": ReportJSON.plan(plan), "score": ReportJSON.score(report.score),
                "agent_guidance": .string(ReportJSON.guidance)]
    }

    static let compareSwings = AgentTool(
        name: "compare_swings", title: "Compare two swings",
        description: "Compares a swing report against an earlier baseline report: the score change and, for each metric both swings measured, the change, whether it moved toward or away from the ideal band, and whether the change is larger than the two measurements' combined error.",
        inputSchema: Schema.object([
            "report_path": Schema.string("The newer swing's report JSON."),
            "baseline_report_path": Schema.string("The earlier swing's report JSON to compare against."),
        ], required: ["report_path", "baseline_report_path"])
    ) { raw in
        let args = ToolArguments(raw)
        let current = try loadReport(try args.string("report_path"))
        let baseline = try loadReport(try args.string("baseline_report_path"))
        guard case .object(var out) = ReportJSON.comparison(current: current, baseline: baseline) else { return [:] }
        out["agent_guidance"] = .string(ReportJSON.guidance)
        return .object(out)
    }

    // MARK: - Metric knowledge

    static func definitionJSON(_ def: MetricDefinition) -> JSONValue {
        let knowledge = SwingKnowledge.knowledge(def.id)
        return [
            "id": .string(def.id.rawValue),
            "label": .string(def.label),
            "unit": .string(def.unit),
            "what_it_is": .string(def.summary),
            "ideal": ["low": .number(def.ideal.lowerBound), "high": .number(def.ideal.upperBound)],
            "plus_minus": def.tolerance.map { .number($0) } ?? .null,
            "measurable_from": .array(def.views.map(ReportJSON.view).sorted().map(JSONValue.string)),
            "score_component": .optional(def.scoreComponent),
            "best_seen_at": .optional(knowledge?.checkpoint.shortName),
            "fault_chain_tier": knowledge.map { .int($0.chainTier) } ?? .null,
            "why_it_matters": .optional(knowledge?.whyItMatters),
            "when_low": .optional(knowledge?.whenLow),
            "when_high": .optional(knowledge?.whenHigh),
            "caveat": .optional(knowledge?.caveat),
        ]
    }

    static let listMetrics = AgentTool(
        name: "list_metrics", title: "List swing metrics",
        description: "Every metric the analysis measures: its stable id, unit, ideal band, documented measurement error, which camera views can measure it, where it sits in the fault chain, and why it matters.",
        inputSchema: Schema.object([:])
    ) { _ in
        [
            "metrics": .array(MetricCatalog.all.map(definitionJSON)),
            "fault_chain": "Tier 1 kinematic sequence, 2 swing plane, 3 posture, 4 tempo, 5 turn. Fix the lowest tier that is broken first.",
            "sequence": ["why_it_matters": .string(SwingKnowledge.sequenceWhyItMatters),
                         "when_out_of_order": .string(SwingKnowledge.sequenceWhenBroken)],
        ]
    }

    static let explainMetric = AgentTool(
        name: "explain_metric", title: "Explain a metric",
        description: "What one metric means and how to read a value of it: the verdict against the ideal band (allowing for measurement error), what being on that side usually means, and the drill for it.",
        inputSchema: Schema.object([
            "metric_id": Schema.string("A metric id from list_metrics, e.g. \"shoulder_turn_p4\"."),
            "value": Schema.number("A measured value to judge. Optional; omit for the general explanation."),
        ], required: ["metric_id"])
    ) { raw in
        let args = ToolArguments(raw)
        let id = try args.string("metric_id")
        guard let def = MetricCatalog.definition(MetricID(id)) else {
            let known = MetricCatalog.all.map(\.id.rawValue).joined(separator: ", ")
            throw ToolError("Unknown metric \"\(id)\". Known ids: \(known).")
        }
        guard case .object(var out) = definitionJSON(def) else { return [:] }
        if let value = try args.optionalNumber("value") {
            let measured = MetricValue(
                def, value: value,
                quality: MeasurementQuality(confidence: 1, coverage: 1, provenance: .measured),
                error: def.tolerance.map { MeasurementError(plusMinus: $0, basis: .validationTolerance) })
            let finding = SwingFindings.metricFinding(measured)
            out["reading"] = [
                "value": .number(value),
                "verdict": .string(measured.verdict.rawValue),
                "status": .string(finding.status.rawValue),
                "summary": .string(finding.summary),
                "meaning": .optional(finding.meaning),
                "drill": finding.drill.map { ["name": .string($0.name), "how": .string($0.detail)] } ?? .null,
            ]
        }
        return .object(out)
    }

    static let proReference = AgentTool(
        name: "get_pro_reference", title: "Tour reference ranges",
        description: "Reads a pro reference file built with `swingctl reference` and returns the ranges tour swings actually produced under this same measurement pipeline (min, max, middle 50%, median, swing count), with the footage source. There is no built-in reference set: ranges exist only where a file has been built from licensed footage.",
        inputSchema: Schema.object([
            "reference_path": Schema.string("Path to a pro_reference.json built by `swingctl reference`."),
            "metric_id": Schema.string("Only this metric. Optional."),
            "cohort": Schema.string("Only this cohort. Optional.", oneOf: ["men", "women", "all"]),
        ], required: ["reference_path"])
    ) { raw in
        let args = ToolArguments(raw)
        let url = expand(try args.string("reference_path"))
        guard let data = try? Data(contentsOf: url), let set = try? ProReferenceSet.decode(data) else {
            throw ToolError("No readable pro reference file at \(url.path).")
        }
        let metric = args.optionalString("metric_id"), cohort = args.optionalString("cohort")
        let ranges = set.ranges.filter {
            (metric == nil || $0.metric.rawValue == metric) && (cohort == nil || $0.cohort.rawValue == cohort)
        }
        return [
            "source": .string(set.source),
            "minimum_swings_per_range": .int(set.minimumSwings),
            "ranges": .array(ranges.map {
                [
                    "metric_id": .string($0.metric.rawValue), "view": .string(ReportJSON.view($0.view)),
                    "cohort": .string($0.cohort.rawValue), "swings": .int($0.swingCount),
                    "min": .number($0.min), "max": .number($0.max), "median": .number($0.median),
                    "typical_low": .number($0.typicalLow), "typical_high": .number($0.typicalHigh),
                ]
            }),
            "note": "Comparable only to values measured by this same pipeline from the same camera view.",
        ]
    }

    // MARK: - Handicap and scoring

    private static let indexNote = "An estimate for personal tracking using the World Handicap System formulas. Only an authorized golf association issues an official Handicap Index; the soft/hard cap and 9-hole expected scores are not applied."

    static func tee(_ args: ToolArguments, name: String = "tee") throws -> TeeRating {
        let tee = TeeRating(name: name, courseRating: try args.number("course_rating"),
                            slopeRating: try args.integer("slope_rating"), par: try args.integer("par"))
        guard tee.isPlausible else {
            throw ToolError("Those don't look like a rated tee: slope_rating runs 55–155 (113 is standard), course_rating is close to par (e.g. 71.4), par is the tee's total par.")
        }
        return tee
    }

    private static let ratingProperties: [String: JSONValue] = [
        "course_rating": Schema.number("Course Rating of the tees played, e.g. 71.4."),
        "slope_rating": Schema.integer("Slope Rating of the tees played, 55–155 (113 is standard)."),
        "par": Schema.integer("Total par of the tees played, e.g. 72."),
    ]

    static let courseHandicap = AgentTool(
        name: "course_handicap", title: "Course and playing handicap",
        description: "World Handicap System course handicap for a Handicap Index on a specific set of tees — Index × (Slope ÷ 113) + (Course Rating − Par) — and the playing handicap after a format allowance.",
        inputSchema: Schema.object(ratingProperties.merging([
            "handicap_index": Schema.number("The golfer's Handicap Index, e.g. 14.2. Give a plus index as a negative number (+1.5 → -1.5)."),
            "allowance": Schema.number("Handicap allowance for the format as a fraction: 0.95 individual stroke play, 0.85 four-ball. Default 1."),
        ]) { a, _ in a }, required: ["handicap_index", "course_rating", "slope_rating", "par"])
    ) { raw in
        let args = ToolArguments(raw)
        let index = try args.number("handicap_index")
        guard (-10...Handicap.maximumIndex).contains(index) else {
            throw ToolError("handicap_index should be between -10 (a +10 index) and 54.")
        }
        let tee = try tee(args)
        let allowance = try args.optionalNumber("allowance") ?? 1
        guard (0.1...1).contains(allowance) else { throw ToolError("allowance is a fraction between 0.1 and 1, e.g. 0.95.") }
        let course = Handicap.courseHandicap(index: index, tee: tee)
        let playing = Handicap.playingHandicap(index: index, tee: tee, allowance: allowance)
        return [
            "course_handicap": .int(course),
            "course_handicap_unrounded": .number(Handicap.courseHandicapExact(index: index, tee: tee)),
            "playing_handicap": .int(playing),
            "allowance": .number(allowance),
            "display": .string(Handicap.formatHandicap(playing)),
            "formula": "Index × (Slope ÷ 113) + (Course Rating − Par); the playing handicap applies the allowance to the unrounded course handicap, then rounds.",
        ]
    }

    /// One hole of a card, as score_round and game_stats take it.
    private static let holeSchema = Schema.object([
        "par": Schema.integer("Par for the hole (3–6)."),
        "stroke_index": Schema.integer("Stroke index / handicap ranking of the hole, 1 = hardest. Optional; hole order is used if any hole omits it."),
        "gross": Schema.integer("Strokes taken. Omit or 0 for a hole not played."),
        "putts": Schema.integer("Putts taken. Optional."),
        "fairway": Schema.string("Tee shot result on a par 4 or 5. Optional.", oneOf: ["hit", "left", "right"]),
        "penalties": Schema.integer("Penalty strokes. Optional."),
    ], required: ["par"])

    /// Reads a card in the order played. `prefix` names the round in error messages when
    /// there is more than one.
    private static func parseCard(_ holes: [JSONValue], prefix: String = "")
        throws -> (card: [HoleSpec], entries: [Int: HoleEntry], usedGivenIndexes: Bool) {
        guard (1...18).contains(holes.count) else {
            throw ToolError("\(prefix)A card has 1 to 18 holes; got \(holes.count).")
        }
        let parsed = holes.map(ToolArguments.init)
        let useGivenIndexes = RoundScoring.hasValidStrokeIndexes(parsed.enumerated().map {
            HoleSpec(number: $0.offset + 1, par: 4, strokeIndex: $0.element.raw["stroke_index"]?.intValue ?? 0)
        })
        var card: [HoleSpec] = []
        var entries: [Int: HoleEntry] = [:]
        for (offset, hole) in parsed.enumerated() {
            let number = offset + 1
            let par = try hole.integer("par")
            guard (3...6).contains(par) else { throw ToolError("\(prefix)Hole \(number): par must be 3 to 6.") }
            card.append(HoleSpec(number: number, par: par,
                                 strokeIndex: useGivenIndexes ? (hole.raw["stroke_index"]?.intValue ?? number) : number))
            guard let gross = try hole.optionalInteger("gross"), gross > 0 else { continue }
            guard gross <= 30 else {
                throw ToolError("\(prefix)Hole \(number): a gross score of \(gross) isn't plausible.")
            }
            entries[number] = HoleEntry(
                gross: gross, putts: try hole.optionalInteger("putts"),
                fairway: hole.optionalString("fairway").flatMap(FairwayResult.init(rawValue:)),
                penalties: try hole.optionalInteger("penalties"))
        }
        return (card, entries, useGivenIndexes)
    }

    static let scoreRound = AgentTool(
        name: "score_round", title: "Score a round",
        description: "Scores a card hole by hole: gross and net totals, Stableford points, strokes received per hole, the handicap-adjusted gross (each hole capped at net double bogey, or at par + 5 when no handicap is given) and, for a complete 18 holes with a course and slope rating, the score differential. Includes greens, fairways and putts where given.",
        inputSchema: Schema.object([
            "holes": Schema.array("The card, in the order played.", items: holeSchema),
            "handicap": Schema.integer("Course or playing handicap to allocate strokes from (from course_handicap). Optional; omit for gross scoring only. Negative for a plus handicap."),
            "course_rating": Schema.number("Course Rating, to compute the score differential. Optional."),
            "slope_rating": Schema.integer("Slope Rating, to compute the score differential. Optional."),
            "pcc": Schema.number("Playing Conditions Calculation for the day (−1 to +3). Default 0."),
        ], required: ["holes"])
    ) { raw in
        let args = ToolArguments(raw)
        let (card, entries, useGivenIndexes) = try parseCard(try args.array("holes"))
        let handicap = try args.optionalInteger("handicap")
        let round = RoundScoring.score(card: card, entries: entries, handicap: handicap)
        guard round.holesPlayed > 0 else { throw ToolError("No hole has a gross score yet.") }

        var out: [String: JSONValue] = [
            "holes_played": .int(round.holesPlayed),
            "complete": .bool(round.isComplete),
            "gross": .int(round.gross),
            "to_par": .string(RoundScore.formatToPar(round.toPar)),
            "adjusted_gross": .int(round.adjustedGross),
            "holes": .array(round.holes.map {
                ["hole": .int($0.hole.number), "par": .int($0.hole.par), "stroke_index": .int($0.hole.strokeIndex),
                 "gross": .int($0.entry.gross), "strokes_received": .int($0.strokes), "net": .int($0.net),
                 "stableford": .int($0.stableford), "counts_as": .int($0.adjusted)]
            }),
            "stroke_indexes": useGivenIndexes ? "as given" : "hole order (a complete 1…n set of stroke_index values was not supplied)",
        ]
        if handicap != nil {
            out["net"] = .int(round.net)
            out["net_to_par"] = .string(RoundScore.formatToPar(round.netToPar))
            out["stableford"] = .int(round.stableford)
        }
        if let putts = round.putts { out["putts"] = .int(putts) }
        if let greens = round.greens { out["greens_in_regulation"] = ["hit": .int(greens.hit), "of": .int(greens.of)] }
        if let fairways = round.fairways { out["fairways"] = ["hit": .int(fairways.hit), "of": .int(fairways.of)] }
        if let penalties = round.penalties { out["penalties"] = .int(penalties) }

        if let rating = try args.optionalNumber("course_rating"), let slope = try args.optionalInteger("slope_rating") {
            let tee = TeeRating(name: "tee", courseRating: rating, slopeRating: slope, par: card.map(\.par).reduce(0, +))
            if let differential = round.differential(tee: tee, pcc: try args.optionalNumber("pcc") ?? 0) {
                out["score_differential"] = .number(differential, places: 1)
            } else {
                out["score_differential"] = .null
                out["score_differential_note"] = "A differential needs a complete 18-hole card on a rated tee (slope 55–155)."
            }
        }
        return .object(out)
    }

    static let gameStats = AgentTool(
        name: "game_stats", title: "Statistics across rounds",
        description: "Adds up several rounds: scoring average over complete 18-hole rounds, fairways hit and which side the misses went, greens in regulation, scrambling, putting, scoring by par, how holes finished, and where strokes go per 18 holes (holes past bogey, three-putts, penalties). Every figure is a count or an average of the scores given. There are no strokes-gained figures: a scorecard has no shot distances. A figure with nothing recorded behind it comes back as null, not zero.",
        inputSchema: Schema.object([
            "rounds": Schema.array("The rounds, oldest first, so the full-round scores read as a trend.", items: Schema.object([
                "holes": Schema.array("The card, in the order played.", items: holeSchema),
            ], required: ["holes"])),
        ], required: ["rounds"])
    ) { raw in
        let rounds = try ToolArguments(raw).array("rounds")
        guard (1...100).contains(rounds.count) else { throw ToolError("Give 1 to 100 rounds; got \(rounds.count).") }
        let scores = try rounds.enumerated().map { offset, round -> RoundScore in
            let parsed = try parseCard(try ToolArguments(round).array("holes"), prefix: "Round \(offset + 1): ")
            return RoundScoring.score(card: parsed.card, entries: parsed.entries, handicap: nil)
        }
        let stats = GameStatistics.make(scores)
        guard stats.holes > 0 else { throw ToolError("No hole has a gross score in any round.") }

        func rate(_ rate: GameStatistics.Rate) -> JSONValue {
            guard let fraction = rate.fraction else { return .null }
            return ["count": .int(rate.count), "of": .int(rate.of), "percent": .number(fraction * 100, places: 0)]
        }
        func number(_ value: Double?, places: Int) -> JSONValue { value.map { .number($0, places: places) } ?? .null }

        let hasPutts = stats.puttHoles > 0
        let hasFairways = stats.fairways.of > 0
        var leaks: [String: JSONValue] = ["holes_past_bogey": number(stats.strokesBeyondBogeyPer18, places: 1)]
        leaks["three_putts"] = number(stats.threePuttStrokesPer18, places: 1)
        // No penalty entered is either a clean card or penalties not tracked: say neither.
        leaks["penalties"] = stats.penaltyStrokes > 0 ? number(stats.penaltyStrokesPer18, places: 1) : .null
        return [
            "rounds": .int(stats.rounds),
            "holes": .int(stats.holes),
            "full_rounds": .array(stats.fullRoundGross.map { .int($0) }),
            "scoring_average": number(stats.scoringAverage, places: 1),
            "average_to_par": number(stats.averageToPar, places: 1),
            "best_round": stats.bestRound.map { .int($0) } ?? .null,
            "fairways": rate(stats.fairways),
            "fairway_misses": hasFairways ? ["left": .int(stats.missedLeft), "right": .int(stats.missedRight)] : .null,
            "greens_in_regulation": rate(stats.greens),
            "scrambling": rate(stats.scrambling),
            "putts_per_18": number(stats.puttsPer18, places: 1),
            "putts_per_hole": number(stats.puttsPerHole, places: 2),
            "three_putts": rate(stats.threePutts),
            "one_putts": rate(stats.onePutts),
            "by_par": .array(stats.byPar.map {
                ["par": .int($0.par), "holes": .int($0.holes), "average_to_par": .number($0.averageToPar, places: 2)]
            }),
            "finishes": [
                "birdie_or_better": .int(stats.distribution.birdieOrBetter), "par": .int(stats.distribution.par),
                "bogey": .int(stats.distribution.bogey), "double_or_worse": .int(stats.distribution.doubleOrWorse),
            ],
            "strokes_per_18": .object(leaks),
            "agent_guidance": .string("These are counts from the card, not strokes gained, and the strokes_per_18 lines overlap (a three-putt on a double bogey is in both). A null means nothing was recorded for it: say so rather than treating it as zero. Greens in regulation are worked out from score and putts, so they need putts."
                + (hasPutts ? "" : " No putts were given, so greens, scrambling and putting are null.")),
        ]
    }

    static let handicapIndex = AgentTool(
        name: "handicap_index", title: "Estimate a handicap index",
        description: "Estimates a handicap index from 18-hole score differentials using the World Handicap System table (the lowest 8 of the latest 20, with the published adjustments for shorter records). Needs at least three.",
        inputSchema: Schema.object([
            "differentials": Schema.array("18-hole score differentials, most recent first (from score_round).", items: ["type": "number"]),
        ], required: ["differentials"])
    ) { raw in
        let values = try ToolArguments(raw).array("differentials").map { item -> Double in
            guard let v = item.doubleValue, v.isFinite else { throw ToolError("differentials must all be numbers.") }
            return v
        }
        guard let estimate = Handicap.index(differentials: values) else {
            return ["available": false, "scores": .int(values.count),
                    "reason": "An index needs at least three 18-hole score differentials.", "note": .string(indexNote)]
        }
        return [
            "available": true,
            "handicap_index": .number(estimate.index, places: 1),
            "display": .string(Handicap.formatIndex(estimate.index)),
            "scores_in_record": .int(estimate.scoresUsed),
            "scores_counted": .int(estimate.scoresCounted),
            "counting_differentials": .array(estimate.counting.map { .number($0, places: 1) }),
            "note": .string(indexNote),
        ]
    }

    // MARK: - Distance

    static let shotDistance = AgentTool(
        name: "shot_distance", title: "Distance between two points",
        description: "Great-circle distance in yards and compass bearing between two GPS points (e.g. the golfer and a pin), an elevation-adjusted \"plays like\" distance, and optionally the point to aim at to leave a chosen yardage.",
        inputSchema: Schema.object([
            "from_latitude": Schema.number("Latitude of the starting point, decimal degrees."),
            "from_longitude": Schema.number("Longitude of the starting point, decimal degrees."),
            "to_latitude": Schema.number("Latitude of the target, decimal degrees."),
            "to_longitude": Schema.number("Longitude of the target, decimal degrees."),
            "elevation_change_feet": Schema.number("Target elevation minus starting elevation, in feet (positive = uphill). Optional."),
            "leave_yards": Schema.number("Find the lay-up point that leaves this many yards to the target. Optional."),
        ], required: ["from_latitude", "from_longitude", "to_latitude", "to_longitude"])
    ) { raw in
        let args = ToolArguments(raw)
        let from = GeoPoint(latitude: try args.number("from_latitude"), longitude: try args.number("from_longitude"))
        let to = GeoPoint(latitude: try args.number("to_latitude"), longitude: try args.number("to_longitude"))
        guard from.isValid, to.isValid else { throw ToolError("Latitude runs −90…90 and longitude −180…180.") }
        let yards = CourseGeometry.yards(from: from, to: to)
        let bearing = CourseGeometry.bearing(from: from, to: to)
        var out: [String: JSONValue] = [
            "yards": .number(yards, places: 0),
            "meters": .number(CourseGeometry.meters(from: from, to: to), places: 0),
            "bearing_degrees": .number(bearing, places: 0),
            "compass": .string(CourseGeometry.compassPoint(bearing)),
        ]
        if let elevation = try args.optionalNumber("elevation_change_feet") {
            out["plays_like_yards"] = .number(CourseGeometry.playsLikeYards(yards: yards, elevationChangeFeet: elevation), places: 0)
            out["plays_like_note"] = "Rule of thumb: one yard per yard of elevation change. Ignores wind, temperature and trajectory."
        }
        if let leave = try args.optionalNumber("leave_yards") {
            if let point = CourseGeometry.layupPoint(from: from, to: to, leaveYards: leave) {
                out["layup"] = ["latitude": .number(point.latitude, places: 6), "longitude": .number(point.longitude, places: 6),
                                "carry_yards": .number(yards - leave, places: 0), "leaves_yards": .number(leave, places: 0)]
            } else {
                out["layup"] = .null
                out["layup_note"] = "Already inside that distance."
            }
        }
        return .object(out)
    }

    static let recommendTees = AgentTool(
        name: "recommend_tees", title: "Recommend a set of tees",
        description: "Suggests which tees to play from a typical driver distance, using the common rule of thumb of a course about 28 times as long as your average drive. A starting point, not a rating.",
        inputSchema: Schema.object([
            "driver_yards": Schema.number("The golfer's typical driver distance in yards."),
            "tees": Schema.array("The course's tees.", items: Schema.object([
                "name": Schema.string("Tee name, e.g. \"Blue\"."),
                "yards": Schema.integer("Total course yardage from this tee."),
            ], required: ["name", "yards"])),
        ], required: ["driver_yards"])
    ) { raw in
        let args = ToolArguments(raw)
        let driver = try args.number("driver_yards")
        guard (50...450).contains(driver) else { throw ToolError("driver_yards should be a typical drive in yards (50–450).") }
        let suggested = TeeAdvisor.suggestedYardage(driverCarryYards: driver)
        var out: [String: JSONValue] = [
            "suggested_course_yards": .int(suggested),
            "rule": "About 28 × a typical drive, rounded to 50 yards.",
        ]
        if let list = raw["tees"]?.arrayValue, !list.isEmpty {
            let tees = try list.map { item -> TeeRating in
                let tee = ToolArguments(item)
                return TeeRating(name: try tee.string("name"), courseRating: 72, slopeRating: 113, par: 72,
                                 yards: try tee.integer("yards"))
            }
            if let pick = TeeAdvisor.recommend(from: tees, driverCarryYards: driver) {
                out["recommended_tee"] = ["name": .string(pick.name), "yards": .int(pick.yards ?? 0)]
            }
        }
        return .object(out)
    }
}
