// "Your game": scoring, tee shots, greens, putting and where strokes go, across the saved
// rounds. Every word and number comes from GameSummary (pure, tested); this file only
// lays them out. A figure with nothing behind it shows a dash and how to fill it in.
import SwiftUI
import SwingKit

struct GameStatsScreen: View {
    let rounds: [SavedRound]
    var onClose: (() -> Void)? = nil

    @State private var window: GameWindow = .all

    var body: some View {
        let summary = GameSummary.make(rounds, window: window)
        let windows = GameWindow.available(for: rounds)
        ZStack {
            Color.bone.grain().ignoresSafeArea()
            StatusBarScrim().zIndex(1)
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 0) {
                    header

                    VStack(alignment: .leading, spacing: 8) {
                        MicroLabel("On the course")
                        Text("Your game")
                            .font(Type.display(32))
                            .foregroundStyle(Color.ink)
                            .accessibilityAddTraits(.isHeader)
                            .accessibilityIdentifier("gameTitle")
                        if !summary.isEmpty {
                            Text(summary.basis)
                                .font(Type.ui(13))
                                .foregroundStyle(Color.ink45)
                                .accessibilityIdentifier("gameBasis")
                        }
                    }
                    .padding(.top, 36)

                    if !windows.isEmpty {
                        windowChips(windows).padding(.top, 18)
                    }

                    if summary.isEmpty {
                        emptyCard.padding(.top, 22)
                    } else {
                        scoringCard(summary).padding(.top, 22)
                        section("Off the tee") { fairwayCard(summary.fairways) }
                        section("Greens and putting") { tileGrid(summary.tiles) }
                        if !summary.byPar.isEmpty {
                            section("Scoring by par") { parCard(summary) }
                        }
                        if !summary.finishes.isEmpty {
                            section("How holes finish") { finishCard(summary.finishes) }
                        }
                        if !summary.leaks.isEmpty {
                            section("Where strokes go") { leakCard(summary) }
                        }
                        Text(GameSummary.footnote)
                            .font(Type.ui(11.5))
                            .lineSpacing(3)
                            .foregroundStyle(Color.ink45)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.top, 26)
                    }
                }
                .padding(.horizontal, 24)
                .padding(.top, 22)
                .padding(.bottom, 40)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("gameScreen")
    }

    // MARK: - Chrome

    private var header: some View {
        HStack {
            if let onClose {
                Button(action: onClose) {
                    HStack(spacing: 9) {
                        ZStack {
                            Circle().strokeBorder(Color.ink25, lineWidth: 1)
                            ChevronGlyph(pointsRight: false)
                                .stroke(Color.ink70, style: .init(lineWidth: 1.6, lineCap: .round, lineJoin: .round))
                                .frame(width: 6, height: 11)
                        }
                        .frame(width: 32, height: 32)
                        MicroLabel("Rounds", color: .ink70)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(PressScaleStyle())
                .accessibilityIdentifier("gameBack")
            } else {
                Text("Swing Through")
                    .font(Type.display(23))
                    .foregroundStyle(Color.ink)
            }
            Spacer()
        }
    }

    private func windowChips(_ windows: [GameWindow]) -> some View {
        HStack(spacing: 8) {
            ForEach(windows) { choice in
                let selected = choice == window
                Button {
                    window = choice
                } label: {
                    Text(choice.label)
                        .font(Type.ui(12.5, .medium))
                        .foregroundStyle(selected ? Color.bone : Color.ink70)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                        .background {
                            if selected {
                                Capsule().fill(Color.ink)
                            } else {
                                Capsule().strokeBorder(Color.ink25, lineWidth: 1)
                            }
                        }
                        .contentShape(Capsule())
                }
                .buttonStyle(PressScaleStyle())
                .accessibilityIdentifier("gameWindow_\(choice.rawValue)")
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
    }

    private func section<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            MicroLabel(title)
            content()
        }
        .padding(.top, 30)
    }

    private var emptyCard: some View {
        FloatCard(padding: 22) {
            VStack(alignment: .leading, spacing: 10) {
                Text(GameSummary.emptyTitle)
                    .font(Type.display(26))
                    .foregroundStyle(Color.ink)
                Text(GameSummary.emptyMessage)
                    .font(Type.ui(13.5))
                    .lineSpacing(3.5)
                    .foregroundStyle(Color.ink70)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("gameEmpty")
    }

    // MARK: - Scoring

    private func scoringCard(_ summary: GameSummary) -> some View {
        FloatCard(padding: 22) {
            VStack(alignment: .leading, spacing: 10) {
                MicroLabel("Scoring average")
                if let scoring = summary.scoring {
                    HStack(alignment: .firstTextBaseline, spacing: 12) {
                        Text(scoring.average)
                            .font(Type.display(56))
                            .foregroundStyle(Color.ink)
                            .accessibilityIdentifier("scoringAverage")
                        Text(scoring.toPar)
                            .font(Type.ui(14, .medium))
                            .foregroundStyle(Color.ink70)
                    }
                    Text(scoring.detail)
                        .font(Type.ui(13))
                        .foregroundStyle(Color.ink45)
                    if scoring.trend.count > 1 {
                        RoundTrend(points: scoring.trend)
                            .frame(height: 92)
                            .padding(.top, 8)
                            .accessibilityHidden(true)
                    }
                    if let line = scoring.latestLine {
                        Text(line)
                            .font(Type.ui(13.5))
                            .lineSpacing(3.5)
                            .foregroundStyle(Color.ink70)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.top, 2)
                    }
                } else {
                    Text("Not yet")
                        .font(Type.display(30))
                        .foregroundStyle(Color.ink)
                        .padding(.top, 2)
                    if let hint = summary.scoringHint {
                        Text(hint)
                            .font(Type.ui(13.5))
                            .lineSpacing(3.5)
                            .foregroundStyle(Color.ink70)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("scoringCard")
    }

    // MARK: - Fairways

    private func fairwayCard(_ fairways: GameSummary.Fairways) -> some View {
        FloatCard(padding: 22) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .firstTextBaseline) {
                    MicroLabel("Fairways hit")
                    Spacer()
                    if fairways.early { earlyTag }
                }
                Text(fairways.value ?? "–")
                    .font(Type.display(44))
                    .foregroundStyle(fairways.value == nil ? Color.ink25 : Color.ink)
                    .accessibilityIdentifier("fairwaysValue")
                Text(fairways.detail)
                    .font(Type.ui(13))
                    .foregroundStyle(Color.ink45)
                    .fixedSize(horizontal: false, vertical: true)
                if fairways.value != nil {
                    FairwayBar(left: fairways.left, hit: fairways.hit, right: fairways.right)
                        .padding(.top, 8)
                }
                if let line = fairways.missLine {
                    Text(line)
                        .font(Type.ui(13.5))
                        .lineSpacing(3.5)
                        .foregroundStyle(Color.ink70)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.top, 2)
                        .accessibilityIdentifier("fairwayMissLine")
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("fairwayCard")
    }

    private var earlyTag: some View {
        MicroLabel("Early read", color: .ink45, size: 8.5)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(Capsule().strokeBorder(Color.ink25, lineWidth: 1))
    }

    // MARK: - Tiles

    /// Two tiles to a row. Each row is as tall as its taller tile, so a detail line that
    /// wraps in one tile never leaves its neighbour ending a few points short.
    private func tileGrid(_ tiles: [GameSummary.Tile]) -> some View {
        let rows = stride(from: 0, to: tiles.count, by: 2).map { Array(tiles[$0..<min($0 + 2, tiles.count)]) }
        return VStack(spacing: 12) {
            ForEach(rows.indices, id: \.self) { index in
                HStack(alignment: .top, spacing: 12) {
                    ForEach(rows[index]) { tile in
                        self.tile(tile)
                    }
                    if rows[index].count == 1 {
                        Color.clear.frame(maxWidth: .infinity).frame(height: 1)
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func tile(_ tile: GameSummary.Tile) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            MicroLabel(tile.label, color: .ink45, size: 9)
                .fixedSize(horizontal: false, vertical: true)
            Text(tile.value ?? "–")
                .font(Type.display(34))
                .foregroundStyle(tile.value == nil ? Color.ink25 : Color.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Text(tile.detail)
                .font(Type.ui(12))
                .lineSpacing(2.5)
                .foregroundStyle(Color.ink45)
                .fixedSize(horizontal: false, vertical: true)
            if tile.early { earlyTag }
        }
        .padding(18)
        .frame(maxWidth: .infinity, minHeight: 138, maxHeight: .infinity, alignment: .topLeading)
        .background(RoundedRectangle(cornerRadius: Radius.card, style: .continuous).fill(Color.paper))
        .floatShadow()
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("gameTile_\(tile.id)")
    }

    // MARK: - By par

    private func parCard(_ summary: GameSummary) -> some View {
        FloatCard(padding: 22) {
            VStack(alignment: .leading, spacing: 14) {
                ForEach(summary.byPar) { line in
                    barRow(title: line.label, detail: line.detail, value: line.value,
                           unit: "a hole", fraction: line.fraction, color: .ink)
                }
                if let line = summary.parLine {
                    Text(line)
                        .font(Type.ui(13.5))
                        .lineSpacing(3.5)
                        .foregroundStyle(Color.ink70)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("parLine")
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("parCard")
    }

    /// A labelled bar: title and detail on the left, the figure on the right, the bar below.
    private func barRow(title: String, detail: String, value: String, unit: String,
                        fraction: Double, color: Color) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(title)
                    .font(Type.display(18))
                    .foregroundStyle(Color.ink)
                Spacer(minLength: 8)
                Text(value)
                    .font(Type.display(20))
                    .foregroundStyle(Color.ink)
                Text(unit)
                    .font(Type.ui(11.5))
                    .foregroundStyle(Color.ink45)
            }
            GeometryReader { proxy in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.ink08)
                    Capsule().fill(color)
                        .frame(width: max(fraction > 0 ? 5 : 0, proxy.size.width * fraction))
                }
            }
            .frame(height: 5)
            Text(detail)
                .font(Type.ui(11.5))
                .foregroundStyle(Color.ink45)
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
    }

    // MARK: - Finishes

    private func finishColor(_ kind: GameSummary.Slice.Kind) -> Color {
        switch kind {
        case .birdie: return .fairwayDeep
        case .par: return .pine
        case .bogey: return .amber
        case .double: return .brick
        }
    }

    private func finishCard(_ slices: [GameSummary.Slice]) -> some View {
        FloatCard(padding: 22) {
            VStack(alignment: .leading, spacing: 16) {
                GeometryReader { proxy in
                    let gap: CGFloat = 2
                    let shown = slices.filter { $0.count > 0 }
                    let room = proxy.size.width - gap * CGFloat(max(shown.count - 1, 0))
                    HStack(spacing: gap) {
                        ForEach(shown) { slice in
                            Rectangle()
                                .fill(finishColor(slice.kind))
                                .frame(width: max(2, room * slice.fraction))
                        }
                    }
                }
                .frame(height: 12)
                .clipShape(Capsule())
                .accessibilityHidden(true)

                VStack(spacing: 10) {
                    ForEach(slices) { slice in
                        HStack(spacing: 10) {
                            Circle().fill(finishColor(slice.kind)).frame(width: 8, height: 8)
                            Text(slice.label)
                                .font(Type.ui(13.5))
                                .foregroundStyle(Color.ink)
                            Spacer(minLength: 8)
                            Text("\(slice.count)")
                                .font(Type.ui(13))
                                .foregroundStyle(Color.ink45)
                            Text(slice.percent)
                                .font(Type.ui(13.5, .medium))
                                .foregroundStyle(Color.ink)
                                .frame(width: 44, alignment: .trailing)
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("finishCard")
    }

    // MARK: - Leaks

    private func leakCard(_ summary: GameSummary) -> some View {
        FloatCard(padding: 22) {
            VStack(alignment: .leading, spacing: 14) {
                if let line = summary.leakLine {
                    Text(line)
                        .font(Type.display(19))
                        .lineSpacing(3)
                        .foregroundStyle(Color.ink)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("leakLine")
                    Hairline()
                }
                ForEach(Array(summary.leaks.enumerated()), id: \.element.id) { index, leak in
                    barRow(title: leak.title, detail: leak.detail, value: leak.value,
                           unit: "a round", fraction: leak.fraction, color: index == 0 ? .brick : .ink)
                }
                Text(GameSummary.leakNote)
                    .font(Type.ui(11.5))
                    .lineSpacing(3)
                    .foregroundStyle(Color.ink45)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("leakCard")
    }
}

// MARK: - Round trend (full rounds, oldest to latest, each labelled with its score)

private struct RoundTrend: View {
    let points: [GameSummary.TrendPoint]

    var body: some View {
        GeometryReader { proxy in
            let size = proxy.size
            // Room above the highest dot for its label, and at the sides for the end labels.
            let top: CGFloat = 24, bottom: CGFloat = 8, side: CGFloat = 12
            let step = points.count > 1 ? (size.width - 2 * side) / CGFloat(points.count - 1) : 0
            let position: (Int) -> CGPoint = { index in
                CGPoint(x: side + CGFloat(index) * step,
                        y: top + (size.height - top - bottom) * (1 - points[index].fraction))
            }
            ZStack(alignment: .topLeading) {
                Path { path in
                    for index in points.indices {
                        if index == 0 { path.move(to: position(index)) } else { path.addLine(to: position(index)) }
                    }
                }
                .stroke(Color.ink45, style: .init(lineWidth: 1.6, lineCap: .round, lineJoin: .round))

                ForEach(points) { point in
                    let centre = position(point.id)
                    Circle()
                        .fill(point.isLatest ? Color.fairwayDeep : Color.ink)
                        .frame(width: point.isLatest ? 9 : 6, height: point.isLatest ? 9 : 6)
                        .position(centre)
                    Text("\(point.gross)")
                        .font(Type.ui(11, point.isLatest ? .bold : .medium))
                        .foregroundStyle(point.isLatest ? Color.ink : Color.ink45)
                        .fixedSize()
                        .position(x: centre.x, y: centre.y - 14)
                }
            }
        }
    }
}

// MARK: - Fairway bar (left misses, fairways hit, right misses)

private struct FairwayBar: View {
    let left: Int
    let hit: Int
    let right: Int

    var body: some View {
        let total = max(left + hit + right, 1)
        VStack(spacing: 7) {
            GeometryReader { proxy in
                let gap: CGFloat = 2
                let parts = [left, hit, right]
                let shown = parts.filter { $0 > 0 }.count
                let room = proxy.size.width - gap * CGFloat(max(shown - 1, 0))
                HStack(spacing: gap) {
                    ForEach(Array(parts.enumerated()), id: \.offset) { index, count in
                        if count > 0 {
                            Rectangle()
                                .fill(index == 1 ? Color.fairwayDeep : Color.ink25)
                                .frame(width: max(2, room * CGFloat(count) / CGFloat(total)))
                        }
                    }
                }
            }
            .frame(height: 12)
            .clipShape(Capsule())

            HStack {
                MicroLabel("Left \(left)", color: .ink45, size: 9)
                Spacer()
                MicroLabel("Hit \(hit)", color: .fairwayText, size: 9)
                Spacer()
                MicroLabel("Right \(right)", color: .ink45, size: 9)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(left) missed left, \(hit) hit, \(right) missed right")
    }
}
