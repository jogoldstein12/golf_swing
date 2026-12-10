// Progress: how one club's swing has moved over time. Score trend up top, then the
// recurring fault and the longest in-range streak in words, then every measurement as a
// sparkline against its ideal band. Numbers come from ProgressSummary (pure, tested).
import SwiftData
import SwiftUI
import SwingKit

struct ProgressScreen: View {
    @Query(sort: \SwingRecord.date, order: .reverse) private var swings: [SwingRecord]
    var onBack: (() -> Void)? = nil
    /// Dev/screenshot hook: render these reports instead of loading the gallery's.
    var previewReports: [SwingReport]? = nil

    @State private var reports: [SwingReport] = []
    @State private var selection: ProgressSummary.Group?

    private var summary: ProgressSummary {
        ProgressSummary.make(reports: previewReports ?? reports, selection: selection)
    }

    var body: some View {
        let summary = self.summary
        ZStack {
            Color.bone.grain().ignoresSafeArea()
            StatusBarScrim().zIndex(1)
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 0) {
                    header

                    VStack(alignment: .leading, spacing: 8) {
                        MicroLabel("Progress")
                        Text(summary.headline)
                            .font(Type.display(32))
                            .foregroundStyle(Color.ink)
                            .fixedSize(horizontal: false, vertical: true)
                            .accessibilityIdentifier("progressHeadline")
                    }
                    .padding(.top, 36)

                    if summary.groups.count > 1 {
                        groupPicker(summary).padding(.top, 22)
                    }

                    if summary.selected != nil {
                        scoreCard(summary).padding(.top, 22)

                        if let focus = summary.focus {
                            callout("The pattern", focus, color: .brickText).padding(.top, 16)
                        }
                        if let win = summary.win {
                            callout("Holding up", win, color: .fairwayText).padding(.top, 16)
                        }

                        if !summary.trends.isEmpty {
                            MicroLabel("Measurements over time")
                                .padding(.top, 34)
                                .padding(.bottom, 4)
                            ForEach(Array(summary.trends.enumerated()), id: \.element.id) { index, trend in
                                if index > 0 { Hairline() }
                                trendRow(trend)
                            }
                            Text("Each line runs oldest to newest against the green ideal band. A measurement is only called moving when the shift is bigger than its measurement error.")
                                .font(Type.ui(11.5))
                                .lineSpacing(3)
                                .foregroundStyle(Color.ink45)
                                .fixedSize(horizontal: false, vertical: true)
                                .padding(.top, 16)
                        }
                    }
                }
                .padding(.horizontal, 24)
                .padding(.top, 22)
                .padding(.bottom, 40)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("progressScreen")
        .task(id: swings.map(\.id)) { await load() }
    }

    // MARK: - Loading

    /// Reports are read off the main thread: each carries its pose tracks.
    private func load() async {
        guard previewReports == nil else { return }
        let sources = swings.map { (isSample: $0.isSample, file: $0.reportFileName) }
        let loadedReports = await Task.detached(priority: .userInitiated) {
            sources.compactMap { source -> SwingReport? in
                var report = source.isSample ? DemoData.load()?.report : SwingStore.loadReport(named: source.file)
                report?.frames = []     // trends need the numbers, not the tracks
                return report
            }
        }.value
        reports = loadedReports
    }

    // MARK: - Pieces

