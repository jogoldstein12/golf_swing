// Then and now: the previous swing with the same club and view beside this one. Stills
// from both videos at the same checkpoints, then every measurement taken in both, with
// a change called real only when it is bigger than the two measurements' combined error
// (ThenAndNowContent, pure and tested). Nothing here leaves the phone: there is no export.
import AVFoundation
import SwiftUI
import SwingKit
import UIKit

/// The earlier swing to compare against: its report and where its video lives.
struct EarlierSwing {
    let report: SwingReport
    let videoURL: URL
}

struct ThenAndNowSheet: View {
    let now: SwingReport
    let nowVideoURL: URL
    let then: EarlierSwing
    /// Video width / height of the current swing, for the stills' shape.
    let videoSize: CGSize

    @Environment(\.dismiss) private var dismiss
    @State private var selection: KeyFrameContent.Selection = .headline
    @State private var thenStills: [Int: UIImage] = [:]
    @State private var nowStills: [Int: UIImage] = [:]
    @State private var loaded = false

    private static let dateStyle = Date.FormatStyle.dateTime.day().month(.abbreviated)

    private func content(_ selection: KeyFrameContent.Selection) -> ThenAndNowContent {
        ThenAndNowContent.make(now: now, then: then.report,
                               nowDate: now.date.formatted(Self.dateStyle),
                               thenDate: then.report.date.formatted(Self.dateStyle),
                               selection: selection)
    }

    private var aspect: CGFloat {
        let raw = videoSize.height > 0 ? videoSize.width / videoSize.height : 0.5625
        return min(1.9, max(0.5, raw))
    }

    var body: some View {
        let content = self.content(selection)
        let allCount = self.content(.all).pairs.count
        ZStack {
            Color.bone.ignoresSafeArea()
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 0) {
                    HStack {
                        MicroLabel("Then and now")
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
                        .accessibilityIdentifier("closeThenAndNow")
                    }

                    Text(content.club)
                        .font(Type.display(30))
                        .foregroundStyle(Color.ink)
                        .padding(.top, 22)
                    MicroLabel(content.viewText, color: .ink45, size: 9)
                        .padding(.top, 6)

                    scoreRow(content).padding(.top, 20)

                    if !content.pairs.isEmpty {
                        if allCount > content.pairs.count || selection == .all {
                            HStack(spacing: 8) {
                                selectionChip("Key four", .headline)
                                selectionChip("All \(allCount)", .all)
                                Spacer()
                            }
                            .padding(.top, 22)
                        }
                        VStack(spacing: 18) {
                            ForEach(content.pairs) { pair in
                                pairRow(pair)
                            }
                        }
                        .padding(.top, 20)
                    } else {
                        Text("The two swings share no checkpoint that could be found in both, so there are no frames to set side by side.")
                            .font(Type.ui(13.5))
                            .lineSpacing(3.5)
                            .foregroundStyle(Color.ink70)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.top, 22)
                    }

                    MicroLabel("What changed")
                        .padding(.top, 34)
                    Text(content.summary)
                        .font(Type.display(21))
                        .foregroundStyle(Color.ink)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.top, 8)
                        .accessibilityIdentifier("changeSummary")

                    VStack(spacing: 0) {
                        ForEach(content.changes) { change in
                            Hairline()
                            changeRow(change)
                        }
                        if !content.changes.isEmpty { Hairline() }
                    }
                    .padding(.top, 14)

