#!/usr/bin/env bash
# Sync PostgreSQL to PostgreSQL: backlog throughput, paced lag and RSS, retained WAL during a paused target, one large transaction.
# The paced run is 1,000 changes/s for SYNC_PERF_SECONDS (default 600), then 5,000/s for 120 s; SYNC_PERF_PAUSE_SECONDS sets the paused run.
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
report="${QUERAVUE_PERF_OUT:-$root/app/build/perf/sync.txt}"
mkdir -p "$(dirname "$report")"

"$root/dev/perf-compare-db.sh" up
echo "other containers: $(docker ps --format '{{.Names}}' | grep -vc "${QV_PERF_PROJECT:-qv-perf16}" || true); load: $(uptime | sed 's/.*load averages*: //')" | tee "$report"
cd "$root/core"
export SYNC_PERF=1 QV_PG_LOGICAL_PORT="${QV_PERF_PG_LOGICAL_PORT:-25434}"
run() { go test -tags integration -run "$1" -v -count=1 -timeout 90m ./internal/syncpg/ | tee -a "$report"; }
run 'TestIntegrationPerfSyncPaced'
SYNC_PERF_RATE=5000 SYNC_PERF_SECONDS=120 run 'TestIntegrationPerfSyncPaced'
run 'TestIntegrationPerfSync(Backlog|PausedTarget|LargeTransaction)'
grep PERF "$report"
