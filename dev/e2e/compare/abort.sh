#!/usr/bin/env bash
# Gate 2 abort path: inject a failure (QV_E2E_FAIL_AT=midstream, then killed) and assert from outside the
# test that nothing is left: exit code, agent process, slot/publication, scratch keychain items, temp dirs.
set -uo pipefail

root="$(cd "$(dirname "$0")/../../.." && pwd)"
compose=(docker compose -f "$root/dev/docker-compose.yml")
tmp="$(mktemp -d /tmp/qvab.XXXXXX)"
trap 'rm -rf "$tmp"' EXIT
failures=0
bad() { echo "ABORT-CHECK FAIL: $*" >&2; failures=$((failures + 1)); }

keychain_accounts() {
	security dump-keychain 2>/dev/null | awk '/"acct"<blob>=/{a=$0; sub(/.*"acct"<blob>=/,"",a)} /"svce"<blob>="Queravue"/{print a}' | sort -u
}
psql_src() { "${compose[@]}" exec -T -e PGPASSWORD=queravue postgres-logical psql -h 127.0.0.1 -U queravue -d "$1" -X -q -At -c "$2"; }

for phase in midstream killed; do
	echo "== abort at $phase =="
	keychain_accounts >"$tmp/before"
	: >"$tmp/peak"
	( while sleep 2; do keychain_accounts | comm -13 "$tmp/before" - | wc -l | tr -d ' ' >>"$tmp/peak"; done ) &
	poller=$!
	mkdir "$tmp/t-$phase"
	( cd "$root/dev/e2e/compare" && TMPDIR="$tmp/t-$phase" QV_E2E_FAIL_AT=$phase go run . -gate sync -repo "$root" ) 2>&1 | tee "$tmp/out-$phase"
	code=${PIPESTATUS[0]}
	kill "$poller" 2>/dev/null; wait "$poller" 2>/dev/null

	[ "$code" -ne 0 ] || bad "$phase: run exited 0"
	grep -q "injected failure at $phase" "$tmp/out-$phase" || bad "$phase: the run did not fail at the injected point"
	[ "$(sort -n "$tmp/peak" | tail -1)" -gt 0 ] 2>/dev/null || bad "$phase: no scratch keychain item was ever seen, so the keychain check proves nothing"
	pgrep -f 'qv-iter16-e2e-.*/queravued' >/dev/null && bad "$phase: a queravued agent process is still running"
	[ "$(psql_src postgres "SELECT count(*) FROM pg_replication_slots WHERE database = 'qv_sync_src'")" = 0 ] || bad "$phase: replication slot left"
	[ "$(psql_src qv_sync_src "SELECT count(*) FROM pg_publication")" = 0 ] || bad "$phase: publication left"
	keychain_accounts | comm -13 "$tmp/before" - >"$tmp/leaked"
	[ ! -s "$tmp/leaked" ] || bad "$phase: keychain items left: $(wc -l <"$tmp/leaked" | tr -d ' ')"
	ls -d "$tmp/t-$phase"/qv-iter16-e2e-* >/dev/null 2>&1 && bad "$phase: temp dirs left: $(ls "$tmp/t-$phase")"
done

[ "$failures" -eq 0 ] && echo "PASS: abort cleanup left nothing behind (midstream, killed)"
exit "$failures"
