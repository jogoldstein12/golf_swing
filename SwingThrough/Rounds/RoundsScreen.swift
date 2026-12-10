// On the course: the handicap estimate, a way to start a round, see your game across
// rounds or measure a shot, and the rounds played. Words and numbers come from RoundLog (pure, tested).
import CoreTransferable
import SwiftUI
import SwingKit
import UniformTypeIdentifiers

/// The rounds spreadsheet handed to the share sheet (RoundExport builds the text).
struct RoundsFile: Transferable {
    let csv: String

    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .commaSeparatedText) { file in
            Data(file.csv.utf8)
        }
        .suggestedFileName(RoundExport.fileName)
    }
}

struct RoundsScreen: View {
    let store: RoundStore
    var onBack: (() -> Void)? = nil
    /// Dev/screenshot hook: open this round's scorecard on appear.
    var openOnAppear: UUID? = nil

    private struct RoundSelection: Identifiable {
        let id: UUID
    }

    @State private var showSetup = false
    @State private var showMeasure = false
    @State private var showGame = false
    @State private var openRound: RoundSelection?
    /// A round created in the setup sheet, opened once that sheet has gone.
    @State private var pendingOpen: UUID?
    @State private var pendingDelete: UUID?
    @State private var showDeleteConfirmation = false

    var body: some View {
        ZStack {
            Color.bone.grain().ignoresSafeArea()
            StatusBarScrim().zIndex(1)
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 0) {
                    header

                    VStack(alignment: .leading, spacing: 8) {
                        MicroLabel("On the course")
                        Text("Rounds")
                            .font(Type.display(32))
                            .foregroundStyle(Color.ink)
                            .accessibilityAddTraits(.isHeader)
                            .accessibilityIdentifier("roundsTitle")
                    }
                    .padding(.top, 36)

                    indexCard.padding(.top, 22)

                    PrimaryButton("Start a round") { showSetup = true }
                        .accessibilityIdentifier("startRound")
                        .padding(.top, 22)

                    VStack(spacing: 0) {
                        Hairline()
                        linkRow("Your game", caption: "Fairways, greens, putts, where strokes go", id: "yourGame") {
                            showGame = true
                        }
                        Hairline()
                        linkRow("Measure a shot", caption: "Mark the ball, walk to it", id: "measureShot") {
                            showMeasure = true
                        }
                        Hairline()
                    }
                    .padding(.top, 22)

                    if !store.rounds.isEmpty {
                        MicroLabel("Your rounds")
                            .padding(.top, 34)
                            .padding(.bottom, 4)
                        ForEach(Array(store.recentFirst.enumerated()), id: \.element.id) { index, round in
                            if index > 0 { Hairline() }
                            roundRow(round)
                        }
                    }

                    if RoundExport.holeCount(store.rounds) > 0 {
                        exportRow.padding(.top, 26)
                    }

                    if store.foundUnreadableFile {
                        notice("An earlier rounds file couldn't be read. It has been kept beside the new one rather than overwritten.")
                            .padding(.top, 22)
                    }
                    if store.saveFailed {
                        notice("The last change couldn't be saved to this phone. It is still shown here.")
                            .padding(.top, 22)
                    }
                }
                .padding(.horizontal, 24)
                .padding(.top, 22)
                .padding(.bottom, 40)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("roundsScreen")
        .sheet(isPresented: $showSetup, onDismiss: openPendingRound) {
            RoundSetupSheet(initial: RoundSetup.prefilled(from: store.rounds)) { round in
                store.add(round)
                pendingOpen = round.id
                showSetup = false
            }
        }
        .sheet(isPresented: $showMeasure) {
            ShotMeasureSheet()
        }
        .fullScreenCover(isPresented: $showGame) {
            GameStatsScreen(rounds: store.rounds, onClose: { showGame = false })
        }
        .fullScreenCover(item: $openRound) { selection in
            ScorecardScreen(store: store, roundID: selection.id, onClose: { openRound = nil })
        }
        .confirmationDialog("Delete this round?", isPresented: $showDeleteConfirmation, titleVisibility: .visible) {
            Button("Delete round", role: .destructive) {
                if let pendingDelete { store.delete(pendingDelete) }
                pendingDelete = nil
            }
            Button("Cancel", role: .cancel) { pendingDelete = nil }
        } message: {
            Text("Its scores are removed from this phone and from your handicap estimate.")
        }
        .onAppear {
            if let openOnAppear, openRound == nil, store.round(openOnAppear) != nil {
                openRound = RoundSelection(id: openOnAppear)
            }
        }
    }