    private var header: some View {
        HStack {
            if let onBack {
                Button(action: onBack) {
                    HStack(spacing: 9) {
                        ZStack {
                            Circle().strokeBorder(Color.ink25, lineWidth: 1)
                            ChevronGlyph(pointsRight: false)
                                .stroke(Color.ink70, style: .init(lineWidth: 1.6, lineCap: .round, lineJoin: .round))
                                .frame(width: 6, height: 11)
                        }
                        .frame(width: 32, height: 32)
                        MicroLabel("Swings", color: .ink70)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(PressScaleStyle())
                .accessibilityIdentifier("progressBack")
            } else {
                Text("Swing Through")
                    .font(Type.display(23))
                    .foregroundStyle(Color.ink)
            }
            Spacer()
        }
    }

    private func title(_ group: ProgressSummary.Group, in summary: ProgressSummary) -> String {
        // Name the camera view only when the same club has swings from both.
        let bothViews = summary.groups.filter { $0.club == group.club }.count > 1
        return bothViews ? "\(group.club) · \(group.view == .faceOn ? "Face on" : "DTL")" : group.club
    }

    private func groupPicker(_ summary: ProgressSummary) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(summary.groups) { group in
                    let isSelected = group.id == summary.selected?.id
                    Button {
                        withAnimation(.spring(response: 0.38, dampingFraction: 0.85)) { selection = group }
                    } label: {
                        HStack(spacing: 6) {
                            Text(title(group, in: summary))
                                .font(Type.ui(12, .medium))
                            Text("\(group.swings)")
                                .font(Type.ui(11))
                                .opacity(0.6)
                        }
                        .foregroundStyle(isSelected ? Color.bone : Color.ink70)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                        .background(Capsule().fill(isSelected ? Color.ink : Color.sand))
                    }
                    .buttonStyle(PressScaleStyle())
                    .accessibilityLabel("\(title(group, in: summary)), \(group.swings) swings")
                    .accessibilityAddTraits(isSelected ? .isSelected : [])
                }
            }
        }
    }

    private func scoreCard(_ summary: ProgressSummary) -> some View {
        FloatCard(padding: 22) {
            VStack(alignment: .leading, spacing: 16) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 2) {
                        MicroLabel("Latest score")
                        if let latest = summary.latestScore {
                            HStack(alignment: .firstTextBaseline, spacing: 3) {
                                Text("\(latest)")
                                    .font(Type.display(52))
                                    .foregroundStyle(Color.ink)
                                Text("/100")
                                    .font(Type.display(18))
                                    .foregroundStyle(Color.ink25)
                            }
                        } else {
                            Text("Not scored yet")
                                .font(Type.display(26))
                                .foregroundStyle(Color.ink)
                                .padding(.top, 6)
                        }
                    }
                    Spacer()
                    VStack(alignment: .trailing, spacing: 8) {
                        stat("Swings", "\(summary.swingCount)")
                        if let best = summary.bestScore { stat("Best", "\(best)") }
                    }
                }
                if summary.scores.count >= 2 {
                    TrendChart(scores: Array(summary.scores.suffix(12)))
                        .frame(height: 84)
                        .accessibilityLabel("Score trend, \(summary.scores.count) scored swings")
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func stat(_ label: String, _ value: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            MicroLabel(label, color: .ink45, size: 9)
            Text(value)
                .font(Type.display(20))
                .foregroundStyle(Color.ink)
        }
        .accessibilityElement(children: .combine)
    }

    private func callout(_ label: String, _ text: String, color: Color) -> some View {
        FloatCard(padding: 20) {
            VStack(alignment: .leading, spacing: 8) {
                MicroLabel(label, color: color)
                Text(text)
                    .font(Type.ui(14))
                    .lineSpacing(4)
                    .foregroundStyle(Color.ink)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityElement(children: .combine)
    }

    private func trendRow(_ trend: ProgressSummary.MetricTrend) -> some View {
        HStack(alignment: .center, spacing: 14) {
            VStack(alignment: .leading, spacing: 5) {
                MicroLabel(trend.label)
                Text(trend.caption)
                    .font(Type.ui(11.5))
                    .foregroundStyle(color(for: trend.direction))
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 8)
            if trend.values.count >= 2 {
                MetricSparkline(values: Array(trend.values.suffix(12)), idealLow: trend.idealLow, idealHigh: trend.idealHigh)
                    .frame(width: 84, height: 34)
            }
            Text(trend.latestText)
                .font(Type.display(22))
                .foregroundStyle(Color.ink)
                .frame(minWidth: 58, alignment: .trailing)
        }
        .padding(.vertical, 15)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(trend.label), latest \(trend.latestText). \(trend.caption)")
        .accessibilityIdentifier("progressTrend")
    }

    private func color(for direction: ProgressSummary.Direction) -> Color {
        switch direction {
        case .improving, .inRange: .fairwayText
        case .slipping: .brickText
        case .steady, .tooFew: .ink45
        }
    }
}
