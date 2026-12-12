# Iteration 17 performance

## S1: own chart painters against fl_chart (2026-12-12)

Spike in `dev/spikes/charts` ([README](../../dev/spikes/charts/README.md)). Both variants draw the same data in a 960×420 chart box: a line chart of 2 series × 5,000 points and a bar chart of 2 series × 2,500 categories (5,000 bars). The scenario opens the chart on a blank screen, moves the mouse across the plot 400 times (one frame each), replaces the data 20 times as a tile refresh does, and switches the theme six times.

- Own painters (`lib/own/`, 478 lines for line and bar with axes, ticks, number and time formatting, tooltip, LTTB): the series are drawn on their own `RepaintBoundary`, hover is a separate painter on a `ValueNotifier`, and lines are reduced with LTTB to 2× the plot width for drawing only.
- `fl_chart` 1.3.2 (`lib/flchart/`, 106 lines): `LineChart` and `BarChart` with their built-in touch tooltips, `duration: Duration.zero`, all 5,000 points passed in.

Machine: cloud Linux VM, 4 vCPU Intel Xeon 2.3 GHz, 15 GiB, Flutter 3.47.9 profile build (`flutter drive --profile -d linux`) under Xvfb with Mesa llvmpipe, so **raster ran on the CPU**. UI-thread times are representative of a desktop; raster times are not and only the ratio between variants means something. Each variant and kind ran in its own process, once traced and once untraced (RSS comes from the untraced run). One run each. Not yet measured on Apple Silicon: `tool/run_all.sh` does it on a Mac.

### Frame times (ms, from the timelines)

| | UI p50 | UI p90 | UI worst | Raster p90 | Frames over 16.7 ms UI |
|---|---|---|---|---|---|
| **Line, hover** own | 0.39 | 0.51 | 1.37 | 5.0 | 0 of 401 |
| Line, hover fl | 3.17 | 3.57 | 5.27 | 16.6 | 0 of 400 |
| **Line, refresh** own | 2.0 | 2.5 | 4.0 | 5.3 | 0 of 40 |
| Line, refresh fl | 4.9 | 6.5 | 12.8 | 16.0 | 0 of 40 |
| **Line, theme** own | 0.99 | 1.23 | 2.15 | 5.2 | 0 |
| Line, theme fl | 4.9 | 6.6 | 9.8 | 14.5 | 0 |
| **Bar, hover** own | 0.47 | 0.58 | 1.07 | 18.3 | 0 of 400 |
| Bar, hover fl | 81.9 | 108.5 | 134.9 | 149.9 | 399 of 400 |
| **Bar, refresh** own | 2.5 | 3.6 | 4.2 | 14.3 | 0 of 40 |
| Bar, refresh fl | 66.6 | 93.3 | 110.9 | 141.5 | 20 of 40 |
| **Bar, theme** own | 2.1 | 2.4 | 2.7 | 18.1 | 0 |
| Bar, theme fl | 218.9 | 249.6 | 269.4 | 178.5 | 13 of 13 |

First frame of the chart (wall time of the `pumpWidget` that shows it): line own 18.9 ms, fl 38.6 ms; bar own 17.6 ms, fl 482.7 ms.

### Memory (process RSS, MiB, untraced run)

| | Blank screen | After open | After 20 refreshes | End (after theme switches and snapshots) |
|---|---|---|---|---|
| Line own | 271 | 281 (+10) | 292 (+21) | 307 (+36) |
| Line fl | 257 | 278 (+21) | 309 (+52) | 334 (+77) |
| Bar own | 265 | 276 (+11) | 286 (+21) | 319 (+54) |
| Bar fl | 268 | 546 (+278) | 670 (+402) | 672 (+404) |

### Findings

1. On 5,000-point lines `fl_chart` works but costs about 8× the UI time on hover and 3× the raster time, mostly because every hover rebuilds and repaints the whole chart and all 5,000 points are stroked. Feeding it LTTB-reduced data would narrow the raster gap, but then we write the downsampling anyway.
2. On 5,000 bars `fl_chart` does not hold 60 fps: hover frames take 80 to 135 ms on the UI thread and opening the chart adds 278 MiB. It builds per-rod objects for every bar. Real tiles will usually have far fewer bars, but the tile cap is 5,000 rows, so the case is reachable.
3. Own painters stay under 1.4 ms UI per hover frame and under 4.2 ms per refresh for both kinds, because hover repaints only its own layer and refresh repaints only the series layer.
4. Own painters cost code: 478 lines for two chart types without legends, animation or accessibility text. ADR 0039's primitives (`ChartScale`, `AxisTicks`, `ChartFormat`, `Legend`, `Tooltip`, `Palette`) are what this code already has in rough form; pie, KPI and table are simpler than line and bar.
5. Headless debug-mode run (`flutter test test/headless_bench_test.dart`, no rasterization) shows the same order: line hover p50 0.68 ms own against 5.16 ms fl, bar hover 0.70 ms against 126 ms.

**Recommendation:** keep D2 (own `CustomPainter` charts, no new dependency). S1 does not show own painters costing more than they save; `fl_chart` stays the documented fallback in ADR 0039.

Open: Apple Silicon numbers (raster on the GPU, app RSS against the It. 12 idle method). The macOS runner is in the spike; `tool/run_all.sh` writes `build/perf_summary.json`.
