#!/usr/bin/env bash
# Own compose project and host ports so perf runs never collide with the dev containers or the e2e run.
# Usage: dev/perf-compare-db.sh up|down
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
export COMPOSE_PROJECT_NAME="${QV_PERF_PROJECT:-qv-perf16}"
export PG_PORT="${QV_PERF_PG_PORT:-25432}"
export PG_LOGICAL_PORT="${QV_PERF_PG_LOGICAL_PORT:-25434}"
compose=(docker compose -f "$root/dev/docker-compose.yml" --profile postgres-logical --profile large-schema)

case "${1:-}" in
up)
	"${compose[@]}" up -d --wait postgres postgres-logical
	"${compose[@]}" up --exit-code-from postgres-large-seed postgres-large-seed
	;;
down) "${compose[@]}" down -v ;;
*) echo "usage: $0 up|down" >&2; exit 2 ;;
esac
