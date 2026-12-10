// The share card: one swing as a single designed image. Built only from a
// ShareCardContent — strings derived from measurements — so nothing from the video, the
// pose tracks or the phone's location can end up in the picture.
import SwiftUI
import SwingKit

/// The card itself: a fixed width, and 4:5 portrait unless its content needs more height
/// (a long headline over four readings), in which case it grows rather than clip.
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
        .frame(width: Self.size.width, alignment: .topLeading)
        .frame(minHeight: Self.size.height, alignment: .topLeading)
        .fixedSize(horizontal: false, vertical: true)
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

/// Preview + share for a swing. The only thing that leaves the app is the rendered image.
struct ShareCardSheet: View {
    let content: ShareCardContent

    var body: some View {
        ShareImageSheet(
            title: "Share this swing",
            previewTitle: "Swing Through · \(content.club)",
            note: "Image only. Your video, body tracking and location are never included.",
            summary: content.accessibilitySummary,
            initialAspect: ShareCardView.size.width / ShareCardView.size.height,
            previewWidth: ShareCardView.size.width * 0.86,
            render: { ShareCardView.render(content) })
    }
}

/// The sheet every shared image goes through: it renders the image once, shows that
/// exact image as the preview, and hands only it to the system share sheet.
struct ShareImageSheet: View {
    let title: String
    /// The name the system share sheet shows beside the image.
    let previewTitle: String
    /// What is, and is not, in the image.
    let note: String
    /// Plain-text alternative for VoiceOver.
    let summary: String
    /// Width / height to hold while the image renders.
    let initialAspect: CGFloat
    let previewWidth: CGFloat
    let render: @MainActor () -> UIImage?

    @Environment(\.dismiss) private var dismiss
    @State private var rendered: Image?
    /// Rendered width / height, so the preview holds its shape while it scales to fit.
    @State private var renderedAspect: CGFloat?

    var body: some View {
        ZStack {
            Color.sand.ignoresSafeArea()
            VStack(spacing: 0) {
                HStack {
                    MicroLabel(title)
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
                    .accessibilityIdentifier("closeShare")
                }

                Spacer(minLength: 16)

                // The preview is the rendered image itself, so what is shown is what is shared.
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(Color.bone)
                    .overlay {
                        if let rendered {
                            rendered.resizable().scaledToFill()
                        }
                    }
                    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                    .aspectRatio(renderedAspect ?? initialAspect, contentMode: .fit)
                    .frame(maxWidth: previewWidth)
                    .floatShadowLarge()
                    // Sized before the spacers around it, or it would get a third of the room.
                    .layoutPriority(1)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(summary)
                    .accessibilityIdentifier("shareCard")

                Spacer(minLength: 16)

                Text(note)
                    .font(Type.ui(12))
                    .foregroundStyle(Color.ink70)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.bottom, 16)

                if let rendered {
                    ShareLink(item: rendered, preview: SharePreview(previewTitle, image: rendered)) {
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
        guard rendered == nil, let image = render() else { return }
        if image.size.height > 0 { renderedAspect = image.size.width / image.size.height }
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
