# Iteration 17 performance

## S1: own chart painters against fl_chart (2026-12-12)

Spike in `dev/spikes/charts` ([README](../../dev/spikes/charts/README.md)). Both variants draw the same data in a 960×420 chart box: a line chart of 2 series × 5,000 points and a bar chart of 2 series × 2,500 categories (5,000 bars). The scenario opens the chart on a blank screen, moves the mouse across the plot 400 times (one frame each), replaces the data 20 times as a tile refresh does, and switches the theme six times.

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

Times in ms. A temporary copy of the [S1 harness](../../dev/spikes/charts/) imported the app by path. Its own-painter variant used `DashboardChart` with `ChartSpec` and `ChartData` built from the same seeded data, timestamp or category x values and two double columns. The host retained the data across theme changes. Each kind ran in a separate process with the traced `flutter drive --profile -d macos --endless-trace-buffer` invocation from `tool/run_all.sh`. The scenario verified 960×420 logical pixels and pumped 400 mouse moves.

The UI and raster columns use the hover step selection in `tool/frame_stats.py`. Frame time runs from the start of each UI `Frame` inside `qv_step` to the end of its associated `GPURasterizer::Draw`, including the gap between threads. Each trace had 400 UI frames and 400 raster draws. This excludes waiting for vsync and display presentation. The four-tile refresh and twelve-tile memory budgets remain for PR 9.
