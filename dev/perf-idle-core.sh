#!/usr/bin/env bash
# Idle RSS of a plain core process (no client, fresh dirs) built from a git ref; run it for two refs and compare.
# Usage: dev/perf-idle-core.sh [ref]   (default HEAD)
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
ref="${1:-HEAD}"
work="$(mktemp -d)"
trap 'kill "${pid:-}" 2>/dev/null || true; git -C "$root" worktree remove --force "$work/src" 2>/dev/null || true; rm -rf "$work"' EXIT

git -C "$root" worktree add --detach "$work/src" "$ref" >/dev/null
(cd "$work/src/core" && CGO_ENABLED=0 go build -trimpath -ldflags '-s -w' -o "$work/queravued" ./cmd/queravued)
QUERAVUE_TOKEN=perf "$work/queravued" --socket "$work/core.sock" --state-dir "$work/state" --config-dir "$work/config" >/dev/null 2>&1 &
pid=$!
printf '%s %s\n' "$ref" "$(git -C "$root" rev-parse --short "$ref")"
for _ in $(seq 1 50); do [ -S "$work/core.sock" ] && break; sleep 0.2; done
[ -S "$work/core.sock" ] || { echo "core did not start" >&2; exit 1; }
last=0
for at in 5 30 60; do
	sleep $((at - last))
	last=$at
	kill -0 "$pid" 2>/dev/null || { echo "core exited after ${last}s" >&2; exit 1; }
	kib="$(ps -o rss= -p "$pid" | tr -d ' ')"
	[[ "$kib" =~ ^[0-9]+$ && "$kib" -gt 0 ]] || { echo "no RSS reading for pid $pid" >&2; exit 1; }
	awk -v at="$at" -v kib="$kib" 'BEGIN { printf "  %3ds %.1f MiB\n", at, kib / 1024 }'
done
