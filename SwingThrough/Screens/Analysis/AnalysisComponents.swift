// Components of the analysis screen: pane toggle, checkpoint scrubber, marker detail,
// metric meters, score block, goal cards. Visual spec: reference/src/App.tsx.
import SwiftUI
import SwingKit

// MARK: - Pane toggle (Video / 3D / Split)

struct PaneToggle: View {
    @Binding var pane: AnalysisPane
    @Namespace private var ns

    var body: some View {
        HStack(spacing: 0) {
            ForEach(AnalysisPane.allCases) { p in
                Button {
                    withAnimation(.spring(response: 0.38, dampingFraction: 0.85)) { pane = p }
                } label: {
                    Text(p.label.uppercased())
                        .font(Type.ui(10, .bold))
                        .tracking(1.2)
                        .foregroundStyle(pane == p ? Color.bone : Color.ink45)
                        .padding(.horizontal, 11)
                        .padding(.vertical, 6)
                        .background {
                            if pane == p {
                                Capsule().fill(Color.ink)
                                    .matchedGeometryEffect(id: "pane-pill", in: ns)
                            }
                        }
                }
                .buttonStyle(.plain)
            }
        }
        .padding(3)
        .background(Capsule().fill(Color.bone.opacity(0.85)))
    }
}

// MARK: - Checkpoint scrubber

struct CheckpointScrubber: View {
    @Bindable var model: AnalysisModel
    @Namespace private var ns

