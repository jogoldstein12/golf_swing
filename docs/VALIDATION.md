# SwingThrough Validation and Device Benchmarks

This document records evidence for measurement accuracy, performance, and beta release
gates. Simulator results prove compilation and UI behavior only; Vision performance,
memory pressure, camera formats, and thermal behavior require a real iPhone.

## Current verification status

- 2026-07-05 — SwingKit debug suite under Xcode 26.6: 57 tests passed, 0 failed,
  1 skipped because the host AVFoundation decoder was unavailable.
- 2026-07-05 — XcodeGen 2.45.4 generated `SwingThrough.xcodeproj` successfully.
- 2026-07-05 — required iPhone 17 Pro Simulator build succeeded under Xcode 26.6.
  The complete Xcode test scheme also passed: 11 app unit tests and 3 UI tests,
  including cold launch, results navigation/playback panes, and cancel-action smoke.
- 2026-07-05 — direct arm64 iOS type-check passed for SwingKit, the complete app,
  `SwingThroughTests`, and `SwingThroughUITests`, including SwiftData/Observation macro
  expansion with compiler subprocess sandboxing disabled.
- 2026-07-05 — `swingctl analyze` exercised failure diagnostics against the bundled
  sample. The host decoder rejected the input with AVFoundation `-11821`; diagnostics
  safely recorded metadata, preflight/coarse timings, memory, thermal state, and the
  stable failure category without recording its path or media content.
- Real-device baseline runs: not yet recorded.

Phase 1 runtime validation additionally covers cancellation identity, one-active-job
coordination, V1→V2 migration, interrupted-job reconciliation, retained-input behavior,
and path containment in the iPhone 17 Pro Simulator.

Phases 2–7 source validation additionally covers typed preflight rejection, trim-window
clamping, setup metadata persistence, FPS-independent Vision request budgets, frame-error
tolerance, confidence-gated/contextual scoring, binary frame lookup, local-first coaching,
single-clock 3D playback, and explicit local-data deletion. Real-device performance,
camera, thermal, and accuracy gates remain open.

## Device-run reporting format

Record one row per run and attach the debug diagnostics JSON exported from Settings.
Never attach the source video, joint coordinates, API key, or coaching text.

| Field | Value |
|---|---|
| Date/time | |
| Diagnostics job ID | |
| App commit | |
| Build configuration | Debug / TestFlight |
| Device model | |
| iOS version | |
| Battery / Low Power Mode | |
| Initial thermal state | nominal / fair / serious / critical |
| Input fixture ID | |
| Source duration | |
| Source dimensions | |
| Source nominal FPS | |
| Codec / SDR-HDR | |
| Capture view | DTL / face-on |
| Coarse sampled frames | |
| Detailed 2D sampled frames | |
| Detailed 3D sampled frames | |
| Recoverable / dropped frames | |
| Stage durations | preflight; coarse; detect; detailed; smoothing; checkpoints; plane; measurements; metrics; persistence; coaching |
| Time to deterministic result | |
| Peak memory | |
| Thermal-state changes | |
| Final result | completed / failed / cancelled / jetsam |
| Stable failure category | |
| Notes | |

## Required Phase 0 baseline

Before changing Vision sampling or memory behavior, collect at least three runs on a real
iPhone using the same five-second 1080p60 input where possible. Use Instruments or the
Xcode memory gauge alongside exported diagnostics to identify the dominant stage and
peak resident memory. If the process is jetsammed, capture the MetricKit diagnostic on a
subsequent launch.

## Beta performance targets

- Five-second 1080p60 video: deterministic results below 15 seconds median and 25 seconds p95.
- Crash-free analysis sessions above 99.5%.
- Valid, properly framed analysis success above 90%.
- Cancellation acknowledgement below one second.
- UI progress updates at no more than 10 Hz.
- Unsupported inputs rejected before detailed 3D analysis.

## Accuracy fixture registry

Populate this section when validation footage is available. Each fixture entry must
record provenance/consent, view, handedness, club, source format, expected checkpoint
times, per-metric tolerances, and known visibility limitations. Do not commit private
user footage to the repository.

The registry is enforced in CI by `AccuracyRegressionTests` (SwingKitTests). Each row is
a fixture the harness runs through the real pipeline, asserting checkpoint times and
per-metric measured values stay inside their tolerance windows (not byte-identical
reports). A fixture that drifts out of tolerance fails CI. Add a fixture by extending
`AccuracyRegressionTests.fixtures` with the row's expected windows and adding the row
below. On a host without an AVFoundation decoder for the clip (the CLI/`swift test` host —
see the `-11821` note above) each fixture skips cleanly; the iPhone Simulator scheme runs
them fully.

