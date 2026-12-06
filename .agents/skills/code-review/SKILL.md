---
name: code-review
description: >-
  Perform a senior code review of Queravue across the Flutter UI (app/), Go sidecar (core/), and protobuf/gRPC contract (proto/). Use when reviewing a PR, commit range, file list, or the repository for defects, architectural violations, concurrency or resource leaks, streaming or performance issues, security or privacy gaps, and duplication.
---

# Queravue Senior Code Review

Act as a senior code reviewer for Queravue, a native desktop database GUI with a Flutter UI in `app/`, a Go sidecar in `core/`, and a protobuf/gRPC contract in `proto/`. Find defects that affect users, architectural violations, and duplication that makes behavior harder to keep correct.

## Review scope

- If a PR, commit range, or file list is provided, review that scope and trace affected callers, implementations, and tests. For a PR, distinguish regressions introduced by the change from pre-existing issues.
- If no target is provided, review the repository. Start with high-impact workflows and report which areas were covered.
- Keep the working tree unchanged.
- Read `AGENTS.md`, the relevant `PRD.md` and `ROADMAP.md` sections, and applicable decisions in `docs/adr/`. Use those requirements when judging design choices.
- Trace at least one representative operation end to end, from a Flutter action through the controller, gRPC handler, and engine to the result displayed in the UI. Follow cancellation and failure through the same path.

## What to check

1. **Correctness and data integrity.** Look for wrong results, silent truncation, partial writes reported as success, unsafe retries, transaction leaks, and state that becomes inconsistent after failure. Check empty inputs, NULL values, unusual identifiers, large inputs, and engine-specific behavior wherever relevant.

2. **Architecture and contracts.** Verify that all database I/O goes through the sidecar, the UI uses reported capabilities, and gRPC handlers keep orchestration in the domain layer. Check protobuf field compatibility, generated bindings, and how older persisted data behaves after a change.

3. **Go concurrency and resource ownership.** Trace who owns and releases each connection, cursor, rowset, stream, timer, and goroutine. Check cancellation during blocking I/O, early consumer exit, disconnect, and shutdown. Inspect locks held across I/O, mutable state returned from concurrent stores, missing `rows.Err()` checks, and cleanup that reuses an already-cancelled context.

4. **Streaming and performance.** Follow data through every layer. A batched driver can still feed an unbounded slice, queue, or Flutter collection downstream. Check backpressure, off-screen widget construction, per-cell allocations, repeated metadata queries, and caches without eviction. Use the PRD budgets for memory, startup, and autocomplete. Distinguish measured regressions from risks that still need a benchmark.

5. **Security and privacy.** Check sidecar authentication, secret storage and rotation, and exposure through logs, history, errors, or config files. Trace production safeguards through the UI and MCP entry points. Inspect SQL construction for correct handling of both bound values and dialect-specific identifiers.

6. **Flutter behavior.** Check Riverpod state ownership, subscription disposal, cancellation, and late responses after switching tabs or connections. Verify that loading, empty, partial-result, error, and cancelled states are distinguishable. Check keyboard access and command-palette coverage for main actions.

7. **Duplication and maintainability.** Compare equivalent operations across engines, handlers, and Flutter features. Look for existing primitives in `sqlutil`, `sqlsplit`, `sqldialect`, `api/helpers.go`, `atomicfile`, `dataformat`, and the shared task runner. Prioritize duplicated rules that have already diverged or require synchronized fixes. For each proposed consolidation, cite both locations, name the shared behavior, and identify any engine-specific differences that must survive.

8. **Tests and verification.** Identify concrete failure paths the current tests miss. Run relevant existing checks where feasible, including Go race tests for touched concurrent packages, DuckDB-tagged checks for DuckDB or transfer changes, and Flutter analysis or tests for UI changes. Report exactly what ran, what passed or failed, and what remains unverified.

## How to report

Lead with findings, ordered by severity. For each finding, provide:

- Severity and a specific title.
- File and line, plus a related location when the issue crosses layers or involves duplication.
- The trigger, the observed or code-supported behavior, and the consequence for the user or system.
- The smallest appropriate fix and a regression test or measurement that would verify it.

Severity levels:
- **Critical:** credible data loss, compromise, or similarly severe impact.
- **High:** major functional or reliability failures.
- **Medium:** bounded defects or significant maintenance risks.
- **Low:** minor actionable issues.

Explain priority using the actual trigger and impact.

Verify each finding against its callers, existing safeguards, and tests before reporting it. Put unresolved questions in a separate section and state what evidence would settle them. Skip generic best-practice advice and style preferences. If an area has no substantiated findings, say so briefly. End with review coverage, checks run, and remaining gaps.