    var body: some View {
        HStack(spacing: 0) {
            playButton
            ForEach(model.headline, id: \.self) { p in
                Button {
                    model.select(p)
                } label: {
                    VStack(spacing: 4) {
                        Text(p.name == "Follow-Through" || p.name == "Finish" ? "Follow" : p.name)
                            .font(Type.ui(12, .medium))
                            .tracking(0.3)
                            .foregroundStyle(model.selectedPosition == p ? Color.ink : Color.ink25)
                        ZStack {
                            Color.clear.frame(height: 2)
                            if model.selectedPosition == p {
                                RoundedRectangle(cornerRadius: 1)
                                    .fill(Color.fairwayDeep)
                                    .frame(height: 2)
                                    .padding(.horizontal, 10)
                                    .matchedGeometryEffect(id: "kf", in: ns)
                            }
                        }
                    }
                    .padding(.vertical, 12)
                    .frame(maxWidth: .infinity)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .animation(.spring(response: 0.38, dampingFraction: 0.85), value: model.selectedPosition)
    }

    private var playButton: some View {
        Button(action: model.togglePlay) {
            ZStack {
                Circle().fill(Color.ink).frame(width: 30, height: 30)
                if model.isPlaying {
                    PauseGlyph().fill(Color.bone).frame(width: 9, height: 10)
                } else {
                    PlayGlyph().fill(Color.bone).frame(width: 9, height: 10).offset(x: 0.8)
                }
            }
            .frame(width: 52, height: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(PressScaleStyle())
    }
}

// MARK: - Marker detail card

struct MarkerDetailCard: View {
    let marker: SwingMarker
    let onClose: () -> Void

    private var color: Color { marker.kind == .good ? .fairwayDeep : .brick }
    private var labelColor: Color { marker.kind == .good ? .fairwayText : .brickText }

    var body: some View {
        FloatCard(padding: 20) {
            HStack(alignment: .top, spacing: 12) {
                ZStack {
                    Circle().fill(color).frame(width: 18, height: 18)
                    if marker.kind == .good {
                        CheckGlyph().stroke(Color.paper, style: .init(lineWidth: 1.8, lineCap: .round, lineJoin: .round))
                            .frame(width: 8, height: 7)
                    } else {
                        BangGlyph().stroke(Color.paper, style: .init(lineWidth: 1.8, lineCap: .round))
                            .frame(width: 2, height: 9)
                    }
                }
                .padding(.top, 2)

                VStack(alignment: .leading, spacing: 0) {
                    HStack {
                        MicroLabel(marker.kind == .good ? "Working" : "Needs work", color: labelColor)
                        Spacer()
                        Button(action: onClose) {
                            CrossGlyph().stroke(Color.ink25, style: .init(lineWidth: 1.6, lineCap: .round))
                                .frame(width: 9, height: 9)
                                .frame(width: 28, height: 28)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .offset(x: 8, y: -6)
                    }
                    Text(marker.title)
                        .font(Type.display(20))
                        .foregroundStyle(Color.ink)
                        .padding(.top, 2)
                    Text(marker.detail)
                        .font(Type.ui(13.5))
                        .lineSpacing(3.5)
                        .foregroundStyle(Color.ink70)
                        .padding(.top, 7)
                }
            }
        }
    }
}

// MARK: - Metric meter

struct MeterRow: View {
    let m: MetricValue
    /// Signed change vs the prior swing (headline rows only). Never passed for a
    /// withheld metric — the caller resolves it through SwingComparison, which refuses
    /// to difference un-measured values.
    var delta: SwingComparison.MetricDelta? = nil
    /// The pro reference zone for this metric, when a reference set is loaded.
    var reference: ReferenceLookup? = nil
    /// Shows a quiet chevron when the row opens the metric's detail sheet.
    var showsDisclosure = false

    /// A withheld metric renders as "Not measured" with its reason — never a number.
    private var isWithheld: Bool { m.quality?.provenance == .unavailable }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline) {
                MicroLabel(m.label)
                provenanceTag
                Spacer()
                if isWithheld {
                    Text("Not measured")
                        .font(Type.ui(13, .medium))
                        .foregroundStyle(Color.ink45)
                } else {
                    (Text(signedValue).foregroundStyle(Color.ink)
                        + Text(m.unit).font(Type.display(15)).foregroundStyle(Color.ink45))
                        .font(Type.display(26))
                    if let plusMinus = MetricPresentation.plusMinus(m) {
                        Text(plusMinus)
                            .font(Type.ui(11))
                            .foregroundStyle(Color.ink45)
                            .accessibilityLabel("plus or minus \(plusMinus.dropFirst())")
                    }
                }
                if showsDisclosure {
                    ChevronGlyph()
                        .stroke(Color.ink25, style: .init(lineWidth: 1.4, lineCap: .round, lineJoin: .round))
                        .frame(width: 5, height: 9)
                        .padding(.leading, 2)
                        .accessibilityHidden(true)
                }
            }
            if isWithheld {
                if let reason = m.quality?.warnings.first, !reason.isEmpty {
                    Text(reason)
                        .font(Type.ui(12))
                        .lineSpacing(2)
                        .foregroundStyle(Color.ink45)
                }
            } else {
                MeterBar(m: m, reference: reference)
                if let reference {
                    Text(MetricPresentation.referenceCaption(reference, unit: m.unit))
                        .font(Type.ui(11))
                        .foregroundStyle(Color.pine)
                        .padding(.top, -6)
                }
                if let caption = MetricPresentation.verdictCaption(m) {
                    Text(caption)
                        .font(Type.ui(12))
                        .lineSpacing(2)
                        .foregroundStyle(Color.ink45)
                }
                if let delta {
                    DeltaBadge(delta: delta, caption: "vs last")
                }
            }
        }
        .padding(.vertical, 18)
    }

    /// Plain-language provenance, color-coded: measured is quiet, an inferred/interpolated
    /// value reads as "Estimated" in amber. The raw pipeline words ("Inferred" /
    /// "Interpolated") never reach the UI. Withheld is handled by "Not measured".
    @ViewBuilder
    private var provenanceTag: some View {
        if let provenance = m.quality?.provenance, provenance != .unavailable {
            Text(provenance == .measured ? "Measured" : "Estimated")
                .font(Type.ui(9, .medium))
                .foregroundStyle(provenance == .measured ? Color.ink45 : Color.amber)
        }
    }

    private func trimmed(_ v: Double) -> String {
        v == v.rounded() ? String(Int(v)) : String(format: "%.1f", v)
    }

    /// Signed when the ideal band straddles zero (plane, spine change) so direction reads.
    private var signedValue: String {
        (m.idealLow < 0 && m.idealHigh > 0 && m.value > 0 ? "+" : "") + trimmed(m.value)
    }
}

// MARK: - Metrics section (progressive disclosure)

/// The measurements block: 2–4 headline meters always visible, the rest collapsed behind
/// "See all measurements". Headline rows carry a signed delta vs the prior swing; every
/// row surfaces provenance, and a withheld metric shows "Not measured" rather than a value.
struct MetricsSection: View {
    let report: SwingReport
    var priorReport: SwingReport? = nil
    /// Recent same-club, same-view swings (oldest first, this swing last) — the trend in
    /// a metric's detail sheet.
    var history: [SwingReport] = []
    var referenceSet: ProReferenceSet? = ProReferenceStore.bundled
    @State private var expanded = false
    @State private var selection: MetricSelection?

    private struct MetricSelection: Identifiable {
        let id: String
    }

    /// Keep the first three metrics up front (falls back to however many exist).
    private var headlineCount: Int { min(3, report.metrics.count) }
    private var headline: [MetricValue] { Array(report.metrics.prefix(headlineCount)) }
    private var rest: [MetricValue] { Array(report.metrics.dropFirst(headlineCount)) }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 6) {
                MicroLabel("Measurements")
                Text(ChecksPresentation.tallyLine(SwingFindings.evaluate(report)))
                    .font(Type.ui(12))
                    .foregroundStyle(Color.ink45)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("checksLine")
            }
            .padding(.top, 20)
            .padding(.bottom, 4)

            ForEach(Array(headline.enumerated()), id: \.element.label) { i, m in
                if i > 0 { Hairline() }
                row(m, delta: delta(for: m))
            }
            if !rest.isEmpty {
                Hairline()
                DisclosureGroup(isExpanded: $expanded) {
                    VStack(spacing: 0) {
                        ForEach(Array(rest.enumerated()), id: \.element.label) { _, m in
                            Hairline()
                            row(m, delta: nil)
                        }
                    }
                } label: {
                    MicroLabel(expanded ? "Hide measurements" : "See all measurements", color: .ink45)
                        .padding(.vertical, 16)
                        .contentShape(Rectangle())
                }
                .tint(.ink45)
                .accessibilityIdentifier("seeAllMeasurements")
            }
        }
        .sheet(item: $selection) { selected in
            if let m = report.metrics.first(where: { $0.label == selected.id }) {
                MetricDetailSheet(
                    content: MetricDetailContent.make(metric: m, report: report, history: history,
                                                      referenceSet: referenceSet),
                    metric: m,
                    reference: reference(for: m))
            }
        }
    }

