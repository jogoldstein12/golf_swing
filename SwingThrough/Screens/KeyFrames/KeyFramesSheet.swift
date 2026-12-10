// Key frames: the swing's checkpoints as stills from the golfer's own video, each with
// the measurements taken there. Tap one to jump the analysis to it. The same stills can
// be exported as one contact-sheet image — the only place a video frame can leave the
// app, only through the share sheet, and the screen says so before it happens.
import AVFoundation
import SwiftUI
import SwingKit
import UIKit

enum KeyFrameLoader {
    static func generator(for url: URL, maxDimension: CGFloat = 900) -> AVAssetImageGenerator {
        let generator = AVAssetImageGenerator(asset: AVURLAsset(url: url))
        generator.appliesPreferredTrackTransform = true
        generator.requestedTimeToleranceBefore = .zero
        generator.requestedTimeToleranceAfter = .zero
        generator.maximumSize = CGSize(width: maxDimension, height: maxDimension)
        return generator
    }

    /// The frame at an exact time, or nil if it can't be decoded.
    static func still(_ generator: AVAssetImageGenerator, at time: Double) async -> UIImage? {
        guard let result = try? await generator.image(at: CMTime(seconds: time, preferredTimescale: 600)) else {
            return nil
        }
        return UIImage(cgImage: result.image)
    }
}

/// "P4 · TOP   2.91s" over the readings taken at that checkpoint.
struct KeyFrameCaption: View {
    let frame: KeyFrameContent.Frame

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                MicroLabel("\(frame.shortName) · \(frame.title)", color: .ink70, size: 8.5)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                Spacer(minLength: 4)
                Text(frame.timeText)
                    .font(Type.ui(9.5))
                    .foregroundStyle(Color.ink45)
            }
            ForEach(Array(frame.readings.enumerated()), id: \.offset) { _, reading in
                HStack(alignment: .firstTextBaseline, spacing: 5) {
                    Circle().fill(reading.tone.dotColor).frame(width: 5, height: 5)
                        .alignmentGuide(.firstTextBaseline) { $0[.bottom] + 2 }
                    // A long name wraps rather than shrink or truncate.
                    Text(reading.label)
                        .font(Type.ui(10.5))
                        .foregroundStyle(Color.ink70)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 4)
                    Text(reading.value)
                        .font(Type.display(15))
                        .foregroundStyle(Color.ink)
                }
            }
        }
    }
}

/// One still, or its placeholder while decoding (or if the frame couldn't be decoded).
struct KeyFrameStill: View {
    let image: UIImage?

