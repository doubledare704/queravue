#!/usr/bin/env bash
# Usage: tool/run_all.sh [device]   (default macos). Writes build/perf/*.json.
set -euo pipefail
cd "$(dirname "$0")/.."
device="${1:-macos}"
for variant in own fl; do
  for kind in line bar; do
    for trace in true false; do
      flutter drive --profile -d "$device" --endless-trace-buffer \
        --driver=test_driver/perf_driver.dart --target=integration_test/perf_test.dart \
        --dart-define=VARIANT="$variant" --dart-define=KIND="$kind" --dart-define=TRACE="$trace"
    done
  done
done
python3 tool/frame_stats.py build/perf > build/perf_summary.json