| Fixture ID | Provenance | View | Club | FPS | Expected checkpoints | Metric tolerances | Known limitations |
|---|---|---|---|---:|---|---|---|
| bundled-sample | Illustrative fixture; production-report provenance pending | DTL | 7 Iron | 25 | P1 1.0–2.0s · P4 2.5–3.4s · P7 3.2–4.0s · P10 4.5–5.8s | Tempo 1.7–3.0 · Spine Angle 28–48° · Spine Angle Change 18–34° · Pelvis Thrust 0.8–2.8in | Degenerate 3D yaw; turn family withheld and score `insufficientData` (A0 gate). Only orientation-INDEPENDENT metrics are pinned — the withheld turn family is not. |

**WS-D annotation note (2026-07-05):** this fixture was annotated by running the current
pipeline (`swingctl analyze`) on the committed clip and hand-setting windows around the
measured output, with margin for macOS-CLI-vs-iOS-Simulator Vision variance. It gives
positive validation of the trustworthy (tempo/posture) metrics *and* confirms the
withholding of the untrustworthy turn family in a single fixture. A clean swing that
scores `.available` end-to-end remains desirable future footage (private/consented), but
is intentionally not committed here (16 MB, externally sourced).

**CI host reading (2026-12-10):** the GitHub `macos-26` runner (virtualized, `swift test`)
decodes this clip and reads spine angle at address as **30.52°**, below the original
33° floor. The base branch reads the identical value on that runner, so it is the host's
Vision build and not a pipeline change; the window's floor moved to 28° to carry the same
margin below the lowest observed reading. Two things follow. The stated ±3° for spine
angle describes repeatability on one device, not agreement between Vision builds, which
this reading shows can differ by more than that. And when the package job fails on a
pull request, CI now reruns this fixture on the base branch, so a host shift can be told
apart from a regression in one look at the log.

### A0 gate (bundled-sample)

The bundled clip is the A0 evidence fixture (docs/BETA_FEATURES_SPEC.md): the production
pipeline produced a 4.2° shoulder turn / 2.6° X-factor / 19.9° plane report while
reporting `orientationConfidence ≈ 0.84` and `availability: .available`. With A1
plausibility gating in place, the harness asserts this fixture resolves to
`score.availability == .insufficientData` (or its turn metrics marked `.unavailable`).
This is asserted deterministically — independent of any decoder — by
`PlausibilityGateTests.testA0DegenerateReportNoLongerScoresConfident`, which reproduces
the exact metric/quality inputs and checks the gate flips the score.

### Per-metric tolerance rationale

When real annotated footage lands, populate `metricTolerances` per fixture. Rationale for
the intended windows (wider than ideal bands — these test that the *measurement* is
stable, not that the swing is good):

- **Checkpoint times** — ±1 frame at the achieved capture rate (≈ ±0.033 s at 30 fps),
  since checkpoint detection resolves to a sampled frame.
- **Tempo** — ±0.3 (:1); ratio of two checkpoint intervals, so it inherits ~2× the
  single-checkpoint timing error.
- **Spine angle at address** — ±3°; single-frame tilt, no cross-frame stabilization.
- **Shoulder / hip turn, X-factor** — ±8°; these ride the 3D-orientation stream and its
  documented yaw-rigidity compression. Only asserted when provenance is `.measured` (a
  gate-withheld value is allowed to drift).
- **Swing plane deviation** — ±2.5°; image-space grip-path geometry, the most trusted 3D
  number.

### Where a metric's ± comes from

`MetricCatalog` (SwingKit) is the single source of truth for each metric's id, ideal band,
plausibility envelope, and tolerance. A metric carries a `MeasurementError` only when it is
`.measured`:

- **Tempo** — propagated from checkpoint timing resolved to ±1 sampled frame:
  ratio·√((Δt/back)² + (Δt/down)²). At 30 fps a 0.75 s / 0.25 s swing gives 3:1 ± 0.42.
  Falls back to the ±0.3 tolerance above when the frame interval is unknown.
- **Spine angle, swing plane, shoulder/hip turn, X-factor** — the tolerances above.
- **Spine-angle change, pelvis sway, pelvis thrust** — not yet characterised: no ± is
  shown, and the verdict treats the value as exact.
