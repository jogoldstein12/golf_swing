// The scorecard: one hole at a time with big steppers, a strip to jump between holes,
// and running totals. Every tap goes through SavedRound's tested editing rules and is
// saved as it happens, so a round survives the app being closed mid-hole.
import SwiftUI
import SwingKit

struct ScorecardScreen: View {
    let store: RoundStore
    let roundID: UUID
    var onClose: () -> Void = {}

    @State private var holeNumber: Int
    @State private var showCardDetails = false
    @State private var showShare = false

    init(store: RoundStore, roundID: UUID, onClose: @escaping () -> Void = {}) {
        self.store = store
        self.roundID = roundID
        self.onClose = onClose
        let round = store.round(roundID)
        _holeNumber = State(initialValue: round?.firstUnplayedHole ?? round?.card.first?.number ?? 1)
    }

    var body: some View {
        ZStack {
            Color.bone.grain().ignoresSafeArea()
            StatusBarScrim().zIndex(1)
            if let round = store.round(roundID) {
                ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 0) {
                        header(round)
                        holeStrip(round).padding(.top, 22)
                        holeCard(round).padding(.top, 18)
                        pager(round).padding(.top, 16)
                        totals(round).padding(.top, 22)
                    }
                    .padding(.horizontal, 24)
                    .padding(.top, 22)
                    .padding(.bottom, 40)
                }
            } else {
                VStack(spacing: 16) {
                    Text("This round is no longer here.")
                        .font(Type.display(22))
                        .foregroundStyle(Color.ink)
                    Button("Close", action: onClose)
                        .font(Type.ui(14, .medium))
                        .tint(Color.ink70)
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("scorecard")
        .sheet(isPresented: $showShare) {
            if let round = store.round(roundID),
               let content = RoundCardContent.make(
                round, dateText: round.date.formatted(.dateTime.day().month(.wide).year())) {
                RoundShareSheet(content: content)
            }
        }
    }

    private func edit(_ change: (inout SavedRound) -> Void) {
        store.update(roundID, change)
    }

    // MARK: - Header

    private func header(_ round: SavedRound) -> some View {
        let summary = ScorecardSummary.make(round)
        return HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 6) {
                MicroLabel(summary.progress)
                Text(round.title)
                    .font(Type.display(26))
                    .foregroundStyle(Color.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            Spacer(minLength: 12)
            if round.score.holesPlayed > 0 {
                Button {
                    showShare = true
                } label: {
                    ShareGlyph()
                        .stroke(Color.ink70, style: .init(lineWidth: 1.5, lineCap: .round, lineJoin: .round))
                        .frame(width: 12, height: 13)
                        .frame(width: 34, height: 34)
                        .background(Circle().strokeBorder(Color.ink25, lineWidth: 1))
                        .contentShape(Circle())
                }
                .buttonStyle(PressScaleStyle())
                .accessibilityLabel("Share this round")
                .accessibilityIdentifier("shareRound")
            }
            Button(action: onClose) {
                Text("Done")
                    .font(Type.ui(13, .medium))
                    .foregroundStyle(Color.ink70)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 9)
                    .background(Capsule().strokeBorder(Color.ink25, lineWidth: 1))
                    .contentShape(Capsule())
            }
            .buttonStyle(PressScaleStyle())
            .accessibilityIdentifier("closeScorecard")
        }
    }

    // MARK: - Hole strip