    var body: some View {
        // The still is an overlay so a frame whose shape differs from its cell fills and
        // is clipped, instead of stretching the cell.
        Color.sand
            .overlay {
                if let image {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFill()
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}

/// The exported image, at a fixed size worked out by ContactSheetLayout.
struct ContactSheetView: View {
    let content: KeyFrameContent
    let stills: [Int: UIImage]
    /// Video width / height.
    let aspect: Double

    var size: CGSize {
        CGSize(width: ContactSheetLayout.width,
               height: ContactSheetLayout.height(count: content.frames.count, aspect: aspect))
    }

    var body: some View {
        let rows = ContactSheetLayout.rows(for: content.frames.count)
        let stillHeight = ContactSheetLayout.stillHeight(aspect: aspect)
        let cellHeight = ContactSheetLayout.cellHeight(aspect: aspect)
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 10) {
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
                MicroLabel("\(content.club) · \(content.viewText) · key frames", color: .ink45, size: 9)
            }
            .frame(height: ContactSheetLayout.headerHeight, alignment: .top)

            VStack(spacing: ContactSheetLayout.spacing) {
                ForEach(0..<rows, id: \.self) { row in
                    HStack(alignment: .top, spacing: ContactSheetLayout.spacing) {
                        ForEach(0..<ContactSheetLayout.columns, id: \.self) { column in
                            let index = row * ContactSheetLayout.columns + column
                            if index < content.frames.count {
                                let frame = content.frames[index]
                                VStack(alignment: .leading, spacing: ContactSheetLayout.captionGap) {
                                    KeyFrameStill(image: stills[frame.id])
                                        .frame(width: ContactSheetLayout.cellWidth, height: stillHeight)
                                    KeyFrameCaption(frame: frame)
                                }
                                .frame(width: ContactSheetLayout.cellWidth, height: cellHeight, alignment: .top)
                            } else {
                                Color.clear
                                    .frame(width: ContactSheetLayout.cellWidth, height: cellHeight)
                            }
                        }
                    }
                }
            }

            MicroLabel("Measured on device", color: .ink25, size: 8)
                .frame(height: ContactSheetLayout.footerHeight, alignment: .bottom)
        }
        .padding(ContactSheetLayout.padding)
        .frame(width: size.width, height: size.height, alignment: .topLeading)
        .background(Color.bone)
    }

    @MainActor
    static func render(content: KeyFrameContent, stills: [Int: UIImage], aspect: Double, scale: CGFloat = 3) -> UIImage? {
        let renderer = ImageRenderer(content: ContactSheetView(content: content, stills: stills, aspect: aspect))
        renderer.scale = scale
        renderer.isOpaque = true
        return renderer.uiImage
    }
}

struct KeyFramesSheet: View {
    let report: SwingReport
    let videoURL: URL
    let videoSize: CGSize
    let dateText: String
    /// Jump the analysis timeline to a checkpoint.
    var onSelect: (SwingPosition) -> Void = { _ in }

    @Environment(\.dismiss) private var dismiss
    @State private var selection: KeyFrameContent.Selection = .headline
    @State private var stills: [Int: UIImage] = [:]
    @State private var loaded = false
    @State private var exported: Image?

    private var content: KeyFrameContent {
        KeyFrameContent.make(report: report, dateText: dateText, selection: selection)
    }

    private var aspect: Double {
        videoSize.height > 0 ? Double(videoSize.width / videoSize.height) : 0.5625
    }

