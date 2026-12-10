// App root: Home (gallery) → Analysis, with capture as a full-screen cover and the
// analyzing run bridging the two. Dev routing via env vars lets any surface be
// screenshot directly: ST_SCREEN=avatar|capture|analysis|settings|analyzing|progress|rounds|scorecard|game|shot|library|compare,
// ST_POS=p1..p10, ST_SCROLL=metrics|bottom. `library` is the real home screen over a
// seeded in-memory gallery (the app swaps the container; see DemoLibrary).
import SwiftData
import SwiftUI
import SwingKit

struct RootView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \SwingRecord.date, order: .reverse) private var swings: [SwingRecord]

    enum Route: Hashable { case drills, progress, rounds }

    /// A goal handed off to the drill-detail (practice loop) page, carrying the swing's
    /// club + view so the pinned focus is scoped correctly. CoachGoal isn't Hashable, so
    /// we present via `.fullScreenCover(item:)` rather than a NavigationPath route.
    private struct PendingDrill: Identifiable {
        let id = UUID()
        let goal: CoachGoal
        let club: String
        let viewRaw: String
    }

    @State private var path = NavigationPath()
    @State private var drillGoal: PendingDrill?
    @State private var showCapture = false
    @State private var pendingSetup: PendingSwingSource?
    @State private var session = SwingSession()
    @State private var pendingDiscardJobID: UUID?
    @State private var showDiscardConfirmation = false
    @State private var didRunStartupTasks = false
    let startupWarning: String?

    @State private var demoAnalysis: AnalysisModel? = {
        guard let demo = DemoData.load() else { return nil }
        return AnalysisModel(report: demo.report, videoURL: demo.videoURL, videoSize: demo.videoSize)
    }()

    // Dev-only: the sample swing degraded to an insufficient-data read, so the
    // low-confidence lead + "Not scored" state can be screenshot / UI-tested directly.
    @State private var lowConfidenceDemo: AnalysisModel? = {
        guard let demo = DemoData.load() else { return nil }
        var report = demo.report
        report.coaching = nil
        report.score = SwingScore(total: 0, components: [], availability: .insufficientData)
        report.quality = ReportQuality(
            twoDCoverage: 0.28, threeDCoverage: 0.19,
            checkpointConfidence: 0.31, orientationConfidence: 0.34,
            planeBasis: nil,
            warnings: [
                "Only part of your body stayed in frame through the swing.",
                "Low light made the clubhead hard to track at speed."
            ]
        )
        return AnalysisModel(report: report, videoURL: demo.videoURL, videoSize: demo.videoSize)
    }()

    /// The golfer's rounds. Under the on-course dev screens it is an in-memory sample log,
    /// so screenshots and UI tests never read or write real rounds.
    @State private var roundStore: RoundStore

    init(startupWarning: String? = nil) {
        self.startupWarning = startupWarning
        let screen = ProcessInfo.processInfo.environment["ST_SCREEN"]
        let isRoundsPreview = screen == "rounds" || screen == "scorecard"
        _roundStore = State(initialValue: isRoundsPreview
            ? RoundStore(preview: DemoRounds.sample())
            : RoundStore(url: RoundStore.defaultURL))
    }

    var body: some View {
        let env = ProcessInfo.processInfo.environment
        switch env["ST_SCREEN"] {
        case "avatar": AvatarPreviewScreen()
        case "capture": CaptureScreen()
        case "analysis": demoAnalysisView
        case "settings": SettingsSheet()
        case "drills": DrillsScreen()
        case "progress": ProgressScreen(previewReports: DemoData.progressHistory())
        case "rounds": RoundsScreen(store: roundStore)
        case "scorecard": ScorecardScreen(store: roundStore, roundID: DemoRounds.inProgressID)
        case "game": GameStatsScreen(rounds: DemoRounds.season())
        case "shot": ShotMeasureSheet(preview: (
            start: LocationFix(point: GeoPoint(latitude: 40.0, longitude: -75.0), accuracyMeters: 3),
            current: LocationFix(point: GeoPoint(latitude: 40.0013, longitude: -75.0), accuracyMeters: 4)))
        case "analyzing": AnalyzingScreen(progress: 0.55, phase: "Measuring plane and sequence")
        case "analysisLowConf": lowConfidenceAnalysisView
        case "library": main
        case "compare": comparePreview
        default:
            if env["ST_POS"] != nil || env["ST_SCROLL"] != nil {
                demoAnalysisView
            } else {
                main
            }
        }
    }

    private var main: some View {
        NavigationStack(path: $path) {
            HomeScreen(
                onRecord: { showCapture = true },
                onImport: { presentSetup(for: $0, suggestedView: .downTheLine) },
                onOpen: { path.append($0) },
                onDrills: { path.append(Route.drills) },
                onProgress: { path.append(Route.progress) },
                onRounds: { path.append(Route.rounds) },
                onRetryDraft: retry,
                onDiscardDraft: confirmDiscard
            )
            .navigationDestination(for: SwingRecord.self) { record in
                if let model = SwingStore.analysisModel(for: record) {
                    AnalysisScreen(
                        model: model,
                        onBack: { path.removeLast() },
                        onRecord: recordNextSwing,
                        onOpenDrill: { goal in
                            drillGoal = PendingDrill(
                                goal: goal,
                                club: model.report.club,
                                viewRaw: model.report.view.rawValue
                            )
                        },
                        priorReport: priorReport(for: record),
                        clubHistory: clubHistory(for: record),
                        earlierSwing: earlierSwing(for: record)
                    )
                        .navigationBarBackButtonHidden(true)
                        .toolbar(.hidden, for: .navigationBar)
                } else {
                    unavailableAnalysis(onBack: { path.removeLast() })
                }
            }
            .navigationDestination(for: Route.self) { route in
                switch route {
                case .drills:
                    DrillsScreen(onBack: { path.removeLast() })
                        .navigationBarBackButtonHidden(true)
                        .toolbar(.hidden, for: .navigationBar)
                case .progress:
                    ProgressScreen(onBack: { path.removeLast() })
                        .navigationBarBackButtonHidden(true)
                        .toolbar(.hidden, for: .navigationBar)
                case .rounds:
                    RoundsScreen(store: roundStore, onBack: { path.removeLast() })
                        .navigationBarBackButtonHidden(true)
                        .toolbar(.hidden, for: .navigationBar)
                }
            }
            .toolbar(.hidden, for: .navigationBar)
        }
        .task {
            guard !didRunStartupTasks else { return }
            didRunStartupTasks = true
            do {
                try AnalysisJobRecovery.reconcile(context: modelContext)
            } catch {
                NSLog("SwingThrough: job recovery failed: %@", error.localizedDescription)
            }
            // Dev hook: ST_RUN_SAMPLE=1 pushes the bundled clip through the real
            // analyze→coach→store chain, as if it had just been captured.
            if ProcessInfo.processInfo.environment["ST_RUN_SAMPLE"] != nil,
               let url = Bundle.main.url(forResource: "sample_dtl", withExtension: "mp4") {
                if let metadata = try? await VideoPreflightService().inspect(url: url) {
                    let selection = SwingSetupSelection(
                        videoURL: url,
                        metadata: metadata,
                        trimStart: 0,
                        trimEnd: min(metadata.duration, 15),
                        view: .downTheLine,
                        club: "7 Iron",
                        handedness: .automatic
                    )
                    if let record = await session.run(
                        selection: selection, context: modelContext, history: swings
                    ) {
                        path.append(record)
                    }
                }
            }
        }
        .fullScreenCover(isPresented: $showCapture) {
            CaptureScreen(onCancel: { showCapture = false }, onCaptured: { url, view in
                showCapture = false
                Task { @MainActor in
                    await Task.yield()
                    presentSetup(for: url, suggestedView: view)
                }
            })
        }
        .fullScreenCover(item: $drillGoal) { pending in
            DrillDetailScreen(
                goal: pending.goal,
                club: pending.club,
                viewRaw: pending.viewRaw,
                onBack: { drillGoal = nil },
                onDone: { drillGoal = nil }
            )
        }
        .fullScreenCover(item: $pendingSetup) { source in
            SwingSetupScreen(
                source: source,
                onCancel: { cancelSetup(source) },
                onAnalyze: { selection in
                    pendingSetup = nil
                    analyze(selection)
                }
            )
        }
        .overlay {
            switch session.phase {
            case .running(let progress, let isCancelling):
                AnalyzingScreen(
                    progress: progress.fraction,
                    phase: progress.message,
                    isCancelling: isCancelling,
                    onCancel: session.cancel
                )
                    .transition(.opacity)
            case .failed(let jobID, let message):
                analysisFailure(jobID: jobID, message: message)
                    .transition(.opacity)
            case .idle:
                EmptyView()
            }
        }
        .animation(.easeInOut(duration: 0.35), value: isRunning)
        .confirmationDialog(
            "Discard this saved swing?",
            isPresented: $showDiscardConfirmation,
            titleVisibility: .visible
        ) {
            Button("Discard video", role: .destructive) {
                guard let jobID = pendingDiscardJobID else { return }
                Task { await session.discard(jobID: jobID, context: modelContext) }
                pendingDiscardJobID = nil
            }
            Button("Keep", role: .cancel) { pendingDiscardJobID = nil }
        } message: {
            Text("The retained video and unfinished analysis will be permanently removed.")
        }
        .safeAreaInset(edge: .top, spacing: 0) {
            if let startupWarning {
                Text(startupWarning)
                    .font(Type.ui(11, .medium))
                    .foregroundStyle(Color.bone)
                    .frame(maxWidth: .infinity)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 8)
                    .background(Color.brickText)
            }
        }
    }

    @ViewBuilder
    private var demoAnalysisView: some View {
        if let demoAnalysis {
            AnalysisScreen(
                model: demoAnalysis,
                onOpenDrill: { goal in
                    drillGoal = PendingDrill(
                        goal: goal,
                        club: demoAnalysis.report.club,
                        viewRaw: demoAnalysis.report.view.rawValue
                    )
                }
            )
            .fullScreenCover(item: $drillGoal) { pending in
                DrillDetailScreen(
                    goal: pending.goal,
                    club: pending.club,
                    viewRaw: pending.viewRaw,
                    onBack: { drillGoal = nil },
                    onDone: { drillGoal = nil }
                )
            }
        } else {
            unavailableAnalysis(onBack: nil)
        }
    }

    /// Dev-only: Then and now over the bundled swing and an earlier variant of it from
    /// the progress sample. Both sides use the one bundled clip, so the stills match;
    /// the measurements differ.
    @ViewBuilder
    private var comparePreview: some View {
        let history = DemoData.progressHistory()
        if let demo = DemoData.load(), let earliest = history.first {
            ThenAndNowSheet(now: demo.report, nowVideoURL: demo.videoURL,
                            then: EarlierSwing(report: earliest, videoURL: demo.videoURL),
                            videoSize: demo.videoSize)
        } else {
            unavailableAnalysis(onBack: nil)
        }
    }

    @ViewBuilder
    private var lowConfidenceAnalysisView: some View {
        if let lowConfidenceDemo {
            AnalysisScreen(model: lowConfidenceDemo)
        } else {
            unavailableAnalysis(onBack: nil)
        }
    }

    // MARK: - Prior-swing resolution (Track B: current-vs-previous, trends)

    /// Load the full report behind a stored record (bundled sample or on-disk JSON).
    private func report(for record: SwingRecord) -> SwingReport? {
        if record.isSample { return DemoData.load()?.report }
        return SwingStore.loadReport(named: record.reportFileName)
    }

    /// The most recent swing STRICTLY before `record` with the same club AND view — the
    /// only fair comparison for signed deltas. `swings` is date-descending, so the first
    /// match is the nearest prior swing. nil when there is no comparable history.
    private func priorReport(for record: SwingRecord) -> SwingReport? {
        priorRecord(for: record).flatMap(report(for:))
    }

    private func priorRecord(for record: SwingRecord) -> SwingRecord? {
        swings.first { other in
            other.id != record.id
                && other.date < record.date
                && other.club == record.club
                && other.viewRaw == record.viewRaw
        }
    }

    /// That same prior swing with its video, for the side-by-side comparison. nil when
    /// the video is no longer on the phone: there would be nothing to set beside this one.
    private func earlierSwing(for record: SwingRecord) -> EarlierSwing? {
        guard let prior = priorRecord(for: record), let report = report(for: prior),
              let videoURL = SwingStore.videoURL(for: prior) else { return nil }
        return EarlierSwing(report: report, videoURL: videoURL)
    }

    /// The last N same-club/same-view swings up to and including `record`, in
    /// CHRONOLOGICAL order (oldest first, current last) — the ordering SwingComparison
    /// expects for fault-fixed / improving detection.
    private func clubHistory(for record: SwingRecord) -> [SwingReport] {
        let comparable = swings.filter { other in
            other.date <= record.date
                && other.club == record.club
                && other.viewRaw == record.viewRaw
        }
        return comparable.prefix(SwingComparison.trendWindow).reversed().compactMap(report(for:))
    }

    private func presentSetup(for url: URL, suggestedView: CaptureView) {
        pendingSetup = PendingSwingSource(url: url, suggestedView: suggestedView)
    }

    private func cancelSetup(_ source: PendingSwingSource) {
        SwingStore.removePendingSourceIfOwned(source.url)
        pendingSetup = nil
    }

    private func analyze(_ selection: SwingSetupSelection) {
        Task {
            let record = await session.run(
                selection: selection, context: modelContext, history: swings
            )
            if let record { path.append(record) }
        }
    }

    private func retry(_ jobID: UUID) {
        Task {
            let record = await session.retry(
                jobID: jobID, context: modelContext, history: swings
            )
            if let record { path.append(record) }
        }
    }

    private func confirmDiscard(_ jobID: UUID) {
        pendingDiscardJobID = jobID
        showDiscardConfirmation = true
    }

    private func recordNextSwing() {
        if !path.isEmpty { path.removeLast() }
        showCapture = true
    }

    private var isRunning: Bool {
        if case .running = session.phase { return true }
        return false
    }

    private func analysisFailure(jobID: UUID?, message: String) -> some View {
        ZStack {
            Color.bone.grain().ignoresSafeArea()
            VStack(alignment: .leading, spacing: 0) {
                Spacer()
                FloatCard(padding: 24) {
                    VStack(alignment: .leading, spacing: 10) {
                        MicroLabel("Couldn't measure that one", color: .brickText)
                        Text("The swing didn't track.")
                            .font(Type.display(24))
                            .foregroundStyle(Color.ink)
                        Text(message)
                            .font(Type.ui(13))
                            .lineSpacing(3)
                            .foregroundStyle(Color.ink70)
                        Text("Full body in frame, steady phone, and good light make the difference.")
                            .font(Type.ui(13))
                            .lineSpacing(3)
                            .foregroundStyle(Color.ink45)
                    }
                }
                if let jobID {
                    PrimaryButton("Retry analysis") {
                        session.dismissFailure()
                        retry(jobID)
                    }
                    .padding(.top, 18)
                } else {
                    PrimaryButton("Choose another video") {
                        session.dismissFailure()
                    }
                    .padding(.top, 18)
                }
                Button {
                    session.dismissFailure()
                } label: {
                    MicroLabel(jobID == nil ? "Back" : "Keep for later", color: .ink45)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 16)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                if let jobID {
                    Button(role: .destructive) {
                        confirmDiscard(jobID)
                    } label: {
                        MicroLabel("Discard video", color: .brickText)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 12)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
                Spacer()
            }
            .padding(.horizontal, 24)
        }
    }

    private func unavailableAnalysis(onBack: (() -> Void)?) -> some View {
        ZStack {
            Color.bone.grain().ignoresSafeArea()
            VStack(alignment: .leading, spacing: 18) {
                FloatCard(padding: 24) {
                    VStack(alignment: .leading, spacing: 10) {
                        MicroLabel("Swing unavailable", color: .brickText)
                        Text("This swing could not be opened.")
                            .font(Type.display(24))
                            .foregroundStyle(Color.ink)
                        Text("Its video or analysis file is missing or unreadable. Record or import another swing to continue.")
                            .font(Type.ui(13))
                            .lineSpacing(3)
                            .foregroundStyle(Color.ink70)
                    }
                }
                if let onBack { PrimaryButton("Back to swings", action: onBack) }
            }
            .padding(24)
        }
    }
}
