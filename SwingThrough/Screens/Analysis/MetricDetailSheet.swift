// The metric detail sheet: one measurement, explained. What it reads, how far to trust
// it, what it means for this swing, the drill for it, and how it has moved with this
// club. Lays out a MetricDetailContent — every word is decided (and tested) there.
import SwiftUI
import SwingKit

extension ReadingTone {
    var textColor: Color {
        switch self {
        case .good: .fairwayText
        case .edge: .amber
        case .fault: .brickText
        case .muted: .ink45
        }
    }

    var fillColor: Color {
        switch self {
        case .good: .fairway.opacity(0.22)
        case .edge: .amber.opacity(0.16)
        case .fault: .brick.opacity(0.12)
        case .muted: .sand
        }
    }

    var dotColor: Color {
        switch self {
        case .good: .fairwayDeep
        case .edge: .amber
        case .fault: .brick
        case .muted: .ink25
        }
    }
}

/// A small status capsule: "In range", "On the edge", "Above ideal", "Not measured".
struct StatusChip: View {
    let label: String
    let tone: ReadingTone

    var body: some View {
        Text(label.uppercased())
            .font(Type.ui(9.5, .bold))
            .tracking(1.4)
            .foregroundStyle(tone.textColor)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(Capsule().fill(tone.fillColor))
            .fixedSize()
    }
}

struct MetricDetailSheet: View {
    let content: MetricDetailContent
    let metric: MetricValue
    var reference: ReferenceLookup? = nil
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ZStack {
            Color.bone.ignoresSafeArea()
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 0) {
                    HStack {
                        MicroLabel(content.checkpoint ?? "Measurement")
                        Spacer()
                        Button {
                            dismiss()
                        } label: {
                            CrossGlyph().stroke(Color.ink45, style: .init(lineWidth: 1.6, lineCap: .round))
                                .frame(width: 11, height: 11)
                                .frame(width: 34, height: 34)
                                .background(Circle().strokeBorder(Color.ink08, lineWidth: 1))
                                .contentShape(Circle())
                        }
                        .buttonStyle(PressScaleStyle())
                        .accessibilityLabel("Close")
                        .accessibilityIdentifier("closeMetricDetail")
                    }

                    Text(content.title)
                        .font(Type.display(30))
                        .foregroundStyle(Color.ink)
                        .padding(.top, 22)
                        .accessibilityAddTraits(.isHeader)

                    reading.padding(.top, 14)

                    if content.valueText != nil {
                        MeterBar(m: metric, reference: reference)
                            .padding(.top, 20)
                        HStack {
                            Text(content.bandText)
                            Spacer()
                            if let referenceCaption = content.referenceCaption {
                                Text(referenceCaption).foregroundStyle(Color.pine)
                            }
                        }
                        .font(Type.ui(11.5))
                        .foregroundStyle(Color.ink45)
                        .padding(.top, 10)
                    }

                    Text(content.reading)
                        .font(Type.ui(15))
                        .lineSpacing(4.5)
                        .foregroundStyle(Color.ink)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.top, 24)
                        .accessibilityIdentifier("metricReading")

                    if let drill = content.drill {
                        drillCard(drill).padding(.top, 22)
                    }

                    if let trend = content.trend {
                        trendCard(trend).padding(.top, 22)
                    }

