#!/usr/bin/env bash
# Data diff (PostgreSQL to PostgreSQL, 10 columns) and schema diff (the 500-table seed) budgets.
# COMPARE_PERF_ROWS sets the rows per side (default 1,000,000); the 10M run is `make perf-compare-10m`.
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
report="${QUERAVUE_PERF_OUT:-$root/app/build/perf/compare.txt}"
mkdir -p "$(dirname "$report")"

"$root/dev/perf-compare-db.sh" up
echo "other containers: $(docker ps --format '{{.Names}}' | grep -vc "${QV_PERF_PROJECT:-qv-perf16}" || true); load: $(uptime | sed 's/.*load averages*: //')" | tee "$report"
cd "$root/core"
COMPARE_PERF=1 COMPARE_PERF_PG_PORT="${QV_PERF_PG_PORT:-25432}" \
	go test -tags integration -run 'TestIntegrationPerf(SchemaDiff500Tables|DataDiffPostgres)' -v -count=1 -timeout 60m \
	./internal/schemadiff/ ./internal/datacompare/ | tee -a "$report"
grep PERF "$report"