    /// A meter row that opens the metric's detail sheet.
    private func row(_ m: MetricValue, delta: SwingComparison.MetricDelta?) -> some View {
        Button {
            selection = MetricSelection(id: m.label)
        } label: {
            MeterRow(m: m, delta: delta, reference: reference(for: m), showsDisclosure: true)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("metricRow")
        .accessibilityHint("Shows what this measurement means")
    }

    private func reference(for m: MetricValue) -> ReferenceLookup? {
        MetricPresentation.reference(for: m, in: report, set: referenceSet)
    }

    private func delta(for m: MetricValue) -> SwingComparison.MetricDelta? {
        guard let priorReport else { return nil }
        return SwingComparison.delta(for: m.label, current: report, previous: priorReport)
    }
}

// MARK: - Meter bar

/// The meter itself: the display range as a hairline track, the ideal band in fairway,
/// the tour-typical zone (when a reference set is loaded) as a pine capsule beneath, and
/// the reading as a dot.
struct MeterBar: View {
    let m: MetricValue
    var reference: ReferenceLookup? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            GeometryReader { geo in
                let w = geo.size.width
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.ink08).frame(height: 3)
                    Capsule().fill(Color.fairway.opacity(0.45))
                        .frame(width: max(0, (m.bandFill.upperBound - m.bandFill.lowerBound)) * w, height: 3)
                        .offset(x: m.bandFill.lowerBound * w)
                    Circle()
                        .fill(m.inBand ? Color.fairwayDeep : Color.ink)
                        .stroke(Color.bone, lineWidth: 1.5)
                        .frame(width: 10, height: 10)
                        .offset(x: m.fill * w - 5)
                }
            }
            .frame(height: 10)
            if let reference {
                let zone = MetricPresentation.fill(reference.range.typicalZone, on: m)
                GeometryReader { geo in
                    Capsule().fill(Color.pine.opacity(0.55))
                        .frame(width: max(2, (zone.upperBound - zone.lowerBound) * geo.size.width), height: 3)
                        .offset(x: zone.lowerBound * geo.size.width)
                }
                .frame(height: 3)
            }
        }
        .accessibilityHidden(true)
    }
}

// MARK: - Score block

struct ScoreBlock: View {
    let score: SwingScore
    let verdict: String?

