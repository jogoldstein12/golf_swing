// A round as one designed image: the score, then the card hole by hole with the
// traditional marks (circles under par, squares over). Built only from a
// RoundCardContent, so nothing but what the golfer typed and scored is in the picture.
import SwiftUI
import SwingKit

struct RoundCardView: View {
    let content: RoundCardContent

    static let width: CGFloat = 360
    static let minHeight: CGFloat = 450
    private static let padding: CGFloat = 24
    private static let labelWidth: CGFloat = 34
    private static let totalWidth: CGFloat = 34

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline) {
                HStack(spacing: 7) {
                    Circle().fill(Color.fairwayDeep).frame(width: 7, height: 7)
                    Text("Swing Through")
                        .font(Type.display(19))
                        .foregroundStyle(Color.ink)
                }
                Spacer()
                MicroLabel(content.dateText, color: .ink45, size: 9)
            }

            MicroLabel(content.progress, color: .ink45, size: 9)
                .padding(.top, 24)
            Text(content.title)
                .font(Type.display(28))
                .foregroundStyle(Color.ink)
                .lineLimit(2)
                .minimumScaleFactor(0.75)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 4)

            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Text(content.gross)
                    .font(Type.display(84))
                    .foregroundStyle(Color.ink)
                Text(content.toPar)
                    .font(Type.display(30))
                    .foregroundStyle(Color.ink45)
            }
            .padding(.top, -2)

            if !content.lines.isEmpty {
                Text(content.lines.joined(separator: " · "))
                    .font(Type.ui(13, .medium))
                    .foregroundStyle(Color.ink70)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
            }

            VStack(spacing: 14) {
                ForEach(content.rows) { row in
                    cardRow(row)
                }
            }
            .padding(.top, 20)

            Spacer(minLength: 16)

            if let stats = content.statsLine {
                Text(stats)
                    .font(Type.ui(11.5))
                    .foregroundStyle(Color.ink70)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }

            MicroLabel(content.footer, color: .ink25, size: 8)
                .padding(.top, 10)
        }
        .padding(Self.padding)
        .frame(width: Self.width, alignment: .topLeading)
        .frame(minHeight: Self.minHeight, alignment: .topLeading)
        .fixedSize(horizontal: false, vertical: true)
        .background(Color.bone)
    }

    // MARK: - One row of the card

    private func cardRow(_ row: RoundCardContent.Row) -> some View {
        VStack(spacing: 0) {
            Hairline()
            line("Hole", cells: row.cells, total: row.label, strongTotal: false) { cell in
                Text("\(cell.id)")
                    .font(Type.ui(9.5, .bold))
                    .foregroundStyle(Color.ink45)
            }
            .padding(.vertical, 6)
            Hairline()
            line("Par", cells: row.cells, total: "\(row.par)", strongTotal: false) { cell in
                Text("\(cell.par)")
                    .font(Type.ui(10.5))
                    .foregroundStyle(Color.ink45)
            }
            .padding(.top, 6)
            .padding(.bottom, 3)
            line("Score", cells: row.cells, total: row.gross.map { "\($0)" } ?? "–", strongTotal: true) { cell in
                ScoreMark(cell: cell)
            }
            .padding(.bottom, 7)
            Hairline()
        }
    }

    /// A label, one column per hole (always nine wide, so a short row still lines up
    /// under a full one), and the row total.
    private func line<Item: View>(_ label: String, cells: [RoundCardContent.Cell], total: String, strongTotal: Bool,
                                  @ViewBuilder item: @escaping (RoundCardContent.Cell) -> Item) -> some View {
        HStack(spacing: 0) {
            MicroLabel(label, color: .ink45, size: 7.5)
                .frame(width: Self.labelWidth, alignment: .leading)
            ForEach(0..<RoundCardContent.holesPerRow, id: \.self) { index in
                ZStack {
                    if index < cells.count {
                        item(cells[index])
                    }
                }
                .frame(maxWidth: .infinity)
            }
            Text(strongTotal ? total : total.uppercased())
                .font(strongTotal ? Type.display(19) : Type.ui(9.5, .bold))
                .foregroundStyle(strongTotal ? Color.ink : Color.ink45)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .frame(width: Self.totalWidth, alignment: .trailing)
        }
    }

    /// Renders the card to a bitmap. nil only if the system can't allocate the image.
    @MainActor
    static func render(_ content: RoundCardContent, scale: CGFloat = 3) -> UIImage? {
        let renderer = ImageRenderer(content: RoundCardView(content: content))
        renderer.scale = scale
        renderer.isOpaque = true
        return renderer.uiImage
    }
}

/// One hole's score with its mark: a circle for a birdie, two for an eagle or better, a
/// square for a bogey, two for a double or worse. Par is bare; an unplayed hole is a dot.
private struct ScoreMark: View {
    let cell: RoundCardContent.Cell

    private static let box: CGFloat = 25

    var body: some View {
        ZStack {
            switch cell.mark {
            case .eagle:
                Circle().strokeBorder(Color.fairwayText, lineWidth: 1)
                Circle().strokeBorder(Color.fairwayText, lineWidth: 1).padding(3)
            case .birdie:
                Circle().strokeBorder(Color.fairwayText, lineWidth: 1).padding(1.5)
            case .bogey:
                Rectangle().strokeBorder(Color.ink45, lineWidth: 1).padding(1.5)
            case .double:
                Rectangle().strokeBorder(Color.brickText, lineWidth: 1)
                Rectangle().strokeBorder(Color.brickText, lineWidth: 1).padding(3)
            case .par, .notPlayed:
                EmptyView()
            }
            Text(cell.gross.map { "\($0)" } ?? "·")
                .font(Type.display(cell.gross.map { $0 > 9 } == true ? 13 : 16))
                .foregroundStyle(cell.gross == nil ? Color.ink25 : Color.ink)
        }
        .frame(width: Self.box, height: Self.box)
    }
}

/// Preview + share for a round. The only thing that leaves the app is the rendered image.
struct RoundShareSheet: View {
    let content: RoundCardContent

    var body: some View {
        ShareImageSheet(
            title: "Share this round",
            previewTitle: "Swing Through · \(content.title)",
            note: "Image only: the course name, date and scores you entered. No location is included.",
            summary: content.accessibilitySummary,
            initialAspect: RoundCardView.width / RoundCardView.minHeight,
            previewWidth: RoundCardView.width * 0.86,
            render: { RoundCardView.render(content) })
    }
}
