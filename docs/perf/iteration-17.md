# Iteration 17 performance

## S1: own chart painters against fl_chart (2026-12-12)

Spike in `dev/spikes/charts` ([README](https://github.com/doubledare704/queravue/blob/main/dev/spikes/charts/README.md)). Both variants draw the same data in a 960×420 chart box: a line chart of 2 series × 5,000 points and a bar chart of 2 series × 2,500 categories (5,000 bars). The scenario opens the chart on a blank screen, moves the mouse across the plot 400 times (one frame each), replaces the data 20 times as a tile refresh does, and switches the theme six times.

- Own painters (`lib/own/`, 478 lines for line and bar with axes, ticks, number and time formatting, tooltip, LTTB): the series are drawn on their own `RepaintBoundary`, hover is a separate painter on a `ValueNotifier`, and lines are reduced with LTTB to 2× the plot width for drawing only.
- `fl_chart` 1.3.2 (`lib/flchart/`, 106 lines): `LineChart` and `BarChart` with their built-in touch tooltips, `duration: Duration.zero`, all 5,000 points passed in.

Machine: cloud Linux VM, 4 vCPU Intel Xeon 2.3 GHz, 15 GiB, Flutter 3.47.9 profile build (`flutter drive --profile -d linux`) under Xvfb with Mesa llvmpipe, so **raster ran on the CPU**. UI-thread times carry over to a desktop; raster times do not, and only the ratio between variants means something. Each variant and kind ran in its own process, once traced and once untraced (RSS comes from the untraced run). One run each, rerun on 2026-12-12 after review. Every run checked that the chart measured 960×420 before it started; the scenario refuses any other size. Not yet measured on Apple Silicon: `tool/run_all.sh` does it on a Mac.

Bars at this size are 0.14 logical pixels wide (2,500 categories in 904 pixels, two series): both variants draw them at their computed fractional width, so each bar stays inside its category band and nothing is aggregated.

### Frame times (ms, from the timelines)

Hover and refresh count only the frames that apply a change: the scenario pumps each of them inside a `qv_step` timeline span, and `tool/frame_stats.py` reports frames begun inside a span apart from the rest. The extra frame after each refresh does no new work (UI p90 0.2 ms in every variant) and is left out. Theme counts every frame, because the theme cross-fade animates over the frames after each switch. Raster is the GPU-thread draw of those frames, attributed to the UI frame that preceded it.

| | Frames | UI p50 | UI p90 | UI worst | Raster p90 | Frames over 16.7 ms UI |
|---|---|---|---|---|---|---|
| **Line, hover** own | 400 | 0.34 | 0.43 | 3.04 | 5.1 | 0 |
| Line, hover fl | 400 | 2.76 | 3.69 | 8.57 | 13.8 | 0 |
| **Line, refresh** own | 20 | 3.00 | 3.55 | 5.43 | 5.7 | 0 |
| Line, refresh fl | 20 | 6.06 | 6.99 | 9.02 | 16.2 | 0 |
| **Line, theme** own | 89 | 0.90 | 1.21 | 2.23 | 5.3 | 0 |
| Line, theme fl | 68 | 4.63 | 6.60 | 7.73 | 14.5 | 0 |
| **Bar, hover** own | 400 | 0.38 | 0.50 | 1.90 | 16.7 | 0 |
| Bar, hover fl | 400 | 72.7 | 103.2 | 136.1 | 145.7 | 400 |
| **Bar, refresh** own | 20 | 2.53 | 2.97 | 10.0 | 9.0 | 0 |
| Bar, refresh fl | 20 | 81.4 | 107.3 | 116.8 | 155.5 | 20 |
| **Bar, theme** own | 69 | 1.56 | 2.25 | 3.24 | 16.1 | 0 |
| Bar, theme fl | 17 | 159.3 | 199.3 | 227.7 | 175.0 | 17 |

First frame of the chart (wall time of the `pumpWidget` that shows it): line own 18.7 ms, fl 42.9 ms; bar own 17.0 ms, fl 475.5 ms.

### Memory (process RSS, MiB, untraced run)

| | Blank screen | After open | After 20 refreshes | End (after theme switches and snapshots) |
|---|---|---|---|---|
| Line own | 261 | 270 (+9) | 293 (+32) | 307 (+46) |
| Line fl | 264 | 285 (+21) | 308 (+44) | 331 (+67) |
| Bar own | 257 | 268 (+11) | 285 (+28) | 317 (+60) |
| Bar fl | 271 | 590 (+319) | 695 (+424) | 742 (+471) |

### Findings

1. On 5,000-point lines `fl_chart` works but costs about 8× the UI time on hover and 2× on refresh, and about 3× the raster time, mostly because every hover rebuilds and repaints the whole chart and all 5,000 points are stroked. Feeding it LTTB-reduced data would narrow the raster gap, but then we write the downsampling anyway.
2. On 5,000 bars `fl_chart` does not hold 60 fps on the UI thread: hover frames take 70 to 136 ms and opening the chart adds 319 MiB. It builds per-rod objects for every bar. Real tiles will usually have far fewer bars, but the tile cap is 5,000 rows, so the case is reachable.
3. Own painters stay under 3.1 ms UI per hover frame and under 10.1 ms per refresh frame for both kinds, because hover repaints only its own layer and refresh repaints only the series layer.
4. The raster numbers do not settle the frame budget. With the CPU rasterizer, own bar hover is at 16.7 ms raster p90 and theme at 16.1 ms, right at a 60 Hz frame; the UI thread is far below it. Whether own bars hold 16 ms end to end on a real GPU is open until the Apple Silicon run.
5. Own painters cost code: 478 lines for two chart types without legends, animation or accessibility text. ADR 0039's primitives (`ChartScale`, `AxisTicks`, `ChartFormat`, `Legend`, `Tooltip`, `Palette`) are what this code already has in rough form; pie, KPI and table are simpler than line and bar.
6. Headless debug-mode run (`flutter test test/headless_bench_test.dart`, no rasterization) shows the same order: line hover p50 0.68 ms own against 5.16 ms fl, bar hover 0.70 ms against 126 ms (first run, before the review fixes).

**Recommendation:** keep D2 (own `CustomPainter` charts, no new dependency). On the UI thread, which these runs measure faithfully, S1 does not show own painters costing more than they save; `fl_chart` stays the documented fallback in ADR 0039.

### Apple Silicon run (2026-12-12)

Apple M4 Pro (14 cores, 24 GiB), macOS 27.2.1, Flutter 3.47.9, `tool/run_all.sh macos` (profile, Metal raster). Same scenario, same frame selection as above, one run each. The macOS runner needed `com.apple.security.network.client` in `DebugProfile.entitlements`: `traceAction` connects to the app's own VM service and the sandbox refused it.

| | Frames | UI p50 | UI p90 | UI worst | Raster p90 | Frames over 16.7 ms UI |
|---|---|---|---|---|---|---|
| **Line, hover** own | 400 | 1.08 | 1.21 | 1.75 | 1.7 | 0 |
| Line, hover fl | 400 | 2.14 | 2.50 | 3.15 | 2.2 | 0 |
| **Line, refresh** own | 20 | 4.56 | 5.30 | 5.66 | 1.0 | 0 |
| Line, refresh fl | 20 | 5.08 | 6.16 | 6.23 | 2.4 | 0 |
| **Line, theme** own | 88 | 1.81 | 2.51 | 4.49 | 1.3 | 0 |
| Line, theme fl | 88 | 3.03 | 3.40 | 4.80 | 1.8 | 0 |
| **Bar, hover** own | 400 | 1.03 | 1.16 | 1.66 | 2.9 | 0 |
| Bar, hover fl | 400 | 23.4 | 27.6 | 31.1 | 11.4 | 400 |
| **Bar, refresh** own | 20 | 4.43 | 5.03 | 5.11 | 1.8 | 0 |
| Bar, refresh fl | 20 | 24.0 | 24.4 | 26.0 | 10.9 | 20 |
| **Bar, theme** own | 78 | 2.77 | 3.16 | 3.72 | 1.8 | 0 |
| Bar, theme fl | 30 | 67.7 | 73.4 | 76.7 | 11.1 | 30 |

First frame of the chart: line own 15.6 ms, fl 20.1 ms; bar own 17.2 ms, fl 253.0 ms. The worst raster frame of own line and bar (48 ms) is the first frame after open, once per process.

Memory (process RSS, MiB, untraced run):

| | Blank screen | After open | After 20 refreshes | End |
|---|---|---|---|---|
| Line own | 154 | 158 (+4) | 172 (+18) | 178 (+24) |
| Line fl | 153 | 161 (+8) | 191 (+38) | 193 (+40) |
| Bar own | 153 | 159 (+6) | 170 (+17) | 186 (+33) |
| Bar fl | 153 | 297 (+144) | 324 (+171) | 366 (+213) |

7. On a real GPU raster is no longer the limit: own bar hover raster p90 is 2.9 ms (16.7 ms on llvmpipe), so own painters hold 60 fps, and 120 Hz, end to end for both kinds. Finding 4 is closed.
8. `fl_chart` lines are fine on the M4 Pro (about 2× own on hover, close on refresh). `fl_chart` bars still miss every frame at 5,000 bars (UI 23 to 77 ms) and add 144 MiB on open (own: 6 MiB).
9. The recommendation stands: D2, own painters.

## PR 3 production line and bar painters (2026-12-13)

Apple M4 Pro, Flutter 3.47.9, macOS profile build with Metal. Both charts stayed below 16 ms for every measured hover frame. The production widget retained the original points for hover and cached the paths separately from the overlay.

| Chart | Frames | UI p50 | UI p90 | UI worst | Raster p90 | Raster worst | Frame p95 | Frame worst | Frames ≥16 ms |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| Two lines × 5,000 points | 400 | 0.330 | 0.435 | 1.301 | 0.636 | 3.513 | 1.109 | 4.178 | 0 |
| Two grouped series × 2,500 bars | 400 | 0.314 | 0.421 | 1.267 | 1.001 | 3.479 | 1.424 | 4.075 | 0 |

Times in ms. A temporary copy of the [S1 harness](https://github.com/doubledare704/queravue/blob/main/dev/spikes/charts/) imported the app by path. Its own-painter variant used `DashboardChart` with `ChartSpec` and `ChartData` built from the same seeded data, timestamp or category x values and two double columns. The host retained the data across theme changes. Each kind ran in a separate process with the traced `flutter drive --profile -d macos --endless-trace-buffer` invocation from `tool/run_all.sh`. The scenario verified 960×420 logical pixels and pumped 400 mouse moves.

The UI and raster columns use the hover step selection in `tool/frame_stats.py`. Frame time runs from the start of each UI `Frame` inside `qv_step` to the end of its associated `GPURasterizer::Draw`, including the gap between threads. Each trace had 400 UI frames and 400 raster draws. This excludes waiting for vsync and display presentation. The four-tile refresh and twelve-tile memory budgets remain for PR 9.

## PR 9 budgets (2026-12-14)

Apple M4 Pro, macOS 27.2.1, Flutter 3.47.9, Go 1.27.5, docker PostgreSQL 17.11. Branch at main `187a328`; PR 9 changes no code under `app/lib` or the core outside tests, so these are main's numbers.

| Budget | Limit | Measured | Result |
|---|---|---|---|
| 12 tiles at 5 s for 10 min: app RSS over the same app with no dashboard | ≤ +30 MiB | at most +18.8 MiB from minute 2 on (peak +49.0 MiB in the first minute) | Pass, judged from minute 2 (owner decision 2026-12-14) |
| Same run: core RSS | ≤ +10 MiB | peak +9.9 MiB | Pass (no margin) |
| No growth trend after minute 2 | flat | app −0.24 MiB/min, core +0.02 MiB/min (least squares over minutes 2 to 10); core soak: goroutines 4 → 4, heap 3.25 → 3.63 MiB worst | Pass |
| Frame p95 while tiles refresh | < 16 ms | 15.1 ms (all 12 tiles refreshing every 5 s; build p95 8.2, raster p95 6.0, worst 28.5) | Pass (little margin) |
| A refresh repaints only that tile | only that tile | widget test: the other three tiles' repaint boundaries keep their paint counts | Pass |
| `RunTile` overhead for 5,000 rows | < 10 ms, < 2 MiB peak | +2.2 ms; ≤ 1.94 MiB allocated on top of the statement (retained reply 1.69 MiB) | Pass (memory: 0.06 MiB margin) |
| Open 12 tiles to all drawn, after the queries return | < 1 s | 9.4 ms median (207 ms from open, queries included) | Pass |
| Idle app and core memory against main | unchanged | +1.5 MiB app RSS, +0.7 MiB core RSS, +2.1 MiB app footprint (main against before iteration 17, medians of 3) | Pass (within the 3 MiB launch-to-launch spread of It. 12) |

### 12 tiles for 10 minutes (`make perf-dashboard-release`)
`dev/perf-release-dashboard.sh` builds the release app with `app/perf/dashboard_memory_main.dart` and runs it against docker PostgreSQL. It follows the It. 12 method: `ps -o rss=` and `footprint` at checkpoints, RSS of the app and the sidecar every second during the window, a fresh config dir and workspace. The dashboard has the plan's 12 tiles (5 line of 1,440 points, 3 bar, 2 KPI, 1 pie, 1 table of 500 rows) on a 100,000-row table, inline SQL, refresh 5 s. The baseline is the same app with the connection open and the table seeded, before any dashboard.

A script-launched window is never frontmost, and an unfocused window pauses refresh by design (a first 150 s trial ran no tiles after the first minute for that reason). The harness holds the scheduler's focus flag on; all 12 tiles ran in the last 10 s of the window.

| Checkpoint | App RSS MiB | App footprint MiB | Core RSS MiB | Combined RSS MiB |
|---|---:|---:|---:|---:|
| idle 30 s after launch | 161.9 | 84.3 | 42.0 | 203.9 |
| connection open, no dashboard (baseline) | 166.9 | 90.7 | 44.8 | 211.7 |
| 12-tile dashboard open | 194.1 | 116.5 | 49.6 | 243.7 |
| open 1m | 211.2 | 133.4 | 53.7 | 264.9 |
| open 2m | 185.6 | 102.5 | 54.3 | 240.0 |
| open 3m | 176.5 | 93.3 | 54.6 | 231.1 |
| open 4m | 184.0 | 100.4 | 54.7 | 238.6 |
| open 5m | 180.8 | 97.3 | 54.7 | 235.5 |
| open 6m | 186.0 | 102.4 | 54.7 | 240.6 |
| open 7m | 178.3 | 94.8 | 54.7 | 233.0 |
| open 8m | 184.1 | 216.4 † | 54.7 | 238.8 |
| open 9m | 177.7 | 93.9 | 54.7 | 232.5 |
| open 10m | 177.8 | 94.0 | 54.7 | 232.6 |
| closed and disconnected | 175.5 | 91.6 | 54.9 | 230.4 |

† A transient wrong `footprint` value, as seen in It. 12; RSS in the same row is normal.

The app's RSS peak was 216.4 MiB, 49.0 MiB over the baseline, during the first minute after the dashboard opened (the "open" checkpoint was already +27.2 MiB). From minute 2 it settled at 176 to 186 MiB, at most +18.8 MiB, with no upward trend. Closing the dashboard left the app 8.6 MiB over the baseline. On 2026-12-14 the owner ruled that this budget is judged on the level from minute 2 on, after the warm-up, so it passes at +18.8 MiB. The first-minute peak (first paints of 12 charts, glyph and path caches, the allocator keeping freed blocks as in It. 12) is recorded for reference and was not investigated.

**Frames:** `SchedulerBinding.addTimingsCallback` on the release build over the 10 minutes: 1,372 frames, total span (vsync to raster end) p50 4.9 ms, p95 15.1 ms, worst 28.5 ms; build p95 8.2 ms, raster p95 6.0 ms. All 12 tiles refreshed every 5 s, a heavier load than the budget's four. The p95 is within budget by less than 1 ms; no per-frame breakdown of the worst frames was taken.

**Open time:** five opens of the saved file after the 10-minute window, closing the tab 3 s between them. From the moment the last tile's reply reached the scheduler to the end of the next frame: 4.5, 9.0, 9.4, 10.9, 12.7 ms. From the open call to that frame, including the 12 serial queries: 183.7 to 217.5 ms.

**Repaint isolation:** `dashboard_grid_canvas_test.dart` ("a refresh of one tile repaints only that tile") changes one of four tiles' data and checks that the repaint boundaries under the other three keep the same render objects and paint counts. Changing all four makes it fail.

### Idle memory (`dev/perf-idle-compare.sh 246d0eb 187a328`)
The It. 12 idle method (`iteration-12-app-idle.md`): each ref built in a scratch worktree with `make core` and `flutter build macos --release` from the real `lib/main.dart`, fresh `QUERAVUE_CONFIG_DIR` and workspace, sampled at 30 s idle with `ps -o rss=` and `footprint`, launches interleaved. `246d0eb` is main just before iteration 17 PR 0; `187a328` is main with all of iteration 17 (this PR's base; it adds no app or core code).

| Ref | App RSS MiB | App footprint MiB | Core RSS MiB | Combined RSS MiB |
|---|---:|---:|---:|---:|
| 246d0eb | 151.1 | 81.7 | 41.4 | 192.5 |
| 187a328 | 156.1 | 82.7 | 42.3 | 198.5 |
| 246d0eb | 154.4 | 81.3 | 41.4 | 195.8 |
| 187a328 | 155.9 | 83.6 | 41.6 | 197.5 |
| 246d0eb | 154.5 | 81.3 | 41.2 | 195.7 |
| 187a328 | 155.7 | 83.4 | 42.1 | 197.8 |
| **Median before** | 154.4 | 81.3 | 41.4 | 195.7 |
| **Median main** | 155.9 | 83.4 | 42.1 | 197.8 |

Idle grew by 2.1 MiB combined, inside the launch-to-launch spread. Nothing is created until a dashboard opens. The combined idle is still above the PRD's 150 MB, as it was before iteration 17 (It. 12 gap).

### Core: `RunTile` overhead and soak
`BenchmarkIntegrationTileOverhead` (`core/internal/dashboard/tilerun/integration_test.go`, tag `integration`, docker PostgreSQL): 5,000 rows of `(int, int, md5 text)`, 200 iterations, 5 runs, medians.

| Variant | Time per run | Allocated per run |
|---|---:|---:|
| Bare statement into a discarding sink | 2.92 ms | 0.37 MiB |
| `RunSQL` (guard, read-only transaction, capped sink, `ChartData`) | 4.00 ms | 2.08 MiB |
| `RunSQL` plus `proto.Marshal` of the reply | 5.08 ms | 2.31 MiB |

So `RunTile` adds 2.2 ms and allocates 1.94 MiB on top of the statement. Allocation per run is an upper bound on the extra peak; the reply itself retains 1.69 MiB of Go heap and is 234 KiB on the wire. gRPC framing is not in the benchmark.

`TestRunTileSoakKeepsGoroutinesAndHeapFlat` (`core/internal/api`, SQLite, every unit run) drives 120 rounds of 12 tiles through `DashboardService.RunTile`, the 10-minute run's count, with every 17th run cancelled by a 1 µs deadline. After 24 warm-up rounds: 4 goroutines and 3.25 MiB live heap; the worst later sample was 4 goroutines and 3.63 MiB. The release core's own goroutines and heap are not exposed, so the 10-minute run tracks its RSS only.

### Exit test (`make test-e2e-dashboard`)
`app/integration_test/dashboard_exit_test.dart`, real app and core, docker PostgreSQL; also a step of the CI "Shell + workspace" job with a native PostgreSQL. Across the local runs on 2026-12-14:
- inserted rows showed on every tile 3.9 to 6.5 s after the side insert (limit 10 s);
- the failing tile ran 10.0 s after its first failure and was due 20 s after its second, while a healthy tile kept a 5 s pace;
- closing a dashboard ended its `pg_sleep(30)` statement within 10 ms.

In CI (macOS runner, native PostgreSQL 17, run 49365513682) it passed with the insert shown after 4.3 s, backoff gaps of 10.1 s then 20 s, and the statement gone 18 ms after close. Locally the final test passed 2 of 2 runs: one in 46 s, one in 7 min 35 s because the app drew no frames for about 7 minutes (the window was off screen, see `docs/testing.md`). Two earlier drafts failed for reasons outside the test's assertions: once the app declared the core lost 1 s after launch (`health stream error … forcefully terminated`) and started a second core, so every session was gone; once the window was not frontmost and the dashboard, correctly, never refreshed. The test now holds the scheduler's focus flag on, as the perf harness does; window-focus pausing stays covered by the scheduler's unit tests.