                    if let whatItIs = content.whatItIs {
                        section("What it measures", whatItIs).padding(.top, 30)
                    }
                    if let whyItMatters = content.whyItMatters {
                        section("Why it matters", whyItMatters).padding(.top, 24)
                    }
                    if content.errorNote != nil || content.caveat != nil {
                        VStack(alignment: .leading, spacing: 10) {
                            MicroLabel("How far to trust it")
                            if let errorNote = content.errorNote { note(errorNote) }
                            if let caveat = content.caveat { note(caveat) }
                        }
                        .padding(.top, 24)
                    }
                }
                .padding(.horizontal, 24)
                .padding(.top, 22)
                .padding(.bottom, 44)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("metricDetail")
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
    }

    // MARK: - Pieces

    private var reading: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            if let value = content.valueText {
                Text(value)
                    .font(Type.display(60))
                    .foregroundStyle(Color.ink)
                    .minimumScaleFactor(0.6)
                    .lineLimit(1)
                if let plusMinus = content.plusMinus {
                    Text(plusMinus)
                        .font(Type.ui(13))
                        .foregroundStyle(Color.ink45)
                        .accessibilityLabel("plus or minus \(plusMinus.dropFirst())")
                }
            }
            Spacer(minLength: 8)
            StatusChip(label: content.statusLabel, tone: content.tone)
        }
    }

    private func section(_ title: String, _ body: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            MicroLabel(title)
            note(body)
        }
    }

    private func note(_ text: String) -> some View {
        Text(text)
            .font(Type.ui(13.5))
            .lineSpacing(3.5)
            .foregroundStyle(Color.ink70)
            .fixedSize(horizontal: false, vertical: true)
    }

    private func drillCard(_ drill: Drill) -> some View {
        FloatCard(padding: 20) {
            VStack(alignment: .leading, spacing: 8) {
                MicroLabel("Drill", color: .fairwayText)
                Text(drill.name)
                    .font(Type.display(21))
                    .foregroundStyle(Color.ink)
                Text(drill.detail)
                    .font(Type.ui(13.5))
                    .lineSpacing(3.5)
                    .foregroundStyle(Color.ink70)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("metricDrill")
    }

    private func trendCard(_ trend: MetricDetailContent.Trend) -> some View {
        FloatCard(padding: 20) {
            VStack(alignment: .leading, spacing: 14) {
                MicroLabel("With this club")
                MetricSparkline(values: trend.values, idealLow: metric.idealLow, idealHigh: metric.idealHigh)
                    .frame(height: 64)
                Text(trend.caption)
                    .font(Type.ui(12))
                    .foregroundStyle(Color.ink45)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(trend.caption)
    }
}

// MARK: - Sparkline

/// A metric's readings over time (oldest left), drawn against its ideal band. The
/// vertical scale is fitted to the band and the readings together, so a reading's
/// distance from the band is always visible.
struct MetricSparkline: View {
    let values: [Double]
    let idealLow: Double
    let idealHigh: Double

    var body: some View {
        Canvas { ctx, size in
            guard !values.isEmpty else { return }
            let low = min(idealLow, values.min() ?? idealLow)
            let high = max(idealHigh, values.max() ?? idealHigh)
            let pad = max((high - low) * 0.18, 0.0001)
            let (lo, hi) = (low - pad, high + pad)
            func y(_ v: Double) -> CGFloat { size.height * CGFloat(1 - (v - lo) / (hi - lo)) }
            func x(_ i: Int) -> CGFloat {
                values.count > 1 ? 4 + (size.width - 8) * CGFloat(i) / CGFloat(values.count - 1) : size.width / 2
            }

            // Ideal band
            let band = CGRect(x: 0, y: y(idealHigh), width: size.width, height: max(1, y(idealLow) - y(idealHigh)))
            ctx.fill(Path(roundedRect: band, cornerRadius: 3), with: .color(.fairway.opacity(0.2)))

            if values.count > 1 {
                var path = Path()
                path.move(to: CGPoint(x: x(0), y: y(values[0])))
                for i in 1..<values.count { path.addLine(to: CGPoint(x: x(i), y: y(values[i]))) }
                ctx.stroke(path, with: .color(.ink45), style: .init(lineWidth: 1.4, lineCap: .round, lineJoin: .round))
            }
            for i in values.indices {
                let c = CGPoint(x: x(i), y: y(values[i]))
                let latest = i == values.count - 1
                let inBand = values[i] >= idealLow && values[i] <= idealHigh
                let r: CGFloat = latest ? 4 : 2.5
                ctx.fill(Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: 2 * r, height: 2 * r)),
                         with: .color(latest ? (inBand ? .fairwayDeep : .ink) : .ink25))
            }
        }
        .accessibilityHidden(true)
    }
}
