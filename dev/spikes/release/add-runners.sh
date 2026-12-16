#!/usr/bin/env bash
# Spike S1 (throwaway): generate the Windows and Linux runners into a copy of app/ (or app/ itself in CI).
# Usage: add-runners.sh [target-dir]   (default: a fresh copy under dev/spikes/release/scratch/app)
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
repo="$(cd "$here/../../.." && pwd)"
target="${1:-$here/scratch/app}"
if [[ $# -eq 0 ]]; then
  rm -rf "$here/scratch"
  mkdir -p "$here/scratch"
  rsync -a --exclude build --exclude .dart_tool --exclude macos "$repo/app/" "$target/"
fi
cd "$target"
flutter create --platforms=windows,linux --project-name queravue --org dev.queravue .
rm -f test/widget_test.dart