    private func openPendingRound() {
        guard let id = pendingOpen else { return }
        pendingOpen = nil
        openRound = RoundSelection(id: id)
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
                .accessibilityIdentifier("roundsBack")
            } else {
                Text("Swing Through")
                    .font(Type.display(23))
                    .foregroundStyle(Color.ink)
            }
            Spacer()
        }
    }

    private var indexCard: some View {
        let summary = RoundLog.indexSummary(store.rounds)
        return FloatCard(padding: 22) {
            VStack(alignment: .leading, spacing: 10) {
                MicroLabel("Handicap estimate")
                if let value = summary.valueText {
                    Text(value)
                        .font(Type.display(56))
                        .foregroundStyle(Color.ink)
                        .accessibilityIdentifier("handicapValue")
                } else {
                    Text("Not yet")
                        .font(Type.display(30))
                        .foregroundStyle(Color.ink)
                        .padding(.top, 2)
                }
                Text(summary.caption)
                    .font(Type.ui(13.5))
                    .lineSpacing(3.5)
                    .foregroundStyle(Color.ink70)
                    .fixedSize(horizontal: false, vertical: true)
                Text(summary.note)
                    .font(Type.ui(11.5))
                    .lineSpacing(3)
                    .foregroundStyle(Color.ink45)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("handicapCard")
    }

    private func linkRow(_ title: String, caption: String, id: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text(title)
                        .font(Type.display(19))
                        .foregroundStyle(Color.ink)
                    MicroLabel(caption, color: .ink45, size: 9)
                }
                Spacer()
                ChevronGlyph()
                    .stroke(Color.ink25, style: .init(lineWidth: 1.6, lineCap: .round, lineJoin: .round))
                    .frame(width: 6, height: 11)
            }
            .padding(.vertical, 16)
            .contentShape(Rectangle())
        }
        .buttonStyle(PressScaleStyle())
        .accessibilityIdentifier(id)
    }

    private func roundRow(_ round: SavedRound) -> some View {
        let row = RoundLog.row(round)
        return Button {
            openRound = RoundSelection(id: round.id)
        } label: {
            HStack(alignment: .center, spacing: 14) {
                VStack(alignment: .leading, spacing: 5) {
                    Text(row.title)
                        .font(Type.display(20))
                        .foregroundStyle(Color.ink)
                        .lineLimit(1)
                    MicroLabel(round.date.formatted(.dateTime.day().month(.abbreviated)) + " · " + row.detail,
                               color: .ink45, size: 9)
                }
                Spacer(minLength: 8)
                VStack(alignment: .trailing, spacing: 3) {
                    Text(row.scoreText)
                        .font(Type.display(row.inProgress ? 17 : 26))
                        .foregroundStyle(Color.ink)
                    if let toPar = row.toParText {
                        Text(toPar)
                            .font(Type.ui(12, .medium))
                            .foregroundStyle(Color.ink45)
                    }
                }
            }
            .padding(.vertical, 15)
            .contentShape(Rectangle())
        }
        .buttonStyle(PressScaleStyle())
        .accessibilityIdentifier("roundRow")
        .contextMenu {
            Button("Delete round", role: .destructive) {
                pendingDelete = round.id
                showDeleteConfirmation = true
            }
        }
    }

    /// Your rounds as a spreadsheet file, through the system share sheet.
    private var exportRow: some View {
        VStack(alignment: .leading, spacing: 8) {
            ShareLink(item: RoundsFile(csv: RoundExport.csv(store.rounds)),
                      preview: SharePreview("Swing Through rounds")) {
                HStack(spacing: 9) {
                    ShareGlyph()
                        .stroke(Color.ink70, style: .init(lineWidth: 1.5, lineCap: .round, lineJoin: .round))
                        .frame(width: 11, height: 12)
                    MicroLabel("Export rounds as a spreadsheet", color: .ink70)
                }
                .padding(.vertical, 6)
                .contentShape(Rectangle())
            }
            .buttonStyle(PressScaleStyle())
            .accessibilityIdentifier("exportRounds")
            Text("One row per hole, exactly as you entered it. It leaves the phone only if you share it.")
                .font(Type.ui(11.5))
                .lineSpacing(3)
                .foregroundStyle(Color.ink45)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func notice(_ text: String) -> some View {
        Text(text)
            .font(Type.ui(12.5))
            .lineSpacing(3)
            .foregroundStyle(Color.brickText)
            .fixedSize(horizontal: false, vertical: true)
    }
}
