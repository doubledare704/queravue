# Schedule evaluation

`core/internal/tasks/schedule` implements ADR 0030 §4, §5, §7 and §8 as pure functions.

- A cron expression whose hour field is not `*` is a fixed-time expression. Each matching wall-clock time becomes one fire: inside a spring-forward gap at the instant the gap ends, inside a fall-back overlap at the first occurrence. Several wall times that map to the same instant fire once.
- An expression whose hour field covers all 24 hours fires at every real instant whose local wall clock matches, so a repeated hour fires twice and a skipped hour does not fire.
- Day-of-month and day-of-week combine with OR when neither field starts with `*`; otherwise both must match.
- `Next` searches at most five years ahead. `FiresBetween` covers `(from, to]`. `Preview` reports the zone offset of each fire.
- Compare wall clocks with `WallClock`, `WallElapsed` and `ClockJumped`; they strip the monotonic reading, which stops during sleep (`docs/agent-spike.md`).
