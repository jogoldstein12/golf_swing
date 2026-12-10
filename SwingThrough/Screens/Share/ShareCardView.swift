// The share card: one swing as a single designed image. Built only from a
// ShareCardContent — strings derived from measurements — so nothing from the video, the
// pose tracks or the phone's location can end up in the picture.
import SwiftUI
import SwingKit

/// The card itself, at a fixed 4:5 portrait size so the rendered image is deterministic.
struct ShareCardView: View {
    let content: ShareCardContent

    static let size = CGSize(width: 360, height: 450)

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

            MicroLabel("\(content.club) · \(content.viewText)", color: .ink45, size: 9)
                .padding(.top, 26)

            if let score = content.score {
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text(score)
                        .font(Type.display(92))
                        .foregroundStyle(Color.ink)
                    Text("/100")
                        .font(Type.display(24))
                        .foregroundStyle(Color.ink25)
                }
                .padding(.top, -4)
            } else {
                Text("Not scored")
                    .font(Type.display(44))
                    .foregroundStyle(Color.ink)
                    .padding(.top, 8)
            }

            Text(content.headline)
                .font(Type.displayItalic(20))
                .foregroundStyle(Color.ink70)
                .lineSpacing(2)
                .lineLimit(3)
                .minimumScaleFactor(0.8)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, content.score == nil ? 12 : 0)

            Spacer(minLength: 14)

            VStack(spacing: 0) {
                ForEach(Array(content.rows.enumerated()), id: \.offset) { _, row in
                    Hairline()
                    HStack(alignment: .center, spacing: 9) {
                        Circle().fill(row.tone.dotColor).frame(width: 6, height: 6)
                        Text(row.label)
                            .font(Type.ui(13, .medium))
                            .foregroundStyle(Color.ink70)
                            .lineLimit(1)
                        Spacer(minLength: 8)
                        Text(row.value)
                            .font(Type.display(21))
                            .foregroundStyle(Color.ink)
                    }
                    .padding(.vertical, 9)
                }
                Hairline()
            }

            HStack {
                Text(content.checksLine)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                Spacer(minLength: 0)
            }
            .font(Type.ui(10.5))
            .foregroundStyle(Color.ink45)
            .padding(.top, 12)

            MicroLabel(content.footer, color: .ink25, size: 8)
                .padding(.top, 8)
        }
        .padding(26)
        .frame(width: Self.size.width, height: Self.size.height, alignment: .topLeading)
        .background(Color.bone)
    }

    /// Renders the card to a bitmap. nil only if the system can't allocate the image.
    @MainActor
    static func render(_ content: ShareCardContent, scale: CGFloat = 3) -> UIImage? {
        let renderer = ImageRenderer(content: ShareCardView(content: content))
        renderer.scale = scale
        renderer.isOpaque = true
        return renderer.uiImage
    }
}

/// Preview + share. The only thing that leaves the app is the rendered image.
struct ShareCardSheet: View {
    let content: ShareCardContent
    @Environment(\.dismiss) private var dismiss
    @State private var rendered: Image?

    var body: some View {
        ZStack {
            Color.sand.ignoresSafeArea()
            VStack(spacing: 0) {
                HStack {
                    MicroLabel("Share this swing")
                    Spacer()
                    Button {
                        dismiss()
                    } label: {
                        CrossGlyph().stroke(Color.ink45, style: .init(lineWidth: 1.6, lineCap: .round))
                            .frame(width: 11, height: 11)
                            .frame(width: 34, height: 34)
                            .background(Circle().strokeBorder(Color.ink25, lineWidth: 1))
                            .contentShape(Circle())
                    }
                    .buttonStyle(PressScaleStyle())
                    .accessibilityLabel("Close")
                }

                Spacer(minLength: 16)

                ShareCardView(content: content)
                    .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                    .floatShadowLarge()
                    .scaleEffect(0.86)
                    .frame(width: ShareCardView.size.width * 0.86, height: ShareCardView.size.height * 0.86)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(content.accessibilitySummary)
                    .accessibilityIdentifier("shareCard")

                Spacer(minLength: 16)

                Text("Image only. Your video, body tracking and location are never included.")
                    .font(Type.ui(12))
                    .foregroundStyle(Color.ink70)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.bottom, 16)

                if let rendered {
                    ShareLink(item: rendered,
                              preview: SharePreview("Swing Through · \(content.club)", image: rendered)) {
                        Text("Share image")
                            .font(Type.ui(15, .medium))
                            .tracking(0.4)
                            .foregroundStyle(Color.bone)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 18)
                            .background(Capsule().fill(Color.ink))
                    }
                    .buttonStyle(PressScaleStyle())
                    .accessibilityIdentifier("shareImage")
                } else {
                    Text("Preparing image…")
                        .font(Type.ui(13))
                        .foregroundStyle(Color.ink45)
                        .padding(.vertical, 18)
                }
            }
            .padding(.horizontal, 24)
            .padding(.top, 22)
            .padding(.bottom, 24)
        }
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .task { await renderIfNeeded() }
    }

    @MainActor
    private func renderIfNeeded() {
        guard rendered == nil, let image = ShareCardView.render(content) else { return }
        rendered = Image(uiImage: image)
    }
}

/// The share glyph: an arrow rising out of an open tray, drawn in the app's line voice.
struct ShareGlyph: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path()
        // Tray
        p.move(to: CGPoint(x: r.minX, y: r.minY + r.height * 0.55))
        p.addLine(to: CGPoint(x: r.minX, y: r.maxY))
        p.addLine(to: CGPoint(x: r.maxX, y: r.maxY))
        p.addLine(to: CGPoint(x: r.maxX, y: r.minY + r.height * 0.55))
        // Arrow shaft
        p.move(to: CGPoint(x: r.midX, y: r.minY + r.height * 0.68))
        p.addLine(to: CGPoint(x: r.midX, y: r.minY))
        // Arrow head
        p.move(to: CGPoint(x: r.midX - r.width * 0.26, y: r.minY + r.height * 0.24))
        p.addLine(to: CGPoint(x: r.midX, y: r.minY))
        p.addLine(to: CGPoint(x: r.midX + r.width * 0.26, y: r.minY + r.height * 0.24))
        return p
    }
}