    var body: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 4) {
                MicroLabel("Swing Score")
                if score.isAvailable {
                    HStack(alignment: .firstTextBaseline, spacing: 4) {
                        Text("\(score.total)")
                            .font(Type.display(72))
                            .foregroundStyle(Color.ink)
                        Text("/100")
                            .font(Type.display(24))
                            .foregroundStyle(Color.ink25)
                    }
                } else {
                    Text("Not scored")
                        .font(Type.display(34))
                        .foregroundStyle(Color.ink)
                    Text("Coverage was too limited for a trustworthy total.")
                        .font(Type.ui(12.5))
                        .foregroundStyle(Color.ink70)
                        .frame(maxWidth: 190, alignment: .leading)
                }
            }
            Spacer(minLength: 24)
            if let verdict, score.isAvailable {
                Text(verdict)
                    .font(Type.displayItalic(19))
                    .foregroundStyle(Color.ink70)
                    .multilineTextAlignment(.trailing)
                    .lineSpacing(2)
                    .frame(maxWidth: 170, alignment: .trailing)
                    .padding(.top, 6)
            }
        }
    }
}

// MARK: - What cost points

/// The Swing Score's components ranked by points lost, each naming the measured metrics
/// behind it. Draws nothing when the score is withheld or no component cost ≥ 0.5 points.
struct PointsLostCard: View {
    let report: SwingReport

    var body: some View {
        let items = MetricPresentation.pointsLostRows(report)
        if !items.isEmpty {
            VStack(alignment: .leading, spacing: 0) {
                MicroLabel("What cost points")
                    .padding(.bottom, 6)
                ForEach(Array(items.enumerated()), id: \.offset) { index, row in
                    if index > 0 { Hairline() }
                    HStack(alignment: .firstTextBaseline, spacing: 12) {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(row.label)
                                .font(Type.ui(14, .medium))
                                .foregroundStyle(Color.ink)
                            if let detail = row.detail {
                                Text(detail)
                                    .font(Type.ui(12))
                                    .foregroundStyle(Color.ink45)
                            }
                        }
                        Spacer(minLength: 12)
                        Text(row.points)
                            .font(Type.display(22))
                            .foregroundStyle(Color.brickText)
                    }
                    .padding(.vertical, 10)
                    .accessibilityElement(children: .combine)
                }
            }
            .accessibilityIdentifier("pointsLostCard")
        }
    }
}

// MARK: - Goal card

struct GoalCard: View {
    let goal: CoachGoal
    let index: Int
    /// Tapping the drill opens its detail page (WS-E practice loop). nil = not tappable.
    var onDrill: (() -> Void)? = nil

    var body: some View {
        FloatCard(padding: 24) {
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .top, spacing: 16) {
                    Text("\(index + 1)")
                        .font(Type.display(30))
                        .foregroundStyle(Color.ink25)
                        .padding(.top, 2)
                    VStack(alignment: .leading, spacing: 4) {
                        MicroLabel(goal.metricLabel)
                        Text(goal.title)
                            .font(Type.display(22))
                            .foregroundStyle(Color.ink)
                    }
                }
                Text(goal.detail)
                    .font(Type.ui(13.5))
                    .lineSpacing(3.5)
                    .foregroundStyle(Color.ink70)
                    .padding(.top, 12)

                HStack(spacing: 12) {
                    Text(goal.current)
                        .font(Type.ui(11, .medium))
                        .foregroundStyle(Color.ink70)
                        .padding(.horizontal, 12).padding(.vertical, 5)
                        .background(Capsule().fill(Color.sand))
                    Text("→")
                        .font(Type.ui(12))
                        .foregroundStyle(Color.ink25)
                    Text(goal.target)
                        .font(Type.ui(11, .bold))
                        .foregroundStyle(Color.fairwayText)
                        .padding(.horizontal, 12).padding(.vertical, 5)
                        .background(Capsule().fill(Color.fairway.opacity(0.2)))
                }
                .padding(.top, 18)

                drillBlock
                    .padding(.top, 16)
            }
        }
    }

    @ViewBuilder
    private var drillBlock: some View {
        let content = VStack(alignment: .leading, spacing: 4) {
            Hairline()
            HStack {
                MicroLabel("Drill", color: .ink45)
                if onDrill != nil {
                    Spacer()
                    MicroLabel("Practice →", color: .fairwayText, size: 9)
                }
            }
            .padding(.top, 10)
            (Text(goal.drill).font(Type.ui(13, .medium))
                + Text(" — \(goal.drillDetail)").font(Type.ui(13)))
                .foregroundStyle(Color.ink)
                .lineSpacing(2.5)
        }
        if let onDrill {
            Button(action: onDrill) { content.contentShape(Rectangle()) }
                .buttonStyle(.plain)
                .accessibilityIdentifier("goalDrill")
        } else {
            content
        }
    }
}
