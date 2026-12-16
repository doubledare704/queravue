# ADR 0046 — 1.0 performance budgets

**Status:** Proposed · 2026-12-16 · Owner signed off iteration 19 D8 (option a) on 2026-12-16. Measured numbers per OS are filled in by PR 12 in `docs/perf/iteration-19.md`. Plan: `docs/plans/iteration-19.md`. Related: ADR 0028, 0041, PRD §7.

## Context
The PRD's 150 MB idle target has been unmet since iteration 10. Iteration 18 re-baselined idle app plus core at 210.8 MiB and the idle agent at 43.5 MiB (ADRs 0028 and 0041); the growth is SDK and Flutter engine baseline. Nothing was ever measured on Windows or Linux.

## Decision

1. **Ship 1.0 against the re-baselined idle numbers.** App plus core 210.8 MiB on macOS and the agent 43.5 MiB. Windows and Linux are measured and recorded, and must not exceed macOS by more than 15 %.
2. **Unchanged budgets.** Cold start to a usable window ≤ 1.5 s on each OS from a release build; open a connection and run a query from launch < 5 s (PRD §3.4); 1M-row result ≤ +200 MB; autocomplete ≤ 50 ms.
3. **New budgets.** RBAC list of 5,000 principals: first page ≤ 300 ms, scroll frame p95 ≤ 16 ms; effective grants of one role over 500 tables ≤ 500 ms; update check never on the start path and at most once a day.
4. **PRD §7 amendment.** PR 12 amends the idle line to the measured numbers with the reason, and links this ADR. Holding 1.0 until 150 MB would need a structural change (lazy-loaded core features in a separate process, or dropping SDKs) and is an iteration of its own.
5. **Artifact sizes** are recorded, with no budget.

## To confirm
Windows and Linux idle numbers, DuckDB RSS on both, and the cheap wins found in PR 12.
