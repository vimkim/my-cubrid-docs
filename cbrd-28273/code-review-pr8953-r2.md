# Code review (round 2): CUBRID/cubrid#8953 (CBRD-28273) at `51493c160c`

- **Goal:** the second `cubrid-pr-flow` self-review gate for [CUBRID/cubrid#8953](https://github.com/CUBRID/cubrid/pull/8953), attempt 2. The review first checks the delta since round 1 (`a2bdd0e3c7..51493c160c`). That delta adds one test, adds a header note and fixes a comment. The review then confirms that the full test-only change still holds at the new head.
- **Most consequential result:** no confirmed defect. The new test `AlterOverTheFirstNextValueKeepsStartedFromThePage` reaches the `started` half of the merge condition in `serial_row_write_keep_value ()`, which no earlier test reached. Two mutations of that half (M4, M5) each fail only the new test, and the four earlier tests still pass. All runs at the pinned head passed.
- **Round 1:** [code-review-pr8953.md](code-review-pr8953.md), at head `a2bdd0e3c7`, found no confirmed findings and no blocking items. This round has no prior blocking defect to verify. Round 1's non-blocking items 2 and 3 are fixed in this delta. Items 1 and 4 were declined in [review-followup-pr8953.md](review-followup-pr8953.md) with stated reasons, and this round does not raise them again.

## Snapshot

| Item | Value |
|---|---|
| Repository | `CUBRID/cubrid` |
| PR | [#8953](https://github.com/CUBRID/cubrid/pull/8953): author `vimkim`, open (not draft), base `develop` |
| Base (`develop`, PR metadata) | `a76b0c0f689b3148eb70d63901817872bfbdd3ce` |
| Head | `51493c160cc37faffe3af621dbad44ed5d201de4` |
| Merge base | `64f49d205457b91858c125c99513f1e372ef15ef` |
| Full comparison | `git diff 64f49d205457b91858c125c99513f1e372ef15ef 51493c160cc37faffe3af621dbad44ed5d201de4` (patch SHA-256 `eccd1fd39c94cfd3255861393f1bb046390bdf710bbf29d452b6120ee7f93623`) |
| Delta comparison | `git diff a2bdd0e3c7faf948620d00515f30fc9f44660ce9 51493c160cc37faffe3af621dbad44ed5d201de4` (patch SHA-256 `5ebc33de1afd06d047e1b798ba477e4cf816324d95595c42833a795e01550f18`) |
| Changed paths (full) | `unit_tests/oos/sql/CMakeLists.txt` (M, +9/−2) and `unit_tests/oos/sql/test_oos_sql_serial_keep_form.cpp` (A, +646). No product code, renames, deletions, submodules or binaries. |
| Changed paths (delta) | `CMakeLists.txt`: the comment now says the serial binaries share `oosserialdb`. `test_oos_sql_serial_keep_form.cpp`: an SA-mode header note, `s_merge_first` in `SERIAL_NAMES`, and the new test (+58/−1). |
| Linked TC PRs | [cubrid-testcases#4731](https://github.com/CUBRID/cubrid-testcases/pull/4731) (`75a8ec088b`) and [cubrid-testcases-private-ex#5460](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/5460) (`f6485b4c03`). Both are drafts with `changedFiles: 0`. |
| Review date | 2026-12-05 (Asia/Seoul). Before publication the base and head were rechecked and had not moved. |

## Verdict and follow-up

- **Verdict:** `no-confirmed-findings`. P0 0, P1 0, P2 0, P3 0.
- **Follow-up review required:** no. Every assigned invariant has a terminal result. The new test's safety facts were checked by running the test and by mutation replay.
- **Blocking count:** 0. Three non-blocking suggestions are listed [below](#non-blocking-suggestions-minor_findings).
- **Decision required:** no. This round raised no trade-off between design or specification choices.

## What the delta does

| Test (new) | Branch | Product path (pinned source) |
|---|---|---|
| `AlterOverTheFirstNextValueKeepsStartedFromThePage` | DDL merge when only `started` differs | **CREATE SERIAL ... NOCACHE:** writes `current_val` 1 and `started` 0 (`execute_statement.c:2141`).<br>**ALTER SERIAL ... INCREMENT BY 10:** sets only `increment_val`, because `cur_val_change` is false (`execute_statement.c:2947-2951`, `:3227-3247`). It does not set `serial_restart` (`:1231`, `:1246`, `locator_cl.c:4869`). Under READ COMMITTED the ALTER stays in the workspace (`object_template.c:2754-2759`).<br>**Server-side NEXT VALUE:** first issue (`serial.c:1500-1526`). `started` goes 0→1 and `current_val` stays 1 (`:1561`).<br>**Commit flush:** `heap_update_logical` → `serial_row_write_keep_value` ([`serial.c:2585`](https://github.com/CUBRID/cubrid/blob/51493c160cc37faffe3af621dbad44ed5d201de4/src/query/serial.c#L2585)). `current_val` is equal, but `started` differs (1 against 0), so the merge sets both from the page (`:2590-2594`). |

The two earlier DDL-merge tests always start from `started` 1 and reach the merge only through a `current_val` difference (1 against 2). Before this delta, the `&& old_started == new_started` term of the early-return condition and the `heap_attrinfo_set` of `started_id` had no failing test. Greptile thread r4799450477 raised this gap. The author's follow-up added this test for it ([review-followup-pr8953.md](review-followup-pr8953.md)).

## Safety facts and effects outside the diff

| # | Safety fact | Evidence | Level |
|---|---|---|---|
| S1 | The new test reaches the started-only merge. Its preconditions make it fail loudly if the path changes: `before.started == 0`, `unflushed.increment_val == 1`, and `issued_row.current_val == 1 && started == 1`. | Both reviewers traced the path from source independently (shared question Q1). Coordinator mutation replay: M4 and M5 below. | 4 |
| S2 | The test fails when either half of the `started` merge breaks. The four earlier keep-form tests and the eight sibling tests do not catch that break. | Coordinator: M4 and M5 each fail only the new test, at `:628` (`merged.started` 0, expected 1) and `:634` (`next_value` 1, expected 11). The other 12 gtest cases pass. | 4 |
| S3 | The expected values 1/1/1/10/11 follow from the code. They are not coincidences. | semantics-recovery F4–F6 (source). The run passed. | 4 |
| S4 | The new test leaks nothing on an early `ASSERT` return. `issued` starts as NULL, and `pr_clear_value` runs on every success path. `TearDown` aborts the transaction and drops `s_merge_first`, which is now in `SERIAL_NAMES`. The row stays inline, so no OOS chain can be left behind. | test-systems (source) | 3 |
| S5 | The delta does not regress the earlier tests or the sibling binaries that share `oosserialdb`. | Coordinator: `--repeat until-fail:10`, `--schedule-random` ×5, and `GTEST_SHUFFLE=1 GTEST_REPEAT=3` all passed. | 4 |
| S6 | The new header note is accurate in substance. SA's `lock_get_object_lock` returns `X_LOCK` (`lock_manager.c:9856-9857`), so `own_sysop` and `flush_mark` are false (`serial.c:1689-1699`). The replication block is SERVER_MODE only (`:1741-1765`). | Both reviewers (source). One wording nit is under [suggestions](#non-blocking-suggestions-minor_findings). | 3 |

No product behavior changes. HA and replication are not applicable: the PR touches no log record, replication item or server path.

## Coverage and verification

### Checks run (coordinator)

Configuration: disposable detached worktree `~/gh/cb/CBRD-28273-review-mutation` at `51493c160c`, preset `debug_gcc`, `UNIT_TEST_OOS=ON`, its own install prefix and `CUBRID_DATABASES`.

| Check | Command / configuration | Result |
|---|---|---|
| Build | `ninja -k 0`, then `cmake --install .` | **Pre-existing failure, not caused by this PR:** `test_oos_vacuum_server.cpp` and `test_oos_real_vacuum_server.cpp` do not compile (#8251; the fix #8895 is open). `pl_build` (gradle) also failed in this environment: the Java toolchain was not on `PATH` when CMake reconfigured. The SA unit tests do not use it. Every other target built. |
| ctest | `ctest --no-tests=error --output-on-failure -R test_oos_sql_serial` | **Passed** 5/5: setup, `serial`, `serial_rollback`, `serial_keep_form` (5/5 gtest cases), cleanup |
| Repeat | `--repeat until-fail:10` | **Passed** 10/10 |
| Order (ctest) | `--schedule-random` ×5 | **Passed** 5/5 |
| Order (gtest) | `GTEST_SHUFFLE=1 GTEST_REPEAT=3` (seeds 7103–7105) | **Passed** 15/15 test runs |
| Mutation M4 (replay of the author's M4) | `serial.c:2593`: `heap_attrinfo_set (…, started_id, old_started, …)` → `error = NO_ERROR;` | **Detected.** Only `AlterOverTheFirstNextValueKeepsStartedFromThePage` fails, at `:628` (`started` 0) and `:634` (next value 1, issued again). 12/13 other cases pass. |
| Mutation M5 (new) | `serial.c:2585`: early return compares `current_val` only, without `&& old_started == new_started` | **Detected.** The same single test fails at `:628` and `:634`. The rest pass. |
| Restore | Revert, rebuild, reinstall, rerun `-R test_oos_sql_serial` | Passed 5/5. The worktree is clean at `51493c160c`. |
| TC rulebook | `cubrid-tc-rules-check --repo ~/gh/cubrid-testcases/develop --pr 8953 --base origin/develop --fetch` | **PASS**, exit 0 (output below) |

M1 and M2 were replayed in round 1 against the same product code. The product code has not changed since, so they were not run again.

### TC PR review

```
cubrid-tc-rules-check origin/tc/pr-8953 (75a8ec088b) vs origin/develop (merge-base 8cb80a6046)
PASS: 0 error(s), 0 warning(s), 0 waived, 0 TC file(s) checked, 0 skipped
Format only: label truth, the bug path, placement, and known wrong results need a reviewer.
exit=0
```

- **What the branches hold:** `tc/pr-8953` in `cubrid-testcases` (`75a8ec088b`) and in `cubrid-testcases-private-ex` (`f6485b4c03`) holds only the bot commit `chore: Initialize TC branch for PR #8953`. `git diff origin/develop...origin/tc/pr-8953` is empty in both repositories.
- **Rulebooks read** (from `origin/develop`): `AGENTS.md`, `sql/AGENTS.md`, `sql/rules/test-perspectives.md`, `sql/rules/writing-rules.md`, `shell/AGENTS.md`, `shell/rules/*.md`.
- **Rulebook judgment:** the PR adds no labels, Coverage lines, answer files or placements, so the judgment has nothing to check. No breach.
- **Where the checks belong:** `sql/rules/test-perspectives.md` places concurrency in isolation TCs and restarts in shell TCs. The started-only merge needs a NEXT VALUE between the ALTER's workspace write and its commit flush, inside the same transaction. SQL cannot produce that order, so the unit test is the right layer. The SA-mode header note now records this limit.
- **Closing the TC PRs:** `sql/AGENTS.md` says to close the Draft TC PR when the engine PR changes no TC. The personal policy overrides that rule: both TC PRs stay open until `/cubrid-pr-merge`.

### Coverage

| Path / invariant | Owner | Evidence | Result | Remaining |
|---|---|---|---|---|
| Delta, new test: C++ lifetimes, cleanup, API use, `SERIAL_NAMES` | test-systems (Opus) | Source (level 3); build | Clear | — |
| New test reaches the started-only merge and fails when it breaks (shared Q1) | test-systems (Opus) + semantics-recovery (Sonnet), each independently | Source by both, same conclusion; coordinator M4 and M5 | Clear (level 4) | — |
| ALTER INCREMENT BY: no `serial_restart`, unflushed under READ COMMITTED | semantics-recovery | Source (F2, F3) and the test's own precondition | Clear | — |
| SA-mode header note | both | Source | Accurate (wording nit) | Suggestion 3 |
| CMake comment fix | test-systems | Source | Clear | Its twin in `test_oos_sql_serial.cpp:23` (suggestion 1) |
| Regression of the earlier tests and the sibling binaries | coordinator | repeat, random schedule, shuffle | Clear | — |
| Rest of the file (unchanged since round 1) | round-1 coverage | Round-1 report; rerun at this head | Clear | — |
| Concurrency (CS mode), crash redo | — | Out of scope by design (SA) | N/A | Round-1 items, declined in the follow-up |
| Storage/performance, HA | — | No product path change | N/A | — |
| TC PRs `tc/pr-8953` (both repositories) | coordinator | Checker PASS; both diffs empty | Clear | — |

### Coverage limits

- `gha-ci` does not run ctest, so this test does not run in PR CI. The PR body states this.
- SA mode only (now stated in the file header). There is no crash-redo variant.

## Confirmed findings

None.

## Non-blocking suggestions (`minor_findings`)

1. **Stale sibling comment** (test-systems and semantics-recovery; pre-existing, outside the diff). `unit_tests/oos/sql/test_oos_sql_serial.cpp:23` still says "this binary owns oosserialdb". The delta fixed the CMake twin of this line, and `test_oos_sql_serial_rollback.cpp:25` already says "shares".
2. **Weaker post-merge check than its siblings** (test-systems). The new test checks `has_oos` false but not `comment_is_oos` false. The shared helper checks both (`test_oos_sql_serial_keep_form.cpp:544-545`). Adding `EXPECT_FALSE (merged.comment_is_oos);` would keep the three DDL tests uniform.
3. **Header wording** (semantics-recovery). "There NEXT VALUE always holds the serial's X_LOCK" describes a constant stub: SA takes no lock, and `lock_get_object_lock` returns `X_LOCK`. The "so" also covers the replication branch, which is compiled out by `#if defined (SERVER_MODE)` whatever the lock. A more exact wording: "SA reports X_LOCK for every row and compiles out the SERVER_MODE branches".

Both reviewers mentioned a fourth point: the new test repeats about 25 lines of `alter_over_a_concurrent_next_value ()`. Both advised against changing it, because the test reads more clearly inline. This review does not list it as a finding.

## Unverified risks and dropped candidates

- **Unverified risks:** none.
- **Candidates:** test-systems 0, semantics-recovery 0. Nothing was dropped.
- **Rejected hypotheses** (both reviewers, with source evidence; the coordinator's replay confirms the first three):
  - the ALTER rewrites `started` or sets `serial_restart`
  - the ALTER is flushed at once
  - the early return fires because `current_val` is equal
  - the first NEXT VALUE moves `current_val`
  - a cache entry hides the page (NOCACHE)
  - the row is not `REC_HOME`
  - `serial_Num_attrs` is not loaded and deactivates the merge
  - a stale `serial_restart` flag leaks from an earlier test
  - astyle reformats line 69 (semantics-recovery ran the CI flags on a scratch copy and the diff was empty)
- **Pre-existing items:** the vacuum_server compile break (#8251 / #8895) and the stale comment in suggestion 1.

## Budget accounting

- **Mode:** bounded. There was no explicit user budget, and no hard cap was enforced. Each reviewer had a target of about 20 minutes.
- **Agents:** 2 reviewers, read-only. There were no retries and no continuation agents.
  - test-systems (Opus): about 90k subagent tokens, 23 tool uses, 2.0 min.
  - semantics-recovery (Sonnet): about 212k subagent tokens, 47 tool uses, 5.3 min.
- **Coordinator:** usage was not measured. Account-wide telemetry cannot be attributed to this review.
- **Reservation:** the coordinator reserved time for one build, five check types and two mutation build/test cycles, and stayed within it.
- **Model diversity:** Opus and Sonnet, from the pstack `interrogate reviewers` pool, answered shared question Q1 independently. Both concluded that the path is reached and that both mutations are caught. The coordinator's replay then confirmed this by execution.

## Artifacts

Raw logs, reviewer reports and probes stay in the local run directory `~/.local/state/cubrid-code-review/runs/pr-8953-51493c160c-a2/`: `manifest.md`, `coverage.md`, `reviewer-*/report.md`, and `evidence/` (build and ctest logs, `mut-M4-started-set.*`, `mut-M5-started-compare.*`, `tc-rules-check.txt`). This report repeats the decisive outputs.