    var body: some View {
        let content = self.content
        ZStack {
            Color.bone.ignoresSafeArea()
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 0) {
                    HStack {
                        MicroLabel("Key frames")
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
                        .accessibilityIdentifier("closeKeyFrames")
                    }

                    Text(content.club)
                        .font(Type.display(30))
                        .foregroundStyle(Color.ink)
                        .padding(.top, 22)
                    MicroLabel("\(content.viewText) · \(content.dateText)", color: .ink45, size: 9)
                        .padding(.top, 6)

                    if content.frames.isEmpty {
                        Text("This swing's checkpoints couldn't be found, so there are no key frames to show.")
                            .font(Type.ui(14))
                            .lineSpacing(4)
                            .foregroundStyle(Color.ink70)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.top, 24)
                    } else {
                        if content.detectedCount > SwingPosition.headline.count {
                            HStack(spacing: 8) {
                                selectionChip("Key four", .headline)
                                selectionChip("All \(content.detectedCount)", .all)
                                Spacer()
                            }
                            .padding(.top, 20)
                        }

                        LazyVGrid(columns: [GridItem(.flexible(), spacing: 12, alignment: .top),
                                            GridItem(.flexible(), alignment: .top)],
                                  alignment: .leading, spacing: 22) {
                            ForEach(content.frames) { frame in
                                cell(frame)
                            }
                        }
                        .padding(.top, 20)

                        Text("Tap a frame to jump to it. Sharing makes one image of these frames, so it does include stills from your video. Nothing leaves the phone unless you share it.")
                            .font(Type.ui(12))
                            .lineSpacing(3)
                            .foregroundStyle(Color.ink45)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.top, 24)

                        exportControl(content).padding(.top, 16)
                    }
                }
                .padding(.horizontal, 24)
                .padding(.top, 22)
                .padding(.bottom, 44)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("keyFramesSheet")
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .task { await load() }
        .onChange(of: selection) { _, _ in renderExport() }
    }

    // MARK: - Loading

    /// Stills arrive one at a time, the four the sheet opens on first.
    private func load() async {
        guard !loaded else { return }
        let all = KeyFrameContent.make(report: report, dateText: dateText, selection: .all).frames
        let generator = KeyFrameLoader.generator(for: videoURL)
        for frame in KeyFrameContent.decodeOrder(all) {
            let image = await KeyFrameLoader.still(generator, at: frame.time)
            if Task.isCancelled { return }
            if let image { stills[frame.id] = image }
            if exported == nil { renderExport() }
        }
        loaded = true
        if exported == nil { renderExport() }
    }

    /// The export is only offered once every frame on screen has its still.
    private func renderExport() {
        exported = nil
        let content = self.content
        guard !content.frames.isEmpty, content.frames.allSatisfy({ stills[$0.id] != nil }),
              let image = ContactSheetView.render(content: content, stills: stills, aspect: aspect) else { return }
        exported = Image(uiImage: image)
    }

    // MARK: - Pieces

    private func selectionChip(_ title: String, _ value: KeyFrameContent.Selection) -> some View {
        let isSelected = selection == value
        return Button {
            selection = value
        } label: {
            Text(title)
                .font(Type.ui(12.5, .medium))
                .foregroundStyle(isSelected ? Color.bone : Color.ink70)
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .background(Capsule().fill(isSelected ? Color.ink : Color.sand))
        }
        .buttonStyle(PressScaleStyle())
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityIdentifier(value == .all ? "keyFramesAll" : "keyFramesHeadline")
    }

    private func cell(_ frame: KeyFrameContent.Frame) -> some View {
        Button {
            onSelect(frame.position)
            dismiss()
        } label: {
            VStack(alignment: .leading, spacing: 8) {
                KeyFrameStill(image: stills[frame.id])
                    .aspectRatio(CGFloat(min(1.9, max(0.5, aspect))), contentMode: .fit)
                KeyFrameCaption(frame: frame)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(PressScaleStyle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(frame.accessibilityLabel)
        .accessibilityHint("Jumps to this checkpoint")
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier(stills[frame.id] == nil ? "keyFramePending" : "keyFrameCell")
    }

    @ViewBuilder
    private func exportControl(_ content: KeyFrameContent) -> some View {
        if let exported {
            ShareLink(item: exported,
                      preview: SharePreview("Swing Through · \(content.club) key frames", image: exported)) {
                Text("Share key frames")
                    .font(Type.ui(15, .medium))
                    .tracking(0.4)
                    .foregroundStyle(Color.bone)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 18)
                    .background(Capsule().fill(Color.ink))
            }
            .buttonStyle(PressScaleStyle())
            .accessibilityIdentifier("shareKeyFrames")
        } else if loaded {
            Text("Some frames couldn't be read from the video, so there is nothing to share.")
                .font(Type.ui(12.5))
                .foregroundStyle(Color.ink45)
                .fixedSize(horizontal: false, vertical: true)
        } else {
            Text("Reading frames…")
                .font(Type.ui(13))
                .foregroundStyle(Color.ink45)
                .padding(.vertical, 18)
        }
    }
}

/// Four small frames: the key-frames glyph, in the app's line voice.
struct FramesGlyph: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path()
        let gap = r.width * 0.2
        let w = (r.width - gap) / 2
        let h = (r.height - gap) / 2
        for row in 0..<2 {
            for column in 0..<2 {
                let rect = CGRect(x: r.minX + CGFloat(column) * (w + gap), y: r.minY + CGFloat(row) * (h + gap),
                                  width: w, height: h)
                p.addRoundedRect(in: rect, cornerSize: CGSize(width: 1.2, height: 1.2))
            }
        }
        return p
    }
}