                    if !content.notCompared.isEmpty {
                        Text("Not compared, because only one of the two swings measured it: \(content.notCompared.joined(separator: ", ")).")
                            .font(Type.ui(12))
                            .lineSpacing(3)
                            .foregroundStyle(Color.ink45)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.top, 16)
                            .accessibilityIdentifier("notCompared")
                    }

                    Text(ThenAndNowContent.errorNote)
                        .font(Type.ui(12))
                        .lineSpacing(3)
                        .foregroundStyle(Color.ink45)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.top, 16)
                }
                .padding(.horizontal, 24)
                .padding(.top, 22)
                .padding(.bottom, 44)
            }
            StatusBarScrim(grain: false).zIndex(1)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("thenAndNowSheet")
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .task { await load() }
    }

    // MARK: - Pieces

    private func scoreRow(_ content: ThenAndNowContent) -> some View {
        HStack(alignment: .top, spacing: 12) {
            scoreColumn("Then · \(content.thenDate)", score: content.thenScore, strong: false)
            scoreColumn("Now · \(content.nowDate)", score: content.nowScore, strong: true)
        }
        .overlay(alignment: .bottomTrailing) {
            if let change = content.scoreChange {
                MicroLabel(change, color: .ink70, size: 9)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 5)
                    .background(Capsule().strokeBorder(Color.ink25, lineWidth: 1))
                    .accessibilityIdentifier("scoreChange")
            }
        }
        .accessibilityElement(children: .contain)
    }

    private func scoreColumn(_ label: String, score: String?, strong: Bool) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            MicroLabel(label, color: strong ? .ink70 : .ink45, size: 9)
            if let score {
                Text(score)
                    .font(Type.display(44))
                    .foregroundStyle(strong ? Color.ink : Color.ink45)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func selectionChip(_ title: String, _ value: KeyFrameContent.Selection) -> some View {
        let selected = selection == value
        return Button {
            selection = value
        } label: {
            Text(title)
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
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityIdentifier(value == .all ? "comparePairsAll" : "comparePairsHeadline")
    }

    private func pairRow(_ pair: ThenAndNowContent.Pair) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            MicroLabel("\(pair.shortName) · \(pair.title)", color: .ink70, size: 9)
            HStack(alignment: .top, spacing: 12) {
                still(thenStills[pair.id], time: pair.thenTime, label: "Then")
                still(nowStills[pair.id], time: pair.nowTime, label: "Now")
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(pair.title): then and now")
        .accessibilityIdentifier(thenStills[pair.id] != nil && nowStills[pair.id] != nil ? "comparePair" : "comparePairPending")
    }

    private func still(_ image: UIImage?, time: Double, label: String) -> some View {
        KeyFrameStill(image: image)
            .aspectRatio(aspect, contentMode: .fit)
            .overlay(alignment: .topLeading) {
                MicroLabel(label, color: .bone, size: 8)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 4)
                    .background(Capsule().fill(Color.ink.opacity(0.62)))
                    .padding(7)
            }
            .overlay(alignment: .bottomTrailing) {
                Text(String(format: "%.2fs", time))
                    .font(Type.ui(9.5, .medium))
                    .foregroundStyle(Color.bone)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 3)
                    .background(Capsule().fill(Color.ink.opacity(0.62)))
                    .padding(7)
            }
            .frame(maxWidth: .infinity)
    }

    private func verdictColor(_ verdict: ThenAndNowContent.Verdict) -> Color {
        switch verdict {
        case .better: return .fairwayDeep
        case .worse: return .brick
        case .moved: return .ink45
        case .same: return .ink25
        }
    }

    private func changeRow(_ change: ThenAndNowContent.Change) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Circle().fill(verdictColor(change.verdict)).frame(width: 7, height: 7)
                    .alignmentGuide(.firstTextBaseline) { $0[.bottom] + 3 }
                Text(change.label)
                    .font(Type.ui(13.5, .medium))
                    .foregroundStyle(Color.ink)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 8)
                Text(change.thenValue)
                    .font(Type.display(17))
                    .foregroundStyle(Color.ink45)
                ChevronGlyph()
                    .stroke(Color.ink25, style: .init(lineWidth: 1.4, lineCap: .round, lineJoin: .round))
                    .frame(width: 4, height: 8)
                    .alignmentGuide(.firstTextBaseline) { $0[.bottom] + 3 }
                Text(change.nowValue)
                    .font(Type.display(19))
                    .foregroundStyle(change.verdict == .same ? Color.ink70 : Color.ink)
            }
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(change.note)
                    .font(Type.ui(11.5))
                    .lineSpacing(2.5)
                    .foregroundStyle(Color.ink45)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 8)
                if change.verdict != .same {
                    Text(change.changeText)
                        .font(Type.ui(11.5, .medium))
                        .foregroundStyle(Color.ink70)
                }
            }
            .padding(.leading, 15)
        }
        .padding(.vertical, 12)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("changeRow")
    }

    // MARK: - Loading

    /// Stills for every checkpoint found in both swings, the headline four first, one
    /// pair at a time so the first row appears quickly.
    private func load() async {
        guard !loaded else { return }
        loaded = true
        let thenGenerator = KeyFrameLoader.generator(for: then.videoURL, maxDimension: 700)
        let nowGenerator = KeyFrameLoader.generator(for: nowVideoURL, maxDimension: 700)
        let headline = Set(SwingPosition.headline)
        let pairs = content(.all).pairs
        for pair in pairs.filter({ headline.contains($0.position) }) + pairs.filter({ !headline.contains($0.position) }) {
            if Task.isCancelled { return }
            if let image = await KeyFrameLoader.still(thenGenerator, at: pair.thenTime) { thenStills[pair.id] = image }
            if let image = await KeyFrameLoader.still(nowGenerator, at: pair.nowTime) { nowStills[pair.id] = image }
        }
    }
}

/// Two frames side by side: the compare glyph, in the app's line voice.
struct CompareGlyph: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path()
        let gap = r.width * 0.22
        let w = (r.width - gap) / 2
        p.addRoundedRect(in: CGRect(x: r.minX, y: r.minY, width: w, height: r.height),
                         cornerSize: CGSize(width: 1.2, height: 1.2))
        p.addRoundedRect(in: CGRect(x: r.minX + w + gap, y: r.minY, width: w, height: r.height),
                         cornerSize: CGSize(width: 1.2, height: 1.2))
        return p
    }
}
