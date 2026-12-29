# Coverage: testcase review of CUBRID/cubrid-testcases-private-ex#5958

Snapshot: `4ccc2e808d6c2096eccdc40a4a0e72f828a46512` to `2e2225c0fd1337aacf1e824b27d9e8bd0ca9b4eb`. Findings are in [pr-5958-review.md](pr-5958-review.md).

| Path or question | Owner | What was checked | Evidence | Result |
|---|---|---|---|---|
| `cases/write_eio_shim.c` | Shim reviewer (Opus) | Interposition, filters, thread safety, hold, `errno` | Source and a standalone probe | OK |
| `cases/cbrd_28526.sh`, scenarios A to D | Both reviewers, coordinator | Engine path of each verdict with and without the fix | Source and contained runs on both engines | OK; `N-01`, `N-02` |
| `cases/cbrd_28526.sh`, script logic | Script reviewer (Sonnet) | Parsing, counting, abort paths, cleanup, wait limits, POSIX mode | Source and function probes | OK; `N-03` |
| Rulebook under `shell/` | Script reviewer | Every rule that applies to a new testcase | Source and `cubrid-tc-rules-check` | OK; `N-04`, `N-05` |
| Shared question: false NOK, false OK, or a hang | Both reviewers | Background writers, daemons, log rotation, load | Independent answers, then runs under load | Both: none on a correct engine. False OK: `N-01`, `N-03` |
| Concurrency, storage, recovery, and HA of the engine change | Not applicable here | The PR changes no engine code | [pr-9342-review.md](pr-9342-review.md) covers it | Not applicable |

## Reviewer candidates and their outcome

| Candidate | Outcome |
|---|---|
| Issue path reachable (proposed P2) | Confirmed by a run and kept as `N-01`. Lowered to P3: it is a missing check that the PR discloses, and no verdict is wrong. |
| Stale-copy flush not listed (proposed P2) | Kept as `N-02`, P3, for the same reason |
| Description of what D proves on develop | Merged into the section on verdicts without the fix |
| INFO line, unanchored grep, unchecked error report | Kept as `N-04`, `N-03`, `N-05` |
| 60-second limit for the restart after a crash | Dropped: two passes under extreme load |
| Standalone mode of `cubrid tde` not run | Dropped: the issue concerns the server's flush paths |
| Crash files kept after a NOK | Dropped: it adds duplicate NOK lines only on a run that already fails |
