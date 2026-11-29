#!/usr/bin/env bash
set -euo pipefail

PGDATA="${PGDATA:-/var/lib/postgresql/data}"
PRIMARY_HOST="${PRIMARY_HOST:-postgres}"
PRIMARY_PORT="${PRIMARY_PORT:-5432}"
PG_USER="${PG_USER:-queravue}"
PG_PASSWORD="${PG_PASSWORD:-queravue}"
PG_DB="${PG_DB:-queravue}"
REPL_USER="replicator"
REPL_PASSWORD="${PG_REPL_PASSWORD:-queravue_repl}"

mkdir -p "$PGDATA"
chown -R postgres:postgres "$PGDATA"
chmod 700 "$PGDATA"

needs_basebackup=0
if [ ! -s "$PGDATA/PG_VERSION" ]; then
  needs_basebackup=1
else
  local_sysid="$(gosu postgres pg_controldata "$PGDATA" | awk '/Database system identifier:/ {print $NF}')"
  primary_sysid="$(PGPASSWORD="$PG_PASSWORD" psql -At -h "$PRIMARY_HOST" -p "$PRIMARY_PORT" -U "$PG_USER" -d "$PG_DB" -c 'SELECT system_identifier FROM pg_control_system()')"
  if [ -z "$local_sysid" ] || [ "$local_sysid" != "$primary_sysid" ]; then
    echo "replica system identifier ($local_sysid) does not match primary ($primary_sysid); re-bootstrapping"
    needs_basebackup=1
  fi
fi

if [ "$needs_basebackup" -eq 1 ]; then
  find "$PGDATA" -mindepth 1 -delete
  PGPASSWORD="$PG_PASSWORD" psql -v ON_ERROR_STOP=1 \
    -v repl_user="$REPL_USER" \
    -v repl_pass="$REPL_PASSWORD" \
    -h "$PRIMARY_HOST" -p "$PRIMARY_PORT" -U "$PG_USER" -d "$PG_DB" <<'SQL'
SELECT format('CREATE ROLE %I WITH REPLICATION LOGIN PASSWORD %L', :'repl_user', :'repl_pass')
WHERE NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = :'repl_user') \gexec
SELECT format('ALTER ROLE %I WITH REPLICATION LOGIN PASSWORD %L', :'repl_user', :'repl_pass') \gexec
SQL
  gosu postgres env PGPASSWORD="$REPL_PASSWORD" pg_basebackup \
    -h "$PRIMARY_HOST" -p "$PRIMARY_PORT" -U "$REPL_USER" \
    -D "$PGDATA" -Fp -Xs -R
fi

exec gosu postgres postgres \
  -c shared_preload_libraries=pg_stat_statements \
  -c pg_stat_statements.track=all \
  -c hot_standby=on \
  -c max_wal_senders=10 \
  -c max_replication_slots=10
