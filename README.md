# Swing Through

A professional golf-swing analysis app for iPhone, built natively in SwiftUI. Record a
swing, and Swing Through measures it on-device — 3D joint tracks from Apple's Vision
framework, turned into hard biomechanics by geometry (never by a model's guess) — then
coaches you through what it found, in priority order, grounded in those numbers.

**The two-layer rule that defines the app:**

1. **Measurement (on-device, SwingKit).** Video → Vision 3D+2D body pose → smoothing →
   auto-detected P1–P10 checkpoints → swing plane + signed deviation, kinematic sequence,
   six degrees of freedom for pelvis & chest, tempo, turn/posture metrics → a `SwingReport`.
   Every number is math on joint positions. When something can't be measured (shaft not
   visible, orientation confidence low), the report says so instead of inventing it.
2. **Interpretation (words, not measurements).** Deterministic coaching renders with
   the local results first. If configured, the compact structured report then goes to
   Claude (`claude-opus-4-8`) for optional enhanced coaching — prioritized by the swing
   model's chain: sequence and plane before posture, posture before tempo, tempo before
   cosmetics. No key or no network? A deterministic rule-based coach applies the same
   model with the same priorities. Raw video never leaves the phone.

## What's in the app

- **Capture** — framing guides for down-the-line and face-on, a live setup checklist
  (full body / distance / phone upright / light) computed from on-device pose, and auto
  swing detection: hold still to arm, swing, and the clip is captured with pre-roll and
  takeaway-aware trim. Manual record with a serif 3-2-1 countdown as fallback.
- **Analysis** — your footage with the measured skeleton, base plane line, on-plane /
  over-the-top / under-plane state with degree callouts (e.g. `+4.2°` at P5), contact
  points, and tappable good/fault markers that expand into specific notes. **Video / 3D /
  Split** panes share one timeline: headline checkpoints (Address · Top · Impact ·
  Follow), a full P1–P10 tick timeline with drag scrubbing, and playback.
- **Coaching canvas** — the top goal's fix is drawn *on your actual frame*, not a
  schematic beside it: the target plane corridor, a ghost of your own prior swing's plane,
  and a move arrow, all mapped through the same cover geometry as the video so the lines
  sit on the pixels. Nothing is drawn when the shaft wasn't measured; an estimated read
  shows dashed/amber rather than a confident line.
- **Power sequence** — a collapsible staircase of the four segments' angular-velocity
  traces with labelled peaks. It claims the ascending "in order" verdict only when the
  top-of-swing read is trustworthy; when rotation was too unsteady to judge, it greys out
  with an honest caution instead of a fake order.
- **3D avatar** — a sculpted clay mannequin animated by your actual joint tracks, with
  swing-plane disc and downswing path ribbon, orbit/pinch, and a ghost-compare mode.
- **Metrics & score** — each metric has a stable id (`shoulder_turn_p4`), its measurement
  provenance, and a ± where its error is characterised, and is shown against its ideal
  band. A value outside the band by less than its ± reads as borderline, never as a
  confirmed fault. The 0–100 Swing Score appears only when pose/checkpoint coverage is
  sufficient and uses view-appropriate components (face-on swings are not penalized for
  missing down-the-line plane data); a "What cost points" card ranks the components by
  points lost, naming the metrics behind each.