- `.inferred`/`.interpolated` estimates and withheld values carry no ± — these tolerances
  describe a clean measurement and would understate an estimate's error.

A value outside a range by no more than its ± gets a `borderline_low`/`borderline_high`
verdict (shown in the app and sent to the coach as "not a confirmed fault"). Coaching
thresholds themselves are unchanged.

### Pro reference ranges

Tour ranges are only comparable to our numbers if our pipeline measured them, so they are
built from our own `swingctl analyze --json` reports of pro swings, never copied from
another system:

    swingctl reference manifest.txt --source "<footage + usage rights>" --out pro_reference.json

The manifest lists `<men|women|all> <report.json>` per line. Only reports whose score is
available, and only `.measured` metrics, count. Each (metric, view, cohort) needs at least
`--min-swings` (default 10) clean swings; a cohort below that falls back to the pooled `all`
range and says so. Fused reports contribute sway under face-on and everything else under
down-the-line. Record the footage's provenance and usage rights in `--source`; it is
written into the file. Commit the JSON as `SwingThrough/pro_reference.json` to ship it.

### Plausibility envelopes (A1)

Anatomical validity envelopes gating implausible measurements (`PlausibilityGate`), wider
than the ideal bands in SWING_MODEL.md — "possible for a human," not "good":

| Metric | Envelope | Withheld when outside |
|---|---|---|
| Shoulder turn | 20–150° | provenance → `.unavailable`, orientation confidence collapsed |
| Hip turn | 5–90° | provenance → `.unavailable`, orientation confidence collapsed |
| X-factor at transition | 5–80° | provenance → `.unavailable`, orientation confidence collapsed |
| Spine angle | 15–55° | provenance → `.unavailable` |
| Swing plane deviation | |Δ| ≤ 25° | provenance → `.unavailable` |
| Tempo | 1.0–6.0 (:1) | provenance → `.unavailable` |

### Orientation-provenance thresholds (A2)

Fraction of trusted-orientation frames through the swing, from
`BodyOrientation.orientationTrustMask`:

- ≥ 0.60 — orientation-dependent metrics (turn / X-factor / plane) reported `.measured`.
- 0.35–0.60 — those metrics degrade to `.inferred` (shown as an estimate with a caveat).
- < 0.35 — those metrics are withheld (`.unavailable`); the score's orientation gate also
  trips, so the whole total resolves to `insufficientData`.
- Orientation-independent metrics (tempo, posture, translational DOF) are never degraded
  by this rule.

### Full-FPS A/B (bounded-sampling validation)

Until the bounded Vision sample rates (coarse 12 fps / detailed 30 fps) are validated
against footage, compare against a full-FPS run for the same clip: run `swingctl analyze`
on the fixture and diff the report against a full-rate pass. Keep the bounded rates only
where the A/B metric deltas stay inside the tolerance windows above. Record the A/B deltas
in a device-run row when footage is available.

### Round arithmetic and shot distance

The on-course numbers are arithmetic on what the golfer types, so they are validated by
worked examples rather than footage (`HandicapTests`, `RoundLogTests`):

- **Course and playing handicap** — index × slope / 113 + (course rating − par), rounded
  half up; a 9-hole card takes half the index against the 9-hole rating. With no rating
  entered the course is treated as neutral and the scorecard says so.
- **Stroke allocation** — by stroke index, wrapping past 18 for handicaps above 18 and
  giving strokes back from the easiest hole for a plus handicap.
- **Hole maximum** — net double bogey with a handicap, par + 5 without one (Rule 3.1).
- **Score differential** — (113 / slope) × (adjusted gross − course rating − PCC), to one
  decimal; only for a complete 18 holes on a rated tee.
- **Index estimate** — the lowest-N-of-the-latest-20 table with its small-sample
  adjustments (Rule 5.2a), capped at 54.0.

Not reproduced, and said so wherever the figure is shown: the daily playing-conditions
calculation (accepted as an input, default 0), the soft and hard caps, exceptional-score
reductions, and expected-score treatment of 9-hole rounds. The figure is an estimate for
the golfer's own tracking, not an official Handicap Index.

**Shot distance** is the great-circle distance between two phone GPS fixes. Each fix
carries the horizontal accuracy radius the phone reports; the reading's ± is the root sum
of the two. A fix looser than 12 m is not measured from: the screen says how loose it is
and shows no number. This has not been checked against a laser or a surveyed distance on
a course — the geometry is unit-tested, the error model is the phone's own.
