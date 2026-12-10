# Code review: CUBRID/cubrid-testcases-private-ex#5588 (CBRD-27460 TC) at `8e1867f28e`

Goal: a full first review of [CUBRID/cubrid-testcases-private-ex#5588](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/5588), "[CBRD-27460] Add a TC for the statistics of parallel SHOW CAPACITY and CREATE INDEX workers". It is the TC PR linked to engine PR [CUBRID/cubrid#9054](https://github.com/CUBRID/cubrid/pull/9054) and part of the Batch 3 review unit, due 2026-12-11.

**Status: the PR is a draft (`isDraft=true`).** The TC sync bot (`app/cubrid-tc-sync-bot`) opened it on branch `tc/pr-9054`. Review was requested, so it was reviewed at its current head.

**Result: no blocking defects.** The TC follows the shell rulebook. It checks what the engine fix changes with integer tolerances that fail closed. It passed 12/12 on a debug build of the engine PR head. Eight minor notes are listed below; none of them blocks the PR.

## Verdict and follow-up

- **Verdict:** `no-confirmed-findings`. Confirmed defects: 0. Non-blocking notes: 5 (T1-T5), plus 3 notes on things that need no change (T6-T8).
- **Follow-up review required:** no. CI `/run shell` remains the official CTP-runner confirmation (T1). It is part of the merge handoff, not of this code review.
- **Formal review:** `APPROVE`. This covers code review only; CI and the merge gate are separate.

## Snapshot

| Item | Value |
|---|---|
| Repository | CUBRID/cubrid-testcases-private-ex |
| PR | #5588, `tc/pr-9054` → `develop`, open, **draft** |
| Base / merge base | `616832bb354617542d0cc161b7cff840b7ee68a6` |
| Head | `8e1867f28e557206bb73401e0c2cd0ddeef44e8a` |
| Comparison | `git diff 616832bb354617542d0cc161b7cff840b7ee68a6 8e1867f28e557206bb73401e0c2cd0ddeef44e8a` |
| Changed path | `shell/_40_guava/cbrd_27460/cases/cbrd_27460.sh` (new, +414, mode 100644, ASCII only) |

The remote base and head were rechecked immediately before publication, and both were unchanged.

## What the TC checks

The TC builds a 50,000-row table `t` with index `i_b` once, using `parallelism=8`, `parallel_scan_page_threshold=1`, and `parallel_index_build_page_threshold=64`. It compares parallel SHOW INDEX/HEAP CAPACITY fetches, under trace and under trace plus `@collect_exec_stats`, against a serial run after a restart with `parallelism=0`, using a 0.9..1.1 tolerance. For parallel CREATE INDEX it compares the watched session's `data_page_fetches` with statdump growth, using a 0.95..1.01 tolerance. It also has controls: the parallel settings, the index and heap shape, a parallel CREATE INDEX log line, and checks for no restart, no core and no assert.

## Verification

| Check | Command or identity | Result |
|---|---|---|
| Rulebook read | `AGENTS.md`, `shell/AGENTS.md`, `shell/rules/test-perspectives.md`, `shell/rules/writing-rules.md` at the TC head | Placement under `_40_guava` matches the JIRA type (Improve Function/Performance, Planned Version guava) |
| Format checker | `cubrid-tc-rules-check --repo <tc> --branch 8e1867f28e... --base 616832bb35...` | Exit 0, `PASS`. But the checker implements **SQL rules only**: it skipped this shell file. The manual rulebook review above stands in for it |
| Shell lint | `bash -n`, `shellcheck` | Syntax OK. Only style notes: SC2154 (init.sh variables), SC2035, SC2003 |
| Runtime | Native cubrid-testkit shell run, contained. Engine `8dc82f6df2` debug install, TC `8e1867f28e`, `nproc` 80, attempt `~/tk/r9054a` | **PASS**: `verify` total=1, success=1, fail=0, all 12 checks OK, about 25 s. [Evidence](code-review-pr9054/evidence/tc-run-pr-head-debug.md) |
| Not run | The TC on develop without the fix | The author reports NOK 4 on develop `ce3460333`: trace fetch 4 / 725, heap 7 / 842, exec statistics 6 / 727. The source analysis agrees: develop throws the traced worker arrays away |

Measured values on the debug build (parallel / serial):

| Check | Parallel | Serial |
|---|---|---|
| Traced index capacity, fetch | 2892 | 2896 |
| Traced heap capacity, fetch | 3380 | 3368 |
| Watched + traced index: trace / exec | 2892 / 2914 | 2896 / 2918 |
| Watched + traced heap: trace / exec | 3380 / 3402 | 3368 / 3390 |

CREATE INDEX at `parallel 5`: the session counted 41179 fetches against statdump growth of 41179.

## Cleared risks

- **Fails closed.** Arithmetic is integer `expr` with ×9/×10/×11 and ×95/×100/×101. An empty, zero or garbled measurement (failed csql, failed statdump, missing pid) turns into NOK, never OK. There is no `set -e`.
- **Rulebook mechanics.** The shebang and description block are correct. It follows `init test`/`finish`, uses `change_db_parameter` (restored by `finish`), and cleans up in order: stop, deletedb, remove files, finish. It uses no `sleep` and no `pkill`, and has no hard-coded path or port. Abort paths go through `write_nok`, cleanup, `finish`, then `exit 1`.
- **Develop sensitivity of checks 2-4.** Develop shows about 1% of the serial fetch count, far outside 0.9..1.1. Fetch counts do not depend on buffer warmness, so the restart between phases is harmless. The warm-up of the `SHOW EXEC STATISTICS` compile keeps first-session catalog cost out of the comparison.
- **Stability of check 5b.** Global counters count only while someone watches (perf_monitor.h 1503, 1530). That limits the statdump window to the watched session plus server threads, and `vacuumdb -S` keeps vacuum out. The run measured exact equality.
- **Hidden parameters.** `paramdump --dump-flag=8` prints the server-side hidden parameters in the form the sed expects, and sibling TCs use the same parameters.
- **Run time.** 15-26 s on release, as reported, and about 25 s on debug here. Both are far below the timeout.

## Non-blocking notes (P3 / minor)

- **T1. Not run through the CTP runner (process).** `shell/AGENTS.md` asks for one CTP run with its `.result` read. The author used CTP `init.sh` functions without the runner. This review's native cubrid-testkit run used copied CTP assets and passed, but CI `/run shell` remains the official confirmation.
- **T2. Check 5b cannot see the develop race (acknowledged in the TC).** Its lower bound of 0.95 allows about 5% missing fetches. The develop non-atomic loss is 0.1-0.6%. The check does catch a missing merge (about 48% loss) and a double merge (over 1.01). Tightening the lower bound to about 0.99 would trade sensitivity for flake risk; that is the author's call.
- **T3. Coverage gaps against the engine PR's claims.**
  - Watch-only SHOW CAPACITY (`@collect_exec_stats` without trace) is never measured alone. Every watched session also turns trace on, so reverting the `perfmon_parallel_stats_needed` half of the condition in btree.c or heap_file.c would go unnoticed. The develop loss there is only about 3%, though, which a 0.9..1.1 range could not see anyway.
  - The failing parallel `CREATE UNIQUE INDEX` (merge on failure) is not covered.
  - Nothing proves that the leaf phase ran in parallel: the `btree_sort ... parallel N` line shows only the sort degree.
- **T4. String compression is not pinned.** Sibling TCs 27020_01 and 27020_02 set `enable_string_compression=n` because repeated-character keys changed their index shape. Here a change in the default would only make `index_and_heap_shape` fail loudly with NOK, never pass silently.
- **T5. Style nits.**
  - Line 264 puts `cubrid_createdb` options after the db name. It works through getopt, but the rulebook example puts them first.
  - Line 93 runs `cubrid deletedb` without `< /dev/null`.
  - Line 95 `rm -f *.sql` would delete a `.sql` file if one is ever committed to `cases/`.
  - The DESCRIPTION says statdump counts every server thread. That is true only while someone is watching.

No change needed:

- **T6. N/A path below parallelism 3.** It relies on the CPU count, which the rulebook discourages. It follows the merged precedent 27020_01 and is technically correct: the engine computes degree 0 on 2 or fewer cores. The CI pod has 8 CPUs, and a mis-applied conf aborts with NOK through the threshold check.
- **T7. Hidden parameters.** Already covered under cleared risks.
- **T8. `exit 0` in `not_applicable`.** This is an early exit, which the rule allows.

## Coverage, budget, dropped candidates

- **Coverage:** complete for the single changed file. The rulebook, validity, robustness, shell-correctness and claim-match questions were all assigned to the TC reviewer (sonnet). The coordinator added the runtime replay.
- **Dropped candidates:** none at P1/P2. All 8 reviewer items are kept as T1-T8 above.
- **Budget:** bounded mode with no hard cap. The TC reviewer used about 57 tool calls against a target of about 45, a small overshoot. The runtime worker is shared with the engine review ([engine report](code-review-pr9054.md)).