- **What each number means** — tap any measurement for its sheet: the reading with its ±,
  a plain-language verdict for *this* swing (in range, on the edge, or a fault, and which
  way), why the metric matters, the drill for it, how far to trust it, and its trend with
  that club. The measurements block leads with a tally ("9 checks · 6 in range · 1 on the
  edge · 2 to work on"). The wording comes from one knowledge base in SwingKit
  (`SwingKnowledge`, `SwingFindings`), so the app, the CLI and agents all say the same thing.
- **Pro reference ranges** — `swingctl reference` turns our own analyses of pro swings into
  per-metric tour ranges (typical zone, full range, swing count, by view and cohort). When
  a `pro_reference.json` ships in the app, each meter shows the tour zone; none ships until
  that footage exists.
- **Goals & the practice loop** — 2–4 coaching goals in priority order, each with
  current → target and a concrete drill. Pin one as your focus; it surfaces on Home as
  "Working on" and clears itself once that metric holds inside its band across your next
  same-club swings ("fixed"). It never resolves off a different club/view or a swing whose
  metric couldn't be measured.
- **Progress** — per club and camera view: score trend, the recurring pattern and what is
  holding up in words, and every measurement as a sparkline against its ideal band. A
  measurement is only called improving or slipping when the shift is larger than its ±.
- **Then and now** — once a club and camera view has an earlier swing, the analysis
  offers a side-by-side: stills from both videos at the same checkpoints, the two scores,
  and every measurement taken in both. A change is called better or worse only when it is
  bigger than the two measurements' errors combined; anything smaller is listed as no real
  change, whichever way it points. A measurement withheld in either swing is not compared.
  It has no export.
- **Share card** — one swing as a single designed image (score, headline, four readings,
  the checks tally). Image only: it is built from the report's numbers, so the video, the
  pose tracks and location cannot end up in it.
- **Key frames** — the swing's checkpoints as stills from your own video, each captioned
  with the measurements taken there (out-of-range readings first; a withheld measurement
  never appears). Address, Top, Impact and Finish by default, or all ten. Tap a frame to
  jump the analysis to it. The frames can be shared as one contact-sheet image: this is
  the one export that contains video stills, it only happens through the share sheet,
  and the screen says so beforehand.
- **On the course** — a scorecard (gross, net, Stableford, putts, fairways, greens,
  penalties), a handicap estimate from your rounds, and GPS shot distance. Strokes
  received, net double bogey, score differentials and the index table follow the World
  Handicap System arithmetic in SwingKit (`Handicap`, `RoundScoring`). There is no course
  database: you type the rating and slope printed on your scorecard, or leave them blank
  and just keep score. Shot distance carries its GPS ± and is withheld when the position
  is too loose to measure from.
- **Your game** — what your saved rounds add up to: scoring average and trend over
  complete 18-hole rounds, fairways hit and which side the misses go, greens in
  regulation, scrambling, putts a round and three-putts, scoring by par, how holes finish,
  and where strokes go per 18 holes (holes past bogey, three-putts, penalties). Every
  figure is a count or an average of what you entered (`GameStatistics` in SwingKit);
  there are no strokes-gained numbers, because a scorecard has no shot distances. A figure
  with nothing behind it shows a dash and what to record, small samples are marked as an
  early read, and a miss side or a costliest par is only named once there is enough to go
  on. Narrow it to your last five rounds once you have more than five.
- **Round card** — a round as one image: the score, then the card hole by hole with
  circles under par and squares over. It holds only the course name, date and scores you
  typed; a part-played nine shows no total.
- **Rounds export** — every hole you have scored as a spreadsheet file (CSV), one row per
  hole, from the bottom of the rounds list.
- **History & drills** — swing gallery with score trend, filtered by club and sorted by
  newest or best score once there is more than one club to choose between; a drill
  library where the drills prescribed for *your* faults lead.

## Repo layout

```
project.yml          XcodeGen project spec (tools/bin/xcodegen/bin/xcodegen generate)
SwingThrough/        iOS app — screens, capture, avatar, store, design system
SwingKit/            Swift package — the entire measurement + coaching engine
  Sources/SwingAgent/ the same engine as MCP tools (JSON-RPC server, no dependencies)
  Sources/swingctl/  macOS CLI over the same pipeline (the accuracy-validation loop)
.github/workflows/   CI: package tests on macOS, app build + unit + UI tests in the Simulator
SwingThroughUITests/ scripted drive tests for recorded frame-level UI verification
reference/           the original React design prototype (frozen visual spec)
samples/             real swing footage for validation (gitignored → samples/fetch.sh)
assets/              fonts (gitignored → assets/fetch_fonts.sh), app-font subset
tools/               frames (AVFoundation frame dumper), render_icon.py, vendored xcodegen
docs/                SWING_MODEL.md · BUILD_PLAN.md · VALIDATION.md · DESIGN.md · …
```

## Build & run

Prereqs: macOS with Xcode 26+ and network access for first-run dependency fetches. No
brew, ffmpeg, CocoaPods, or remote Swift packages are required.

```sh
./tools/bootstrap_xcodegen.sh     # pinned XcodeGen 2.45.4 (first clone only)
./assets/fetch_fonts.sh          # Instrument Serif + Satoshi (kept out of git)
./samples/fetch.sh               # real swing clips for validation (optional but recommended)
tools/bin/xcodegen/bin/xcodegen generate

# Build + run in the Simulator (derived data must live OUTSIDE ~/Documents — iCloud
# xattrs break codesign; see docs/BUILD_PLAN.md gotchas):
DD=~/Library/Caches/swingthrough-dd
xcodebuild -project SwingThrough.xcodeproj -scheme SwingThrough \
  -destination 'platform=iOS Simulator,name=iPhone 17 Pro' -derivedDataPath "$DD" build
xcrun simctl install booted "$DD/Build/Products/Debug-iphonesimulator/SwingThrough.app"
xcrun simctl launch booted com.swingthrough.SwingThrough
```

Run the complete local build and package-test sequence with `./tools/verify.sh`. Override
`SWINGTHROUGH_DESTINATION` or `SWINGTHROUGH_DERIVED_DATA` when needed.

Imported videos are preflighted locally, previewed, and trimmed to a maximum 15-second
analysis range before work starts. Coarse Vision is capped at 12 fps/720 px and detailed
2D+3D work at 30 fps/960 px regardless of source FPS; the original remains intact for
playback. The Simulator can't run Vision or the camera, so the app ships with a pre-analyzed
sample swing (gallery → "Sample") that exercises every surface. On a device, capture
and the full measurement pipeline run for real.

**Dev routing** (screenshot/verification hooks, via `SIMCTL_CHILD_` env on launch):
`ST_SCREEN=avatar|capture|analysis|settings|drills|analyzing|progress|rounds|scorecard|shot|library`
(`library` is the home screen over a seeded in-memory gallery), `ST_POS=p1…p10`,
`ST_PANE=avatar|split`, `ST_SCROLL=metrics|bottom`, `ST_FEED=file` (capture from the
bundled clip), `ST_RUN_SAMPLE=1` (device-only end-to-end run of the sample).

### The validation CLI

The identical pipeline compiles for macOS, so measurements are validated against real
footage without a device:

```sh
cd SwingKit && swift build -c release && swift test
.build/release/swingctl analyze ../samples/dtl_iron_a.mp4 --view dtl \
    --json /tmp/report.json --diagnostics /tmp/diagnostics.json \
    --annotate /tmp/frames                             # skeleton+plane burned onto checkpoint frames
.build/release/swingctl coach /tmp/report.json          # rule-based coaching
.build/release/swingctl coach /tmp/report.json --claude # via API (needs ANTHROPIC_API_KEY)
```

`docs/VALIDATION.md` records the measured numbers per sample clip and the honest visual
assessment of each detected checkpoint. Treat it as the acceptance test for the
measurement layer.

### Agent access (MCP)

`swingctl mcp` runs a local [Model Context Protocol](https://modelcontextprotocol.io)
server over stdio, so an agent can analyze and discuss a swing with the same engine the
app uses. Everything runs on the Mac; no video or report is uploaded by the server.

```sh
.build/release/swingctl mcp --tools        # list the tools
claude mcp add swing-through -- "$PWD/.build/release/swingctl" mcp
```

Fourteen tools: `analyze_swing` (video → report JSON on disk), `get_swing_summary`,
`get_swing_findings`, `get_coaching_plan`, `compare_swings`, `list_metrics`,
`explain_metric`, `get_pro_reference`, and the on-course arithmetic (`course_handicap`,
`score_round`, `game_stats`, `handicap_index`, `shot_distance`, `recommend_tees`). Withheld metrics come
back as `null` with the reason, never as a number; an unavailable score has a `null`
total. The server and every tool except the Vision-backed `analyze_swing` are covered by
`SwingAgentTests`, which run anywhere `swift test` does.

### Continuous integration

`.github/workflows/ci.yml` runs on every pull request: `swift test` for the package on
macOS, then XcodeGen, an iOS Simulator build, the unit tests and the UI tests. The UI
tests keep named screenshots (home, analysis, measurement detail, share card, progress,
rounds, scorecard, shot distance, gallery filter, key frames); download the run's `screens` artifact to look through
them. When the package job fails, CI reruns the accuracy fixture on the base branch so a
change in the runner's Vision build can be told apart from a regression.

### Claude coaching key

Never compiled in. Either export `ANTHROPIC_API_KEY` (CLI / `SIMCTL_CHILD_ANTHROPIC_API_KEY`
for the sim), or add a key in the app's Settings (stored in the Keychain, deletable).
Only the compact measured-numbers payload is sent; never video or frames. Enhanced
coaching runs after local results are visible, uses a single short attempt, and safely
keeps local coaching on timeout, cancellation, malformed output, or rate limiting.

### Local data and privacy

Videos, reports, job manifests, diagnostics, and API credentials stay in app-owned local
storage. Cancelled/interrupted analyses retain their source for explicit retry or discard.
Long-press a history row to correct club/angle or delete that swing; Settings includes a
confirmed “Delete all local swing data” action. Debug diagnostics contain timings and
stable categories, never media, pose coordinates, coaching text, or file paths.

Nothing is uploaded automatically. Four things can leave the phone, each only through the
system share sheet when you choose to: the swing share card (numbers only), the round card
and the rounds spreadsheet (the course names, dates and scores you typed), and the
key-frames image, which is the one export that contains stills from your video.

Rounds are one JSON file in the app's Application Support folder, separate from the swing
library; a file that can't be read is set aside rather than overwritten. Location is
requested only when you open shot distance, read only while that sheet is open, and never
stored with a round, a swing or anything else.

## Design language

Editorial golf lab: warm bone canvas (`#F5F3EE`), paper cards with soft float shadows,
warm near-black ink at stepped opacities, and a single rationed fairway accent
(`#B4E019` / `#8FB80F`) reserved for live measurement and the primary action. Brick red
marks faults, amber marks off-plane. Type is Instrument Serif (wordmark, hero numerals,
pull-quotes) and Satoshi (all UI) — deliberately not Inter/SF. Custom-drawn glyphs
throughout; no SF Symbols in primary chrome, no emoji. Motion is spring-based and
verified frame-by-frame from screen recordings (see `SwingThroughUITests/DriveTests`).

## Honest limitations (current build)

- **Simulator**: Vision body-pose cannot initialize there — capture dev-mode uses the
  fixture's precomputed tracks; the end-to-end pipeline needs a device or `swingctl`.
- **Sample footage is 25fps**, so validation tempo/impact timing carries ±40ms
  quantization (the capture path targets 60fps on device, not yet field-tested).
- **No club tracking yet** — plane math anchors on the grip (wrist midpoint) path and a
  shaft line detected in the address frame; deviations are grip-path deviations.
- **Kinematic-sequence order and total score are confidence-gated**: when coverage or
  body orientation is inadequate, unavailable components are omitted and the app shows
  a clear limited-data state instead of neutral-filled precision.
- **The handicap figure is an estimate, not an official Handicap Index.** It applies the
  differential formula and the lowest-N table to the rounds saved in the app, with net
  double bogey as the hole maximum (par + 5 when no index was entered). It does not apply a playing-conditions adjustment, the
  soft or hard cap, exceptional-score reductions, or combine 9-hole rounds.
- **Shot distance is phone GPS**: a straight line between two fixes, typically good to a
  few yards in the open and worse under trees. It needs a device; the Simulator shows a
  canned reading only under `ST_SCREEN=shot`.
- **The new screens have been reviewed from Simulator screenshots, not on a device.** CI
  keeps a screenshot of each and renders the shareable images; those were looked
  through and the problems found were fixed. Motion and feel on real hardware still need
  a pass.
- Real-device testing (camera formats, thresholds against live golfers, thermal/perf)
  hasn't happened yet — everything device-side is structured but sim/CLI-verified only.

## To be built (roadmap)

**Near-term (v1.1)**
- Two-angle fusion UI: record DTL + face-on and merge into one report
  (`SwingReport.fused` exists in SwingKit; needs the flow + gallery pairing UX).
- Real-device field pass: verify the fixed 1080p60-class capture profile, detector
  thresholds against live swings, battery/thermal behavior, and capture haptics.
- Share card and key-frame sheet follow-ups: per-platform image sizes.

**Mid-term**
- Club/shaft tracking at high frame rates (line detection through the downswing) for
  true shaft-plane deviation and club speed; contact-quality inference.
- Pro-comparison mode: bundled reference swings, ghost-overlaid and checkpoint-synced
  on both video and 3D (GhostTrack API is already in the avatar).
- Goal streaks building on the shipped per-focus "fixed" resolution and the per-club
  progress screen.
- On the course: a hole-by-hole yardage book the golfer builds by marking greens once,
  9-hole differentials, and stroke-index entry from a photographed scorecard.
- Claude coaching continuity: session memory of prior goals (context field exists),
  progression narratives, drill follow-ups.
- Face-on-specific measurements: sway/weight-shift emphasis, head stability box.

**Exploratory**
- Gaussian-splat / point-cloud avatar aesthetic (MetalSplatter-style) as an optional
  richer look over the clay mannequin.
- Apple Watch as remote trigger + wrist tempo sensor (CoreMotion fusion).
- iPad landscape review layout; AirPlay/external display for coaching sessions.
- Localization; VoiceOver audit beyond the current identifier coverage.
- On-device coaching with a local model as a third fallback tier.
