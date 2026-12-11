#!/usr/bin/env bash
# Runs against `make db-compare-sync-up`; a skipped test fails the run, since these tests skip when their database is down.
set -euo pipefail
cd "$(dirname "$0")/../core"

log="$(mktemp)"
trap 'rm -f "$log"' EXIT
status=0
run() { go test -count=1 -p 1 -tags=integration -v "$@" 2>&1 | tee -a "$log" || status=1; }

run -run 'CompareSchema' ./internal/api/
run -run '^TestIntegrationPostgresCompareDrift$' ./internal/tasks/
# Perf tests and the WAL-loss test need their own settings or a disposable server (docs/testing.md, "CI").
run -skip 'Perf|^TestIntegrationLostSlotsRequireRecopy$' \
  ./internal/datacompare/ ./internal/datasync/ ./internal/schemadiff/ ./internal/syncmongo/ ./internal/syncpg/

if grep -E -- '--- SKIP: TestIntegration' "$log"; then
  echo "compare/sync: tests above were skipped; is every database up?" >&2
  status=1
fi
exit "$status"
