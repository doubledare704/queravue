# Monitoring, slow queries and topology

Behaviour of the monitor tab and `MonitorService` (Iteration 14, ADR 0027). What each engine reads is in [engines/slow-queries-and-topology.md](engines/slow-queries-and-topology.md); grants and quirks are in [engines/monitoring-grants.md](engines/monitoring-grants.md).

## The monitor tab
Open it from the command palette ("Open server monitor", `Cmd+Alt+M`). It has four sections, shown only where the connection has the capability:
- **Dashboard** (`monitor`): metric tiles grouped by connections, throughput, cache, memory, replication, storage and locks, each with a sparkline drawn by a `CustomPainter`. Unset values are gaps, never zero.
- **Activity** (`monitor`): running statements, polled every 2 s while visible. Cancel and Terminate always ask for confirmation and send `confirmed=true`; the monitor's own connection is hidden.
- **Slow queries** (`slow_queries`): the slowest statements by total time, mean time or calls, with a banner per source that is unavailable and the command that turns it on. **Explain** on a row opens the plan view ([explain.md](explain.md)).
- **Topology** (`topology`): members by group with role, state, lag, sync source and the member the session reads from; polled every 5 s while visible.

## How core samples
- A watch opens one extra connection (`queravue-monitor`) from the session's saved config, through the session's SSH tunnel, so a long user statement never delays a sample and no second tunnel opens.
- `WatchMetrics` streams one sample per interval (default 2 s, minimum 1 s) after a backfill from a ring buffer of the last 15 minutes. Counters become rates in core; a counter reset is a gap. A sampling error is sent in-band and sampling continues with backoff; closing the stream stops sampling.
- All metrics of one source come from one round trip where the server allows it.

## Slow queries
A request reads every available source and fails only when none could be read. The default order is total time; the limit is 50 (at most 500). Text can contain literal row data: it is shown, never logged. Setting up a source (the Mongo profiler, `pg_stat_statements`) is a server change. The app shows the exact command, and on a production connection never offers a one-click run.

## Safety
- Cancelling or terminating someone's query always needs `confirmed=true`.
- Monitoring never changes server settings by itself and never resets statistics.
- A missing grant is a `PERMISSION` error naming the grant; a source that is off is `UNAVAILABLE` with a hint. The rest of the dashboard keeps working.

## Budgets
Core adds at most one query per metric source every 2 s. With the dashboard and topology open for 10 minutes, core RSS stays within 20 MiB of its baseline and app RSS within 30 MiB. Measurements: [perf/iteration-14.md](perf/iteration-14.md).

## Try it with a workload
`make workload ENGINE=postgres|mysql|mssql|mongo` builds a table of 2,000,000 rows and runs cheap queries plus three planted slow ones (a full scan on an unindexed filter, a join with no usable index, a sort no index can serve) until Ctrl-C. Open the monitor on the same server and the three show up in Slow queries. Details: [dev/workload/README.md](https://github.com/doubledare704/queravue/blob/main/dev/workload/README.md). The exit tests are `make test-e2e-workload` (app, Postgres and Mongo) and `make test-integration-workload` (core API on Postgres, MySQL, SQL Server and Mongo).
