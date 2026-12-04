# Code review: CUBRID/cubrid#8953 (CBRD-28273) — tests for OOS stub reuse and DDL merge in `_db_serial` writes

- **Goal:** self-review gate for the draft PR ([CUBRID/cubrid#8953](https://github.com/CUBRID/cubrid/pull/8953)). The review checks that the new GoogleTest really exercises the two keep-form branches it names, that it fails when those branches break, and that it is safe in the shared `oosserialdb` fixture.
- **Most consequential result:** no confirmed defect. The coordinator built the pinned head and ran the test, and it passed. A replay of the PR's two main mutations (M1, M2) against product code made the intended tests fail. Shuffled order and random ctest scheduling passed.

## Snapshot

| Item | Value |
|---|---|
| Repository | `CUBRID/cubrid` |
| PR | [#8953](https://github.com/CUBRID/cubrid/pull/8953) (draft, author `vimkim`, base `develop`) |
| Base (`develop`) | `a76b0c0f689b3148eb70d63901817872bfbdd3ce` |
| Head | `a2bdd0e3c7faf948620d00515f30fc9f44660ce9` |
| Merge base | `64f49d205457b91858c125c99513f1e372ef15ef` |
| Comparison | `git diff 64f49d205457b91858c125c99513f1e372ef15ef a2bdd0e3c7faf948620d00515f30fc9f44660ce9` |
| Patch SHA-256 | `99d6df5eae3ccc1a9d521ea2d41ce4dc740b78e74f2765a60aeeff03b2043a11` |
| Changed paths | `unit_tests/oos/sql/CMakeLists.txt` (M, +7), `unit_tests/oos/sql/test_oos_sql_serial_keep_form.cpp` (A, +590). No product code, renames, deletions, submodules, or binaries. |
| Linked TC PRs | [cubrid-testcases#4731](https://github.com/CUBRID/cubrid-testcases/pull/4731) and [cubrid-testcases-private-ex#5460](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/5460). Both are drafts with `changedFiles: 0`. |
| Review date | 2026-12-04 (Asia/Seoul) |

## Verdict and follow-up

- **Verdict:** `no-confirmed-findings`. There are no P0, P1, P2 or P3 defects.
- **Follow-up review required:** no. Every assigned invariant has a terminal result. The two branches were checked by execution, both by running the test and by replaying mutations against it.
- **Blocking count:** 0. The non-blocking suggestions are listed [below](#non-blocking-suggestions-minor_findings).

## What the change does

The PR adds one SA-mode GoogleTest binary, `test_oos_sql_serial_keep_form`, with 4 tests. It shares the 4K-page `oosserialdb` fixture with `test_oos_sql_serial` and `test_oos_sql_serial_rollback`. It changes no product code.

| Test | Branch claimed | Product path reached (pinned source) |
|---|---|---|
| `NextValueKeepsTheStubOfAnOosComment` | OOS stub reuse | `xserial_get_next_value_internal` → `serial_update_serial_object` → `heap_attrinfo_transform_to_disk_keep_form` → `heap_attrinfo_keep_column_form` copies the stub into `plan.reused_stub` ([`heap_file.c:14866`](https://github.com/CUBRID/cubrid/blob/a2bdd0e3c7faf948620d00515f30fc9f44660ce9/src/storage/heap_file.c#L14866)), and the writer emits it at `heap_file.c:15828`. The test covers commit, rollback (redo-only row), clean restart, and NEXT VALUE after the restart. |
| `CachedBlockWritesKeepTheStubOfAnOosComment` | Stub reuse through cache-block writes and the shutdown write-back | `serial_fast_refill` → `serial_update_cur_val_of_serial` → `serial_store_cur_val_of_serial`. At shutdown, `serial_flush_cache_pool` (`boot_sr.c:3184`) writes back the last issued value, 4. |
| `AlterOverAConcurrentNextValueKeepsThePageValueInline` | DDL merge (inline row) | The ALTER stays in the workspace under READ COMMITTED (`object_template.c:891`). The server-side `serial_get_next_value` moves `current_val` to 2. The commit flush reaches `heap_update_logical` → `serial_row_write_keep_value` ([`serial.c:2528`](https://github.com/CUBRID/cubrid/blob/a2bdd0e3c7faf948620d00515f30fc9f44660ce9/src/query/serial.c#L2528)), which merges the page's `current_val` and `started`. |
| `AlterOverAConcurrentNextValueWritesAnOosRowInline` | DDL merge (page row has an OOS comment) | Same as above. The merged row follows the inline client row, and the commit postpone (`RVOOS_RECLAIM_POSTPONE`) reclaims the replaced chain. |

## Safety facts and effects outside the diff

| # | Safety fact | Evidence | Level |
|---|---|---|---|
| S1 | Each test fails if its branch is skipped. A precondition proves the branch was reached: the stub tests check `has_oos`, `comment_is_oos`, `stub_parsed` and OOS count `start+1`, and the DDL tests check that the ALTER is unflushed (`increment_val == 1`) and that the page moved (`current_val == 2`). | Both reviewers (source). The coordinator's mutation replay (below) confirms it. | 4 |
| S2 | OOS record counts do not depend on timing. In SA mode `_db_serial` updates and deletes take the non-MVCC path, which reclaims chains through a commit postpone, not through vacuum. | semantics-recovery: `heap_file.h:289-294`, `heap_file.c:31035-31041`, `heap_oos.cpp:1043-1085`, `oos_file.cpp:4258-4420`. Coordinator: 10 repeats, 3 shuffled iterations, and 5 random schedules all passed. | 4 |
| S3 | The test leaks no page fix, scan cache, attrinfo or query result on an early `ASSERT` return. `read_serial_row` uses an RAII `scan_end`, and `lay_out_comment_in_oos` ends its resources before its only assert. | test-systems (source) | 3 |
| S4 | The engine API calls match the pinned signatures (`locator_attribute_info_force`, `heap_next`, `heap_get_visible_version`, the stub helpers). The test builds without warnings-as-errors failures. | test-systems; coordinator build | 4 |
| S5 | A clean run leaves `oosserialdb` ready for the sibling binaries in any order. | Coordinator: `--schedule-random` × 5, including 2 runs with `keep_form` first; all passed. | 4 |
| S6 | The expected values (4/7/8, 3/6/4/5, 2/12/10) follow from the code and are not coincidences. Rollback keeps issued values because SA takes no sysop and the row is logged redo-only (`serial.c:1692`, `:1731`). | semantics-recovery (source); the run passed | 4 |

No product behavior changes. HA and replication are not applicable: the PR touches no log record, replication item or server path.

## Coverage and verification

Per-path detail is in [coverage.md](#coverage) (reproduced at the end of this report).

### Checks run (coordinator, pinned head `a2bdd0e3c7`, preset `debug_gcc`, `UNIT_TEST_OOS=ON`)

| Check | Command / configuration | Result |
|---|---|---|
| Build | `just configure-build-and-install`, then `ninja -k 0` plus the coordinator `install` | **Pre-existing failure, not caused by this PR:** `test_oos_vacuum_server.cpp` and `test_oos_real_vacuum_server.cpp` do not compile. `heap_alloc_new_pages ()` gained a `bestspace` argument in #8251, and the fix PR #8895 is still open. Every other target built, including `test_oos_sql_serial_keep_form`, and was installed. |
| Fixture env | CMake re-configure with `CUBRID_DATABASES` set to a scratch directory | The OOS fixtures capture `CUBRID_DATABASES` at configure time (`unit_tests/oos/CMakeLists.txt:106`). This is tooling behavior, not a PR issue. |
| ctest | `ctest --no-tests=error --output-on-failure -R test_oos_sql_serial` | **Passed** 5/5: setup, `serial` (3 tests), `serial_rollback` (5), `serial_keep_form` (4/4, 2.07 s), cleanup. |
| Repeat | `--repeat until-fail:10` | **Passed** 10/10 |
| Order (gtest) | `GTEST_SHUFFLE=1 GTEST_REPEAT=3` (seeds 79455–79457) | **Passed** 12/12 test runs (keep_form binary 9.07 s for 3 iterations) |
| Order (ctest) | `--schedule-random` × 5 | **Passed** 5/5. `keep_form` ran first twice. |
| Mutation M1 | `heap_attrinfo_keep_column_form`: `memcpy (plan.reused_stub, …)` → `memset (…, 0, …)` | **Detected**. The 2 stub tests fail: NEXT VALUE error `-1396`, the stub changed, and the comment is unreadable. The OOS-row DDL test also fails, because its server-side NEXT VALUE uses stub reuse too. |
| Mutation M2 | `serial_row_write_keep_value`: `return NO_ERROR;` after `assert (write->active);` | **Detected**. The 2 DDL tests fail with `current_val` 1 and next value 11. The 2 stub tests pass, as expected. |
| Mutation M3 | The merge uses `heap_attrinfo_transform_to_disk` | Not replayed. This is the author's claim only. |
| TC rulebook | `cubrid-tc-rules-check --repo ~/gh/cubrid-testcases/develop --pr 8953 --base origin/develop --fetch` | **PASS**, exit 0 (output below) |

The mutations ran in a disposable detached worktree at the pinned head with its own install prefix and database directory. The worktree was reverted after the runs. The submitted checkout was never edited.

### TC PR review

```
cubrid-tc-rules-check origin/tc/pr-8953 (75a8ec088b) vs origin/develop (merge-base 8cb80a6046)
PASS: 0 error(s), 0 warning(s), 0 waived, 0 TC file(s) checked, 0 skipped
Format only: label truth, the bug path, placement, and known wrong results need a reviewer.
exit=0
```

- `tc/pr-8953` in both `cubrid-testcases` (`75a8ec088b`) and `cubrid-testcases-private-ex` (`f6485b4c03`) holds only the bot's `chore: Initialize TC branch` commit. Both TC PRs have `changedFiles: 0`. The reviewer reads the rulebooks from `origin/develop`: `AGENTS.md`, `sql/AGENTS.md`, `sql/rules/*.md`, `shell/AGENTS.md`, `shell/rules/*.md`. With no labels, Coverage lines, answer files or placement, there is nothing for the rulebook judgment to check. No breach.
- The rulebook places restart and concurrency checks in shell and isolation TCs. The OOS-stub branch needs an `_db_serial` row that a pre-CBRD-28073 build wrote. The DDL-merge branch needs a NEXT VALUE between the ALTER's client write and its commit flush. The PR states that neither can be reached through SQL alone, so the unit test is the appropriate layer. A CS-mode isolation scenario for the concurrent DDL merge is a possible future addition (see the suggestions).
- Per the personal policy, both TC PRs stay open until `/cubrid-pr-merge`. The `sql/AGENTS.md` rule "close the Draft TC PR when the engine PR changes no TC" is overridden by that policy.

### Coverage limits

- `gha-ci` does not run ctest, so this test does not run in PR CI. The PR body discloses this and leaves CI integration as a separate decision. This review does not block on it.
- SA mode only. See suggestion 3 below.
- The "restart" steps are clean shutdowns. No crash-redo path is exercised. See suggestion 4 below.
- The third keep-form caller, `serial_repl_rebuild_image` (SERVER_MODE and HA), is out of scope. The PR does not claim it.

## Confirmed findings

None.

## Non-blocking suggestions (`minor_findings`)

1. **Cascade of sibling failures after an aborted `keep_form` run** (test-systems C1, semantics-recovery P3-C; source only, evidence level 3).
   - `test_oos_sql_serial` asserts an absolute OOS record count of 0 on the shared `oosserialdb` (`test_oos_sql_serial.cpp:84-86`, `:104`, `:126`, `:139`).
   - If `keep_form` crashes or times out after `lay_out_comment_in_oos` and before `TearDown`, an `s_keep_*` or `s_merge_oos` row and its chain remain. A sibling scheduled later would then fail with a misleading message.
   - Under M1 the coordinator observed that `TearDown`'s leak check increases cumulatively (0→1→2→3) inside `keep_form`. This shows that a broken run does leave chains behind.
   - This matters only for diagnostics on a run that has already failed. Option: have the siblings measure a baseline, or drop the `keep_form` serial names in their `SetUp`.
2. **Stale CMake comment.** `unit_tests/oos/sql/CMakeLists.txt:124` still says "this binary owns oosserialdb", but three binaries now share it. This line predates the PR. A one-line edit to "shared by the serial binaries" would match the new entry's own comment.
3. **Coverage is SA-only** (semantics-recovery P3-A).
   - SA's `lock_get_object_lock` always returns `X_LOCK`. NEXT VALUE therefore never takes the SERVER_MODE own-sysop, flush-mark and replication branches (`serial.c:1689-1706`, `1741-1775`).
   - The DDL tests model a same-transaction NEXT VALUE, not a second session racing under the latch.
   - Option: say "SA mode only" in the test header, and consider a CS-mode isolation TC for the concurrent ALTER/NEXT VALUE case.
4. **No crash-restart variant** (semantics-recovery P3-B). `restart_database` is a clean shutdown (`log_final` sets `is_shutdown`), so no redo runs. A crash variant modeled on `sql/test_oos_sql_crash_recovery.cpp` would also cover redo of the redo-only keep-form row that carries the stub.

## Unverified risks and dropped candidates

- **Unverified risks:** none material.
- **test-systems C2** (`ASSERT_EQ (record.type, REC_HOME)` may be stricter than the property under test): dropped. A relocated row would make the test fail loudly, never pass vacuously. On a nearly empty 4K page with non-MVCC deletes the merge does not relocate the row, and every run passed.
- **Rejected by both reviewers, with evidence:**
  - a use-after-free from destructor order in `read_serial_row`
  - allocator mismatch without `enter_server ()`
  - ALTER flushed immediately (the default isolation is READ COMMITTED)
  - NEXT VALUE self-locking in SA
  - vacuum-dependent OOS reclamation
  - rollback undoing NEXT VALUE in SA
  - shutdown write-back after the log flush
  - FAST versus SLOW cache paths changing the counts
- **Dropped counts:** test-systems 1 (C2), semantics-recovery 0. Pre-existing items: the vacuum_server compile break (#8251 / #8895) and the stale CMake comment.
- **Open questions:** none.

## Budget accounting

- Mode: bounded. No explicit user budget and no hard cap was enforced.
- Agents: 2 specialist reviewers. There were no retries and no continuation agents.
  - test-systems (Opus): about 152k subagent tokens, 46 tool uses, 6.0 min.
  - semantics-recovery (Sonnet): about 294k subagent tokens, 61 tool uses, 10.0 min.
- Coordinator usage: not measured. Account-wide telemetry cannot be attributed to this review.
- The coordinator reserved time for the build, five ctest runs, and two mutation build/test cycles, and stayed within that reservation. Targets (about 25–30 min per reviewer) were met.
- Model diversity: Opus and Sonnet, from the pstack `interrogate reviewers` pool. The shared challenge question (whether each branch is really reached) was assigned to both reviewers independently, and both concluded it is reached. The mutation replay then confirmed this by execution.

## Coverage

| Path / invariant | Owner | Evidence | Result | Remaining |
|---|---|---|---|---|
| `test_oos_sql_serial_keep_form.cpp`: C++ lifetimes, cleanup, buffer bounds, API contracts | test-systems (Opus) | Source (level 3), build | Clear | — |
| Same file: stub-reuse branch reached and validated (shared question) | semantics-recovery (Sonnet) + test-systems (Opus) | Source by both; coordinator M1 replay | Clear (level 4) | — |
| Same file: DDL-merge branch reached and validated (shared question) | semantics-recovery + test-systems | Source by both; coordinator M2 replay | Clear (level 4) | M3 not replayed (optional) |
| Expected values, rollback, restart, OOS reclaim timing | semantics-recovery | Source plus repeated runs | Clear | Crash-redo is out of the test's scope (suggestion 4) |
| `CMakeLists.txt` registration vs `unit_tests/oos/AGENTS.md` | test-systems | Source; ctest registration ran | Clear | Stale comment at line 124 (suggestion 2) |
| Shared `oosserialdb` interaction with sibling binaries | test-systems + coordinator | `--schedule-random` × 5 | Clear on clean runs | Failed-run cascade (suggestion 1) |
| Concurrency (CS-mode interleaving) | semantics-recovery | Source | Not exercised by design (SA) | Suggestion 3 |
| Storage/performance | test-systems (folded in) | No product I/O path change; test-side page reads only | N/A | — |
| HA | — | No log, replication, or server-path change | N/A | — |
| TC PRs `tc/pr-8953` (both repos) | coordinator | Rules checker PASS; both diffs empty | Clear | — |