    private func holeStrip(_ round: SavedRound) -> some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(round.card, id: \.number) { hole in
                        holeChip(hole, in: round).id(hole.number)
                    }
                }
                .padding(.vertical, 2)
            }
            .onChange(of: holeNumber) { _, new in
                withAnimation(.spring(response: 0.4, dampingFraction: 0.9)) {
                    proxy.scrollTo(new, anchor: .center)
                }
            }
            .onAppear { proxy.scrollTo(holeNumber, anchor: .center) }
        }
    }

    private func holeChip(_ hole: HoleSpec, in round: SavedRound) -> some View {
        let isSelected = hole.number == holeNumber
        let gross = round.entries[hole.number]?.gross ?? 0
        return Button {
            holeNumber = hole.number
        } label: {
            VStack(spacing: 3) {
                Text("\(hole.number)")
                    .font(Type.ui(9.5, .medium))
                    .foregroundStyle(isSelected ? Color.bone.opacity(0.7) : Color.ink45)
                Text(gross > 0 ? "\(gross)" : "·")
                    .font(Type.display(18))
                    .foregroundStyle(isSelected ? Color.bone : (gross > 0 ? chipColor(gross - hole.par) : Color.ink25))
            }
            .frame(width: 38, height: 48)
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(isSelected ? Color.ink : Color.sand))
        }
        .buttonStyle(PressScaleStyle())
        .accessibilityLabel(gross > 0 ? "Hole \(hole.number), \(gross)" : "Hole \(hole.number), not played")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityIdentifier("holeChip")
    }

    private func chipColor(_ toPar: Int) -> Color {
        toPar < 0 ? .fairwayText : (toPar > 1 ? .brickText : .ink)
    }

    // MARK: - Hole card

    private func holeCard(_ round: SavedRound) -> some View {
        let hole = round.hole(holeNumber)
        let entry = round.entries[holeNumber]
        let gross = entry?.gross ?? 0
        let par = hole?.par ?? 4
        return FloatCard(padding: 22) {
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .firstTextBaseline) {
                    Text("Hole \(holeNumber)")
                        .font(Type.display(24))
                        .foregroundStyle(Color.ink)
                        .accessibilityIdentifier("holeTitle")
                    Spacer()
                    MicroLabel(gross > 0 ? ScoreName.name(gross: gross, par: par) : "Not played",
                               color: gross > 0 ? chipColor(gross - par).opacity(0.9) : .ink45)
                        .accessibilityIdentifier("scoreName")
                }
                Text(round.holeLine(holeNumber))
                    .font(Type.ui(12))
                    .foregroundStyle(Color.ink45)
                    .padding(.top, 5)

                HStack(alignment: .center) {
                    stepButton(plus: false, identifier: "scoreMinus", label: "One stroke fewer") {
                        edit { $0.adjustGross(hole: holeNumber, by: -1) }
                    }
                    Spacer()
                    Text(gross > 0 ? "\(gross)" : "–")
                        .font(Type.display(84))
                        .foregroundStyle(gross > 0 ? Color.ink : Color.ink25)
                        .contentTransition(.numericText())
                        .accessibilityLabel(gross > 0 ? "\(gross) strokes" : "No score yet")
                        .accessibilityIdentifier("holeGross")
                    Spacer()
                    stepButton(plus: true, identifier: "scorePlus", label: "One stroke more") {
                        edit { $0.adjustGross(hole: holeNumber, by: 1) }
                    }
                }
                .padding(.top, 10)

                if gross > 0 {
                    Hairline().padding(.top, 8)
                    counterRow("Putts", value: entry?.putts.map { "\($0)" } ?? "–", identifier: "putts") { delta in
                        edit { $0.adjustPutts(hole: holeNumber, by: delta) }
                    }
                    if par > 3 {
                        Hairline()
                        fairwayRow(entry?.fairway)
                    }
                    Hairline()
                    counterRow("Penalties", value: "\(entry?.penalties ?? 0)", identifier: "penalties") { delta in
                        edit { $0.adjustPenalties(hole: holeNumber, by: delta) }
                    }
                }

                Hairline().padding(.top, gross > 0 ? 0 : 8)
                cardDetails(round, par: par, strokeIndex: hole?.strokeIndex ?? 1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .animation(.spring(response: 0.34, dampingFraction: 0.86), value: gross)
    }

    private func stepButton(plus: Bool, identifier: String, label: String,
                            size: CGFloat = 58, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            ZStack {
                Circle().fill(plus ? Color.ink : Color.sand)
                StepGlyph(plus: plus)
                    .stroke(plus ? Color.bone : Color.ink, style: .init(lineWidth: 1.8, lineCap: .round))
                    .frame(width: size * 0.3, height: size * 0.3)
            }
            .frame(width: size, height: size)
            .contentShape(Circle())
        }
        .buttonStyle(PressScaleStyle())
        .accessibilityLabel(label)
        .accessibilityIdentifier(identifier)
    }

    private func counterRow(_ label: String, value: String, identifier: String,
                            change: @escaping (Int) -> Void) -> some View {
        HStack(spacing: 14) {
            Text(label)
                .font(Type.ui(14))
                .foregroundStyle(Color.ink70)
            Spacer()
            stepButton(plus: false, identifier: identifier + "Minus", label: "Fewer \(label.lowercased())", size: 34) {
                change(-1)
            }
            Text(value)
                .font(Type.display(24))
                .foregroundStyle(Color.ink)
                .frame(minWidth: 26)
                .accessibilityIdentifier(identifier + "Value")
            stepButton(plus: true, identifier: identifier + "Plus", label: "More \(label.lowercased())", size: 34) {
                change(1)
            }
        }
        .padding(.vertical, 11)
    }

    private func fairwayRow(_ current: FairwayResult?) -> some View {
        HStack(spacing: 8) {
            Text("Fairway")
                .font(Type.ui(14))
                .foregroundStyle(Color.ink70)
            Spacer()
            choiceChip("Left", selected: current == .left) { edit { $0.toggleFairway(hole: holeNumber, .left) } }
            choiceChip("Hit", selected: current == .hit) { edit { $0.toggleFairway(hole: holeNumber, .hit) } }
            choiceChip("Right", selected: current == .right) { edit { $0.toggleFairway(hole: holeNumber, .right) } }
        }
        .padding(.vertical, 11)
    }

    private func choiceChip(_ title: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(Type.ui(12.5, .medium))
                .foregroundStyle(selected ? Color.bone : Color.ink70)
                .padding(.horizontal, 13)
                .padding(.vertical, 8)
                .background(Capsule().fill(selected ? Color.ink : Color.sand))
        }
        .buttonStyle(PressScaleStyle())
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    /// Par and stroke index for this hole, tucked away: most rounds never need them.
    private func cardDetails(_ round: SavedRound, par: Int, strokeIndex: Int) -> some View {
        DisclosureGroup(isExpanded: $showCardDetails) {
            VStack(spacing: 0) {
                HStack(spacing: 8) {
                    Text("Par")
                        .font(Type.ui(14))
                        .foregroundStyle(Color.ink70)
                    Spacer()
                    ForEach([3, 4, 5], id: \.self) { value in
                        choiceChip("\(value)", selected: par == value) {
                            edit { $0.setPar(hole: holeNumber, to: value) }
                        }
                    }
                }
                .padding(.vertical, 11)
                Hairline()
                counterRow("Stroke index", value: "\(strokeIndex)", identifier: "strokeIndex") { delta in
                    edit { $0.setStrokeIndex(hole: holeNumber, to: strokeIndex + delta) }
                }
                Text("Stroke index ranks the holes from hardest (1) to easiest. It decides where handicap strokes fall. Changing one swaps it with the hole that had that number.")
                    .font(Type.ui(11.5))
                    .lineSpacing(3)
                    .foregroundStyle(Color.ink45)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        } label: {
            MicroLabel("This hole on the card")
        }
        .tint(.ink45)
        .padding(.top, 12)
        .accessibilityIdentifier("cardDetails")
    }

    // MARK: - Pager

    private func pager(_ round: SavedRound) -> some View {
        let numbers = round.card.map(\.number)
        let index = numbers.firstIndex(of: holeNumber) ?? 0
        return HStack(spacing: 12) {
            pagerButton("Previous", identifier: "prevHole", enabled: index > 0, filled: false) {
                holeNumber = numbers[index - 1]
            }
            pagerButton(index < numbers.count - 1 ? "Next hole" : "Finish", identifier: "nextHole",
                        enabled: true, filled: true) {
                if index < numbers.count - 1 {
                    holeNumber = numbers[index + 1]
                } else {
                    onClose()
                }
            }
        }
    }

    private func pagerButton(_ title: String, identifier: String, enabled: Bool, filled: Bool,
                             action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(Type.ui(14, .medium))
                .foregroundStyle(filled ? Color.bone : Color.ink70)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 15)
                .background(
                    Capsule().fill(filled ? Color.ink : Color.clear)
                )
                .overlay(Capsule().strokeBorder(filled ? Color.clear : Color.ink25, lineWidth: 1))
                .contentShape(Capsule())
        }
        .buttonStyle(PressScaleStyle())
        .disabled(!enabled)
        .opacity(enabled ? 1 : 0.35)
        .accessibilityIdentifier(identifier)
    }

    // MARK: - Totals

    private func totals(_ round: SavedRound) -> some View {
        let summary = ScorecardSummary.make(round)
        return FloatCard(padding: 22) {
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Text(summary.gross)
                        .font(Type.display(48))
                        .foregroundStyle(Color.ink)
                        .accessibilityIdentifier("roundGross")
                    if let toPar = summary.toPar {
                        Text(toPar)
                            .font(Type.display(22))
                            .foregroundStyle(Color.ink45)
                            .accessibilityIdentifier("roundToPar")
                    }
                    Spacer()
                    MicroLabel(summary.progress)
                }
                if let net = summary.net { line(net, strong: true) }
                if let points = summary.points { line(points, strong: true) }
                if let nines = summary.nines { line(nines, strong: false) }
                if !summary.stats.isEmpty { line(summary.stats.joined(separator: " · "), strong: false) }
                Hairline()
                Text(summary.handicapLine)
                    .font(Type.ui(11.5))
                    .lineSpacing(3)
                    .foregroundStyle(Color.ink45)
                    .fixedSize(horizontal: false, vertical: true)
                if let differential = round.differential {
                    Text("Score differential " + String(format: "%.1f", differential) + ". This round counts toward your handicap estimate.")
                        .font(Type.ui(11.5))
                        .lineSpacing(3)
                        .foregroundStyle(Color.fairwayText)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("roundDifferential")
                } else if let reason = round.notCountedReason {
                    Text(reason)
                        .font(Type.ui(11.5))
                        .lineSpacing(3)
                        .foregroundStyle(Color.ink45)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("roundTotals")
    }

    private func line(_ text: String, strong: Bool) -> some View {
        Text(text)
            .font(Type.ui(strong ? 14 : 12.5, strong ? .medium : .regular))
            .foregroundStyle(strong ? Color.ink : Color.ink70)
            .fixedSize(horizontal: false, vertical: true)
    }
}

/// A plus or a minus, in the app's line voice.
struct StepGlyph: Shape {
    var plus: Bool

    func path(in r: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: r.minX, y: r.midY))
        p.addLine(to: CGPoint(x: r.maxX, y: r.midY))
        if plus {
            p.move(to: CGPoint(x: r.midX, y: r.minY))
            p.addLine(to: CGPoint(x: r.midX, y: r.maxY))
        }
        return p
    }
}
