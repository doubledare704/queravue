#!/usr/bin/env bash
# Compare and sync integration tests against the docker databases started by
# `make db-compare-sync-up`. A skipped test fails the run: these tests skip
# when their database is unreachable, which would hide a broken setup.
set -euo pipefail
cd "$(dirname "$0")/../core"

log="$(mktemp)"
trap 'rm -f "$log"' EXIT
run() { go test -count=1 -p 1 -tags=integration -v "$@" 2>&1 | tee -a "$log"; }

run -run 'CompareSchema' ./internal/api/
run -run '^TestIntegrationPostgresCompareDrift$' ./internal/tasks/
# Perf tests and the WAL-loss test need their own settings or a disposable server (dev/e2e/README.md).
run -skip 'Perf|^TestIntegrationLostSlotsRequireRecopy$' \
  ./internal/datacompare/ ./internal/datasync/ ./internal/schemadiff/ ./internal/syncmongo/ ./internal/syncpg/

if grep -E -- '--- SKIP: TestIntegration' "$log"; then
  echo "compare/sync: tests above were skipped; is every database up?" >&2
  exit 1
fi
