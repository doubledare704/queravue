# ADR 0039 — Chart rendering

**Status:** Implemented · 2026-12-14 · Accepted 2026-12-12 with owner sign-off on iteration 17 D2 (option a); spike S1 confirms it. Built in iteration 17 (PR 3, PR 4; frame and repaint budgets measured in PR 9).

## Context
Dashboard tiles (ADR 0037) draw line, bar, pie, KPI and table charts from up to 5,000 rows (ADR 0038) and repaint on every refresh. The app has no chart package; its only painters are the monitor sparkline and the ER diagram canvas. D2 chose own `CustomPainter` charts over a package unless spike S1 showed they cost more than they save. S1 built line and bar charts both ways and measured them on 5,000 points: `docs/perf/iteration-17.md`, `dev/spikes/charts/`. Related: ADR 0002 (state), ADR 0037, ADR 0038, `docs/plans/iteration-17.md`.

## Decision

1. **Own painters, no new dependency.** Charts are `CustomPainter`s in `features/dashboard/presentation/charts/` on shared primitives: `ChartScale` (linear, time, band), `AxisTicks` (nice numbers; time ticks in the viewer's zone), `Legend`, `Tooltip` and `Palette` (colour-blind-safe, light and dark from the app theme). Geometry is computed once per data and size and kept with the painter, so hover and theme changes do not recompute it.
2. **Layers.** Each tile is its own `RepaintBoundary`, so a refresh repaints only that tile. Within a tile, the series sit in their own `RepaintBoundary` and hover is a separate painter driven by a `ValueNotifier` (`CustomPainter(repaint: …)`), so moving the mouse repaints only the crosshair and tooltip.
3. **Display downsampling.** A line with more points than 2× the plot width in pixels is reduced with LTTB, a pure, table-tested function. The data is untouched: hover finds the nearest true point and shows its values. Bars are not reduced; a bar series is drawn as one path per series, not one object per bar.
4. **Formatting.** Numbers and times go through one `ChartFormat` (units, thousands separators, SI suffixes, durations, time in the viewer's zone). Axis and legend text is laid out once per string and cached in a bounded cache per tile. A null value breaks the line; it is never drawn as zero.
5. **Accessibility.** Every tile has a text summary for screen readers (title, latest value, minimum and maximum, row count, truncation) and a "Show as table" toggle on every chart type. Colour is never the only way to tell series apart: the legend and tooltip name each series.
6. **S1 result.** On 5,000 points (Linux profile build, software raster) own painters kept hover at 0.43 to 0.50 ms UI time at p90 for line and bar, against 3.7 ms for `fl_chart` line and 103 ms for `fl_chart` bar, and opened a 5,000-bar chart in 17 ms with 11 MiB more memory, against 476 ms and 319 MiB. The cost is code: 478 lines for line and bar in the spike against 106 with `fl_chart`. These runs measure the UI thread faithfully and support the painter choice. They do not establish the frame budget: raster ran on the CPU, and own bar hover was already at 16.7 ms raster p90 there. Whether own painters hold a 16 ms frame end to end stays open until the Apple Silicon run, taken with the PR 3 golden work; PR 3's "5,000-point hover stays under 16 ms" is checked on that machine.
7. **Fallback.** `fl_chart` (MIT) stays the documented fallback. If own painters turn out to cost more than planned in PR 3 or PR 4, a chart type may move to it, with the reason in that PR and this ADR updated. The painter interface (`ChartSpec` and `ChartData` in, a widget out) keeps that switch local to one chart type.

## Consequences
- No chart dependency; app memory and start-up stay as they are when no dashboard is open.
- On the UI thread, hover and refresh stay well inside a 16 ms frame at the 5,000-row cap. The full frame, raster included, is unproven until measured on a GPU.
- We own axis ticks, time scales, hover and accessibility. PR 3 carries table tests for ticks and LTTB and goldens per chart and theme so this code stays honest.
- No animations between refreshes in iteration 17; charts snap to new data.
