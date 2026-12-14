#!/usr/bin/env bash
# Idle app and sidecar memory of two refs, sampled as in
# docs/perf/iteration-12-app-idle.md: release build, fresh config, 30 s idle,
# launches interleaved. Usage: dev/perf-idle-compare.sh REF_A REF_B [LAUNCHES]
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
launches="${3:-3}"
work="$(mktemp -d)"
trap 'for r in "$work"/*/; do git -C "$root" worktree remove --force "$r" >/dev/null 2>&1 || true; done; rm -rf "$work"' EXIT

build() {
  local ref="$1" dir="$work/$1"
  git -C "$root" worktree add --detach "$dir" "$ref" >/dev/null
  make -C "$dir" core >/dev/null
  (cd "$dir/app" && flutter pub get >/dev/null && flutter build macos --release >/dev/null)
}

sample() {
  local ref="$1" app binary config pid core
  app="$(find "$work/$ref/app/build/macos/Build/Products/Release" -maxdepth 1 -name '*.app' | head -n 1)"
  binary="$(find "$app/Contents/MacOS" -maxdepth 1 -type f -perm +111 ! -name queravued | head -n 1)"
  config="$(mktemp -d)"
  QUERAVUE_CONFIG_DIR="$config" QUERAVUE_WORKSPACE="$config/ws" "$binary" >/dev/null 2>&1 &
  pid=$!
  sleep 30
  core="$(pgrep -P "$pid" queravued | head -n 1)"
  local app_rss core_rss fp
  app_rss="$(ps -o rss= -p "$pid" | tr -d ' ')"
  core_rss="$(ps -o rss= -p "$core" | tr -d ' ')"
  fp="$(footprint -f bytes --noCategories -p "$pid" | sed -n 's/.*Footprint: \([0-9]*\) B.*/\1/p' | head -n 1)"
  kill "$pid"
  wait "$pid" 2>/dev/null || true
  rm -rf "$config"
  awk -v r="$ref" -v a="$app_rss" -v c="$core_rss" -v f="$fp" \
    'BEGIN { printf "| %s | %.1f | %.1f | %.1f | %.1f |\n", r, a/1024, f/1048576, c/1024, (a+c)/1024 }'
}

build "$1"
build "$2"
echo "| Ref | App RSS MiB | App footprint MiB | Core RSS MiB | Combined RSS MiB |"
echo "|---|---:|---:|---:|---:|"
for _ in $(seq "$launches"); do
  sample "$1"
  sample "$2"
done
