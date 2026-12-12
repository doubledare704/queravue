# Iteration 17 spike S1 (throwaway)

Own `CustomPainter` line and bar charts against `fl_chart` 1.3.2 (MIT), to
decide ADR 0039 (plan D2). Nothing here is imported by `app/` or `core/`.
Results are in `docs/perf/iteration-17.md`.

## What is compared

| | own (`lib/own/`) | fl (`lib/flchart/`) |
|---|---|---|
| line | 2 series × 5,000 points, LTTB to 2× plot width for drawing only, hover on its own layer | 2 × 5,000 `FlSpot`, built-in touch tooltip |
| bar | 2 series × 2,500 categories (5,000 bars), one path per series | 2,500 `BarChartGroupData` with 2 rods |

Both variants use the same data (`lib/data/datasets.dart`), the same colours,
the same 960×420 chart box and the same scenario
(`integration_test/scenario.dart`):

1. `open`: show the chart on a blank screen.
2. `hover`: 400 mouse moves left to right across the plot, one frame each.
3. `refresh`: 20 data replacements, as a tile refresh does.
4. `theme`: six light/dark switches.

RSS is sampled on a blank screen, after open, after refresh and at the end.

## Run

Profile build on a desktop device (one process per variant and kind, traced
and untraced):

```bash
cd dev/spikes/charts
tool/run_all.sh            # macOS; tool/run_all.sh linux on Linux
python3 tool/frame_stats.py build/perf > build/perf_summary.json
```

On a Linux machine without a display, wrap it in
`xvfb-run -a -s "-screen 0 1440x900x24"`; raster then runs on Mesa's software
renderer, so only UI-thread times are comparable with a Mac.

Debug-mode check without a desktop target (no rasterization, compare ratios
only):

```bash
flutter test test/headless_bench_test.dart   # build/headless/*.json and *.png
```

Step times in `step_ms` are wall time of one `pump` (build, layout, paint and,
in a desktop run, waiting for the frame). UI and raster times come from the
timelines through `tool/frame_stats.py`.
