# Code review — CUBRID/cubrid#8674 + cubrid-testcases-private-ex#5070 (CBRD-28200)

**Goal.** Check "[CBRD-28200] Keep the unique statistics of a prepared transaction across a restart" in depth. Scope:
- Whether 2PC unique-statistics deltas survive a crash and restart, applied exactly once.
- Invariants of log redo/undo, checkpoint and recovery.
- Locking and concurrency edge cases, and resource and error handling.
- Whether TC PR #5070 tests the prepared-transaction restart scenario adequately.

**Most consequential result.** The engine change has no confirmed defect (verified at initial snapshot `aff1baed6394`, delta `681ee7ac4ba8`, delta `54eb489e5b96`, and latest delta `42a798436a1f`, 2026-12-08).
- **Exactly-once:** two reviewers on different models independently concluded that a commit decision applies each delta exactly once at every crash point. The only exception is a TM rollback after an interrupted commit, which violates the protocol and which the PR documents.
- **The new TC catches the bug.** It passes on the PR head (`aff1baed`, `681ee7ac4b`, `54eb489e5b`, and `42a798436a` with TC `560aeafb4`: OK 69/69), fails on the base as the bug predicts, and passed in the PR's CI (`45339799450` and `45852709587`). It needs an engine built with `SUPPORT_XA=true`.

| Item | Value |
|---|---|
| Engine PR | https://github.com/CUBRID/cubrid/pull/8674 (author hornetmj; reviewers lht1199, vimkim) |
| Current snapshot (2026-12-08 KST) | base `develop` `2e2092fc5d0464f5c889c8d570567a8aef84d85c` / head `42a798436a1fa27060646c39eaba83baf7da64c7` / merge-base `2e2092fc5d0464f5c889c8d570567a8aef84d85c` |
| Current comparison | `git diff 2e2092fc5d0464f5c889c8d570567a8aef84d85c 42a798436a1fa27060646c39eaba83baf7da64c7` (sha256 `8076f0cbc406233e353ea345fff47f25784c3b88b6298eb2dbcf04840b4892f1`); same 7 files under `src/transaction/`, +540/−14. Delta since the last approved head `b8cded62461fd7b6afb0a72c99dc6b32e790bf0d`: `git diff 42a798436a^ 42a798436a` (only non-merge commit) plus the 146→148 renumbering in merge `b7a51a2e9c` |
| Prior snapshots | `aff1baed6394` (2026-11-26, +447/−11); `681ee7ac4ba8` (2026-11-27, +451/−11); `54eb489e5b96` (2026-11-28, +465/−11; approval submitted on its clean `develop` merge `b8cded62461f`) |
| TC PR | cubrid-testcases-private-ex#5070 (private), head `560aeafb4a8096010ddde20812c6356ca0e2b4e9` (prior reviewed `9c1d242f5f03e24bd3589547bc3d4081d41b5769`); 2 new shell testcase files (`cbrd_28200.sh`, `XaProbe.java`, +422) |
| Public TC PR | cubrid-testcases#4372, no changed files |

## Verdict and follow-up

- **Verdict: `no-confirmed-findings`.** Recommendation: **APPROVE** (engine PR #8674 at `42a798436a1f`; TC PR #5070 at `560aeafb4a80`), with the remaining non-blocking comments below (new in round 3: `N6`, `N7`, `U3`, `T6`, `P-2`).
- **Follow-up review required: no.** All remaining suggestions are optional.
- **Merge-gate note:** the PR is not vimkim's, so merging belongs to the author. The TC Merge Gate is still open (both TC PRs open).

## Delta re-review, round 3 (2026-12-08 KST, `b8cded62461f` -> `42a798436a1f` / TC `9c1d242f5f03` -> `560aeafb4a80`)

**Result: no confirmed defect in the delta. Every earlier comment is addressed (resolved, or answered with a recorded reason).** The new commit closes the U1 commit-path crash and the N3 suggestion. Its existence check works at sector granularity, so a narrow residual remains (`U3`, pre-existing and narrowed, non-blocking).

### What changed

| Commit | Kind | Change |
|---|---|---|
| `b7a51a2e9c` | `develop` merge, 2 conflicted files | develop took rcvindex 146 (`RVHF_BESTSPACE_MAP_INIT`) and 147 (`RVHF_BESTSPACE_MAP_LINK`). `RVBT_2PC_UNIQUE_STATS` moves to **148**, its `RV_fun` entry moves to the end, and `RV_LAST_LOGID` follows. The entry is byte-identical to the old 146 entry. |
| `8abccd8e94`, `48ea8e936d` | `develop` merges | 0 combined-diff hunks. Every non-recovery PR hunk at `48ea8e936d` is byte-identical to the approved `b8cded62` PR patch once line numbers are stripped. |
| `42a798436a` | review fix, `log_tran_table.c` +85/−13 | (a) `logtb_tran_update_delta_hash_func` skips an index that no longer exists. The new `logtb_unique_stats_index_exists` checks the global stats cache first, then `disk_is_page_sector_reserved (root page) != DISK_INVALID`. (b) A per-index failure no longer stops `mht_map_no_key`. The first error is returned. (c) Prepare leaves out deleted and all-zero entries. When none remain, it writes no 148 record. |
| TC `560aeafb4` | TC change, `cbrd_28200.sh` +34/−12 | Each table gains `w INT UNIQUE` (NULL in every row). The new `check_unique` compares `SHOW INDEX HEADER` columns 6–8 (`Num_oids`, `Num_nulls`, `Num_keys`) of `u` (`rows 0 rows`) and `w` (`rows rows 0`) at every check point. Every INSERT now lists `(id, u, v)`. |

### Earlier comments: status

| ID (round) | Comment | Status at `42a798436a` |
|---|---|---|
| N2 (11-26) | Compatibility wording | Resolved earlier. The text still holds after the 148 renumbering: on an old release binary, `RV_fun[148]` is out of bounds. |
| U1 / 의견 2 (11-26) | Restored BTID whose index is gone | **Resolved on the commit path (`42a798436a`)**: the skip plus continue-after-error. The author's gdb injection (a BTID on a nonexistent volume) crashed before the fix and applied the other two indexes after it. Not reproduced in this review. Residual: `U3`. |
| N3 / 의견 3a (11-26) | Leave zero and deleted entries out of the record | **Resolved (`42a798436a`)**. Equivalence was checked: commit already ignores deleted entries, and `logtb_update_global_unique_stats_by_delta` returns early for an all-zero delta (`log_tran_table.c:5870`). |
| N4 / 의견 3b (11-26) | Producer adjacency assert | Resolved earlier (`a117284`). It still holds when no record is written: nothing is logged between `stats_lsa` and `LOG_2PC_PREPARE`. |
| T1 (11-26) | Wait for checkpoint end (−978) | Resolved earlier (`8f19dbd`). |
| T2 (11-26) | UNIQUE index, null and key counts are only checked by `checkdb` | **Resolved (TC `560aeafb4`)**. 44 `SHOW INDEX HEADER` checks now run per pass. |
| T5 (11-26) | Needs a `CCI_XA` build | Acknowledged, no change. CI uses `build.sh` defaults, so it is unaffected. |
| D1, D2 (11-27) | Length checks before reads | Resolved earlier (`d79390ec95`). |
| P-1 (11-26) | The prepare/commit-decision state is set outside the mutex | Filed as [CBRD-28422](https://jira.cubrid.org/browse/CBRD-28422). Fix in draft PR CUBRID/cubrid#8852. |

### Safety facts checked for the delta

- **The existence check has no false negatives (shared question, 2 independent reviewers, level 3).** For a live permanent index, `disk_is_page_sector_reserved` returns `DISK_INVALID` only for a missing volume, a page id out of range or a clear sector bit, and none of these can hold. `DISK_ERROR` counts as "exists". A cache hit skips the disk check. An ordinary commit therefore never drops stats silently.
- **Lock-free and mutex handling (level 2).** `lf_hash_find` on this `LF_EM_USING_MUTEX` hash returns the entry locked, with the lock-free transaction already ended (`lock_free.c:1255-1305`). The single `pthread_mutex_unlock` is balanced. The new latch order is `m_active_trans_mutex` → volume-header/sector-table READ latch, only on a cache miss. No reverse order was found.
- **Pack arithmetic and the restore parser (level 3).** The buffer is sized for the full count and zero-filled. `length = 4 + 40 × pack.count` is recomputed, and the restore side checks `length == 4 + count × 40`. Older records, which include deleted and zero entries, still parse.
- **Exactly-once with the filtered record (level 3).** An abstract model ran 79,200 schedules: 6 entries, gone-sets, 11 crash plans, interleaved committers and checkpoints. The filtered record gives 0 violations, the same as the unfiltered round-2 model. A negative control with the skip removed gives 54,000 violations. The crash-point table (after the 148 record, after PREPARE, after k of n stats-commit records, after `LOG_COMMIT`, repeated restarts, checkpoint before or after S) holds.
- **Continue-after-error (level 3).** Each per-index failure in `logtb_update_global_unique_stats_by_delta` happens before any in-memory or log mutation. Before, the failing index and every later one were lost. Now only the failing index is lost. The caller still asserts in debug and continues in release, as before.
- **rcvindex 148 (level 4, source-text check).** The enum runs 0..148 without gaps. The 149 `RV_fun` entries match position for position, at HEAD and at every delta commit. Nothing reads `RV_LAST_LOGID`, and no reader compares rcvindex numerically. The HA applier, CDC, flashback, vacuum and `diagdb` handle 148 exactly as they handled 146. Databases holding 146-numbered records from earlier PR heads are refused at boot by the storage-format revision gate (`boot_sr.c:2362`) before recovery runs.
- **The develop merges do not interact with the PR (level 2–3).** `log_recovery_2pc_restore_unique_stats` still runs after parallel redo stops and under `LOG_CS`. Develop's bestspace-map recovery touches only page state. `disk_is_page_sector_reserved` is byte-identical between `6576b556` and `2e2092fc5d04`.
- **TC parsing (level 2, plus a run).** `csql -t --skip-column-names` prints tab-separated data rows only, and columns 6–8 are `Num_oids`, `Num_nulls`, `Num_keys` (`show_meta.c:442-444`). Default index names `u_t_<label>_<col>` match `schema_manager.c`. `SHOW INDEX HEADER` takes `SCH_S_LOCK`, which does not block behind the in-doubt IX locks.

### New non-blocking comments

| ID | Priority | Comment |
|---|---|---|
| N6 | P4, performance, source only (both reviewers found it independently) | `logtb_unique_stats_index_exists` runs **before** the zero-delta early return in `logtb_update_global_unique_stats_by_delta` (`log_tran_table.c:3991` vs `:5870`). Zero entries were a no-op before. Now they pay an `lf_hash_find` and a mutex round trip on every commit, under `m_active_trans_mutex` when the transaction has an MVCCID. Zero entries come from COUNT(*) (`logtb_create_unique_stats_from_repr`), net-zero DML and skip-zeroed entries. A zero entry never populates the cache, so on a cache miss it also pays `disk_is_page_sector_reserved` (two page fixes) on every commit. Suggestion: test `num_oids == num_nulls == num_keys == 0` first and return. This does not change behavior. Not measured. |
| N7 | P4, PR text | The PR body's "수정 후" diagram ("해시 전체를 RVBT_2PC_UNIQUE_STATS…로 기록") and the B2 bullet ("unique 통계 해시 전체를 묶어") still say the whole hash is logged. Since `42a798436a`, deleted and all-zero entries are left out, and no record is written when nothing remains. Section D describes this correctly. |
| U3 | P3, unverified risk, pre-existing and narrowed by this delta | **The gone-index check is sector-granular.** `disk_is_page_sector_reserved` cannot tell which file owns the sector now. If a new file reserves the destroyed index's sector before the coordinator resends its decision, the check passes. `btree_get_unique_statistics` then reads a foreign page; the page type is checked only in debug (`btree.c:6928`). The next checkpoint's `btree_reflect_global_unique_statistics` can write three counts into that page. A new B-tree on **another** class that gets the same BTID would receive T's delta instead; same-class DDL is blocked by the in-doubt IX lock. Before `42a798436a` there was no check at all, and `btree_rv_undo_global_unique_stats_commit` (`btree.c:28777`) uses the same approximation. Suggestion (optional): check the page type and file ownership too, or, when restart undo runs `btree_rv_remove_unique_stats`, mark that BTID `deleted` in the restored hash of every `TRAN_UNACTIVE_2PC_PREPARE` transaction (restart undo is single-threaded and runs after the restore). Alternatively, record this as a known limit. Evidence: source, level 2–3. Decisive check: an XA in-doubt transaction, a rolled-back online unique build, a new table created before `xa_commit`, then `checkdb`. |
| T6 | P4, TC diagnostics | When `check_unique` fails, `write_nok` gets only `'$got'` (`cbrd_28200.sh:215-218`). If `SHOW INDEX HEADER` errors out or times out, `got` is empty and the cause is lost, because `cleanup` removes `*.log`. Suggestion: `nok_log ${step}_${t}_${idx}_header.log "<message>"` (the TC already defines `nok_log`; shell writing rules ask for the log or a cause). The older COUNT check in `check()` has the same pattern. Also, "Both must equal…" (lines 24-27) is now ambiguous after the inserted SHOW INDEX HEADER sentence. |
| P-2 | P4, pre-existing, not introduced | `btree_get_unique_statistics` returns without `pgbuf_unfix` when `btree_get_root_header` returns NULL (`btree.c:6932-6936`), which leaks a READ latch on that page. It is reachable only through foreign-page cases such as `U3`. Separate issue. |

Rejected candidate: **SS-3** (a TM rollback of a restored in-doubt transaction visits a gone index in `log_update_global_btid_online_index_stats`). It is not newly exposed by the restore: undo of `RVBT_MVCC_INCREMENTS_UPD` re-creates the same entries (`btree.c:23364-23398`), so the pre-PR abort path already visited those indexes. The deeper question, undo into a B-tree destroyed by restart undo, is pre-existing and outside this PR.

### TC coverage of `42a798436a`

The `w` index (keys 0, nulls and oids non-zero) catches a pack filter that tested only `num_keys == 0`. The TC does not exercise the gone-index skip, continue-after-error, or the "no record" prepare. These were verified by source reading, the model and the author's gdb injection.

### Checks run for round 3

| Check | Result | Evidence (run directory) |
|---|---|---|
| Debug `configure` + build (`debug_gcc`, `SUPPORT_XA=true`) of `42a798436a` | All engine, client and JDBC targets built. **2 `unit_tests/oos` objects fail to compile**: `test_oos_vacuum_server.cpp:1243` and `test_oos_real_vacuum_server.cpp` call `heap_alloc_new_pages` with 5 arguments, but it now takes 6 (develop CBRD-27761 bestspace map). This is **pre-existing on base `2e2092fc5d04`**; the PR touches no `unit_tests/` or `heap_file.h`. The build was finished with `-k 0` and installed (`cubrid_rel`: `11.5.0.3229-42a7984`). 0 warnings in the 7 changed files. | `evidence/debug-build*.log`, `debug-install*.log` |
| Release `-O2 -DNDEBUG -Wall -Werror`, SERVER and SA, the 5 changed `.c` files | 0 errors | `evidence/release-compile.log` |
| GNU `indent -l120 -lc120`, 7 files | 0 diff lines | `evidence/indent-check.txt` |
| `RV_fun` ↔ enum | 149 entries (0..148), 0 mismatches; 146/147 bestspace, 148 `RVBT_2PC_UNIQUE_STATS` | `evidence/rvfun-check.txt` |
| `cubrid-static-check 48ea8e936d..42a798436a` (fix commit only) | 0 cppcheck, 0 clang-tidy, 0 CPD; highest CCN is `logtb_tran_log_unique_stats_for_2pc` 6→8 | `evidence/static-check-fix-commit.md` |
| Native focused shell TC `cbrd_28200`, head `42a798436a` + TC `560aeafb4` | **OK 69 / NOK 0** (`RUNNER_EXIT=0`, verify `total=1, success=1, fail=0`; 44 unique-index header checks). The first attempt failed in setup because the review worktree had no `cubrid-jdbc` submodule (`XaProbe.java` could not compile). It passed after `git submodule update --init cubrid-jdbc` and a reinstall. | `evidence/tc-verdicts.txt`, `evidence/testkit-verify-final.txt` |
| Base TC run (develop `2e2092fc5d04`, TC `560aeafb4`) | **Not run.** The author reports NOK 40 (26 index-stat mismatches). The HA reviewer's source model gives 39 (+1 checkdb) NOK. Earlier rounds showed that base fails. | `reviewer-ha-integration-tc/tc_verdict_model.txt` |
| PR CI on `42a798436a` (`gha-ci 47531527367`) | build (debug and release), `test_medium` and `test_sql` pass. `cubrid-tc-health pr 8674` reports **1 failing TC**: `shell/_40_guava/cbrd_28270` (known develop blocker, unrelated). `Check TC PRs` fails because the TC PRs are still open (expected). | `evidence/ci-tc-health-pr8674.txt` |

Not run: the `U3` probe, a rerun of the gdb gone-index injection, a benchmark for `N6`, and `rv_check_rvfuns` at runtime (covered by the source-text check).

## Delta re-review (2026-11-28 KST, `681ee7ac4ba8` -> `54eb489e5b96` / TC `053fbe5820b0` -> `9c1d242f5f03`)

Since `681ee7ac4ba8`, the engine PR added commit `d79390ec95f9e2328b48d7451109f2dbfc1a2b5c` (+16/−2) and merged `develop` (`54eb489e5b961647d5d35f048a7aebef833b1f22`), and the private TC PR merged `develop` (`9c1d242f5f03e24bd3589547bc3d4081d41b5769`).

- **Length-check hardening (`d79390ec95`, resolves `D1` and `D2`):**
  - `src/transaction/log_tran_table.c`: `logtb_rv_2pc_restore_unique_stats` now checks `length < OR_INT_SIZE` (`assert (false)`, `er_set` `ER_GENERIC_ERROR`) *before* `OR_GET_INT (datap)`, eliminating uninitialized/OOB reads on `< 4`-byte payloads while keeping the overflow-safe `count` multiplication guard.
  - `src/transaction/log_recovery.c`: `log_recovery_2pc_restore_tran_unique_stats` now checks `zip->data_length < OR_BTID_ALIGNED_SIZE` (`int < int`, `12` bytes vs `36`-byte valid stats-commit payload) before `OR_GET_BTID (zip->log_data, &btid)` and jumps to `end:` (`log_zip_free`), allowing `log_recovery_2pc_restore_unique_stats` to clear partial stats and finish restart cleanly.
- **`develop` merge audit (`54eb489e5b` & TC `9c1d242f5f`):**
  - `git show --cc 54eb489e5b` is empty (zero conflict drift; diff-of-diffs shows only line-number shifts). Recent `src/transaction/` `develop` commits (`CBRD-26793` lock group/execution token in `log_2pc.c`/`log_tran_table.c`, `CBRD-28431`, `CBRD-28047`) do not adversely interact with `log_2pc_prepare_global_tran`, `stats_lsa`, or unique-stats restoration.
  - TC `9c1d242f5f` is a clean `develop` merge with `git show --remerge-diff --stat` empty.
- **Checks run on `54eb489e5b` + TC `9c1d242f5f`:**
  - `cubrid-static-check`: 0 new cppcheck, 0 new clang-tidy, 0 new CPD clones; lizard CCN 18 on `log_recovery_2pc_restore_tran_unique_stats`.
  - Debug `configure-build-and-install` (`SUPPORT_XA=true`): `BUILD_RC=0`, 0 warnings in the 7 changed files.
  - Release `-O2 -DNDEBUG -Wall -Werror` (`SERVER_MODE` & `SA_MODE`) recompile of the 5 changed `.c` files: 0 errors, 0 warnings.
  - GNU `indent -l120 -lc120` on the 7 changed files: 0 diff lines; `RV_fun` alignment: 147 entries (0..146), 0 mismatches.
  - Native focused shell run of the `cbrd_28200` TC (`SUPPORT_XA=true`): `RUNNER_EXIT=0`, `testkit-focused.py verify` passed (`total=1, success=1, fail=0`), **OK 25 / NOK 0** (120s).
  - GitHub Actions static checks (`code-style`, `cppcheck`, `license`, `memory-monitor-check`, `pr-style`) passed on `54eb489e5b`; `gha-ci` regression suites have not yet run on `54eb489e5b` (prior run `45852709587` passed `build`, `test_medium`, `test_sql`, `test_sql_by_cci`, and the `cbrd_28200` shell case on `681ee7ac4ba8`).

## Delta re-review (2026-11-27 KST, `aff1baed6394` -> `681ee7ac4ba8` / TC `c82181e2d880` -> `053fbe5820b0`)

Since the initial review at `aff1baed6394`, the engine PR added commit `a117284fae1148a60dffe552d98e56f6054f1d44` and merged `develop` (`681ee7ac4ba89b340c77fa67de14ff5a4059e3c7`), and the private TC PR added `8f19dbd985ef58f5e340e93c614281bce243c47c` and merged `develop` (`053fbe5820b01bf7abb7f13bbb6da196cbd392c6`).

- **What changed in the engine delta (`a117284fae11`):**
  - `src/transaction/log_2pc.c`: snapshots `stats_lsa = tdes->tail_lsa` under `#if !defined (NDEBUG)` immediately after `logtb_tran_log_unique_stats_for_2pc` succeeds and asserts `LSA_EQ (&tdes->tail_lsa, &stats_lsa)` immediately before `prior_lsa_next_record` appends `LOG_2PC_PREPARE` (resolves **N4**).
  - `src/transaction/log_recovery.c`: `log_recovery_2pc_read_redo_data` takes target `rcvindex` and `bool *found`, resets `*found = false`, and returns `NO_ERROR` early when `redo.data.rcvindex != rcvindex` without decompressing/copying unrelated `LOG_REDO_DATA` payloads; adds `er_log_debug` on non-fatal restore failure and aligns error-handling comments.
  - `src/transaction/recovery.c`, `log_tran_table.c`, `log_impl.h`: removes `logtb_rv_redo_2pc_unique_stats` and reuses `log_rv_outside_noop_redo` in `RV_fun[146]`; updates comments on `LOG_ISTRAN_LOGGABLE` and nested 2PC.
- **Independent delta verification (`SQ-Delta`):** Two independent reviewers confirmed (source + script, levels 3–4) that:
  - `log_2pc.c` cannot violate the `stats_lsa` adjacency assert on any path (`count == 0`, `count > 0`, `CCI_XA` or `!CCI_XA` nested 2PC, lock demotion/alloc); `#if !defined(NDEBUG)` builds cleanly under `-O2 -DNDEBUG -Werror`.
  - `log_recovery_2pc_read_redo_data` preserves `log_reader` page/LSA synchronization across iterations (`set_lsa_and_fetch_page`) and cannot misread or skip matching records on crash-interrupted chains.
  - `log_rv_outside_noop_redo` has no pointer-identity checks anywhere in `src/`, runs synchronously in parallel redo (`VPID_ISNULL` -> `log_rv_need_sync_redo == true`), and is ignored/dumped safely by rollback, undo, vacuum, HA applier, `copylogdb`, `flashback`, and `diagdb`.
- **`develop` merge audit (`681ee7ac4ba8`):** `git show --cc` is empty (zero conflict drift). None of the 10 `develop` commits touching `src/transaction/` (`051a19c358..435b0b7005`, including `CBRD-27936`, `CBRD-26305`, `CBRD-28021`) adversely interact with 2PC prepare, unique stats restoration, or `LOG_ISTRAN_LOGGABLE`.
- **TC PR #5070 delta (`8f19dbd985ef` + `053fbe5820b0`) & PR compatibility wording:**
  - The TC helper now accepts an optional error code and `case3` waits for checkpoint completion (`-978`, `ER_LOG_CHECKPOINT_FINISHED`, logged and flushed after `LOG_CS_EXIT`) instead of checkpoint start (`-977`), resolving **T1**. `case2` also adds a guard confirming no checkpoint ran during the decision/check window before killing the server. Merge `053fbe5820b0` is clean with zero extraneous files.
  - PR #8674's `## Remarks` compatibility section and footnote `²` now accurately state the redo-range crash rule for downgrading to an older `release` binary after an abnormal stop vs. clean-shutdown downgrade safety, resolving **N2**.

## What changed (architecture, from initial review `aff1baed6394`)

- **Prepare:** `log_2pc_prepare_global_tran` calls the new `logtb_tran_log_unique_stats_for_2pc`. It packs the transaction's unique-statistics hash into a new redo-only, pageless record, `RVBT_2PC_UNIQUE_STATS` (rcvindex 146). The record is appended directly before `LOG_2PC_PREPARE` and before the shared locks are released. If the append fails, the prepare fails.
- **Restart:** the new `log_recovery_2pc_restore_unique_stats` runs at the end of `log_recovery_redo` for each in-doubt (`TRAN_UNACTIVE_2PC_PREPARE`) transaction:
  - It walks `prev_tranlsa` from `tail_lsa` back to the `LOG_2PC_PREPARE` record.
  - It rebuilds the hash from the 146 record just before it (skipping data decompression on non-matching records in `681ee7ac4b`).
  - It zeroes the indexes whose `RVBT_LOG_GLOBAL_UNIQUE_STATS_COMMIT` the interrupted commit already logged, because redo already applied those.
- **Commit after prepare:** the new `LOG_ISTRAN_LOGGABLE` lets `TRAN_UNACTIVE_2PC_PREPARE` and `TRAN_UNACTIVE_2PC_COMMIT_DECISION` log at the four undo/redo append gates in `log_manager.c`. In those states, `logtb_update_global_unique_stats_by_delta` writes the stats-commit record redo-only. Before the fix, a prepared transaction's commit dropped that record (problem 2 in the PR).

## Safety facts

| # | Fact | Evidence | Level |
|---|---|---|---|
| F1 | No record of the transaction is appended between 146 and `LOG_2PC_PREPARE`: the lock release logs nothing, and the prepare is not inside a system operation. The restore finds 146 as the `prev_tranlsa` of the prepare record, now enforced by a debug `LSA_EQ` assert in `log_2pc.c`. | Source (`log_2pc.c`, `lock_manager.c`, `log_append.cpp`) | 3 |
| F2 | The restore pass runs after parallel redo has joined (`log_recovery.c`), so the global statistics already contain every redone stats-commit record. | Source | 3 |
| F3 | Every zeroed index already has its delta in the global statistics, either replayed by redo or written to the B-tree root header by a checkpoint. The zero set comes from walking the log chain and does not depend on the redo start point. | Source, crash-point table below | 3 |
| F4 | Archive retention adds no new risk. The walk reads a subset of the log that `log_recovery_2pc_restore_prev_versions` and `log_2pc_recovery_analysis_info` already read. A page that cannot be read or unzipped stops restart, as elsewhere in recovery. | Source | 3 |
| F5 | The statistics chunks and the `mht` come from global allocations, not per-thread private heaps. So the hash the recovery thread builds can be freed by the worker that later decides the branch. The pack buffer is the only `db_private_alloc`, and it is freed in the same function. | Source | 2 |
| F6 | Pack/unpack: 40-byte entries, big-endian, with zeroed padding. A standalone probe with the real `OR_*` macros round-trips 1000 entries, and its 13 validation edge cases (negative count, `INT_MAX`, short length) behave correctly. `log_rv_get_unzip_log_data` resizes and decompresses records larger than `IO_PAGESIZE`. | Probe + source | 4 |
| F7 | `RV_fun` has 147 entries with entry *i* = rcvindex *i*. Inside the same version, nothing indexes the table with 146 except redo. Its redo function is `log_rv_outside_noop_redo` (no-op, no pointer-identity checks). Rollback, restart undo, vacuum, the HA applier, copylogdb, CDC and flashback ignore the record or compare against other specific rcvindex values. | Script over source + source | 3–4 |
| F8 | On a protocol-following path, the widened gates newly log only two record types: `RVBT_LOG_GLOBAL_UNIQUE_STATS_COMMIT` (redo-only, `log_tran_table.c`) and `RVES_NOTIFY_VACUUM` (`vacuum.c`, no-op undo). Neither is consumed wrongly. Replication and supplemental (CDC) logging do not consult the transaction state. | Source, two independent reviewers | 3 |
| F9 | If 146 cannot be appended, the prepare returns before the lock release. The transaction stays ACTIVE and the client gets an error. | Source | 3 |

### Shared challenge questions

**SQ1, exactly-once (prior snapshot `aff1bae`).** Answered independently by the recovery reviewer and the 2PC-state reviewer, with the same conclusion:

| Crash point | Restart does | Commit by TM | Rollback by TM |
|---|---|---|---|
| Before 146 or the prepare record is durable | transaction undone | n/a | consistent |
| Prepare durable (± checkpoint after it) | in doubt; restore S, nothing zeroed | applies S once | applies none |
| After k of n stats-commit records (± checkpoints between them) | in doubt; redo applies k; restore S; zero those k | applies n−k: once in total | **k deltas remain** (documented limitation) |
| All n stats-commit records, no `LOG_COMMIT` | in doubt; zero all n | applies nothing more, writes `LOG_COMMIT` | all n remain |
| `LOG_COMMIT` durable | transaction finished by redo | n/a | n/a |
| Second restart, or a crash in the resumed commit | same walk; zero set is the union | correct | as above |

At base the trade-off was the opposite: a rollback stayed consistent, but a commit after restart lost every delta.

**SQ2, widened logging gate (prior snapshot `aff1bae`).** Answered independently by two reviewers: no wrongly consumed record on a protocol-following path (F8). Secondary effects: statements sent on an already-prepared branch (if CAS/JDBC allowed them) would now be logged (untraced, low), and `RVES_NOTIFY_VACUUM` now reaches the log on a 2PC commit without restart (fixing a deleted-LOB leak).

**SQ-Delta, `a117284fae11` + merge `681ee7ac4ba8`.** Answered independently by two reviewers: the `log_2pc.c` adjacency assert, `log_recovery_2pc_read_redo_data` early return, and `log_rv_outside_noop_redo` reuse preserve all prepare, recovery, parallel redo, HA, `copylogdb`, `flashback`, and log-dump invariants.

## Confirmed findings

None.

## Non-blocking comments

| ID | Priority | Status | Comment |
|---|---|---|---|
| N1 | P3, documented | Open (documented) | **Rollback after a crashed commit.** If the commit was interrupted after some stats-commit records became durable, a TM rollback leaves those k′ values while the rows roll back (statistics 601, heap 600). Optional fix: on abort of a restored in-doubt transaction, log compensating absolute values for the zeroed indexes. |
| N2 | P3, documentation | **Resolved** | **Compatibility wording.** PR #8674 `## Remarks -> 호환성` and footnote `²` now accurately describe the redo-range crash condition vs. clean-shutdown safety. |
| N3 | P3 | **Resolved (`42a7984`)** | Indexes with zero deltas and `deleted` indexes are still packed into 146. A read-only XA branch with a non-empty hash also writes the record. Consider skipping zero entries. |
| N4 | P3 | **Resolved (`a117284`)** | Producer adjacency rule (`146` is immediately before `LOG_2PC_PREPARE`) is now enforced by debug assert in `log_2pc.c`. |
| N5 | P3, pre-existing pattern | Open (comment updated) | The commit-side `log_append_redo_data2` still drops the stats-commit record silently on OOM. `new char[]` in `log_rv_get_unzip_log_data` is unguarded and reachable from the restore pass (fatal on failure, now noted in `log_recovery.c` comment). |
| D1 | P3, pre-existing hygiene | **Resolved (`d79390ec95`)** | `logtb_rv_2pc_restore_unique_stats` now checks `length < OR_INT_SIZE` before `OR_GET_INT (datap)`. |
| D2 | P3, pre-existing hygiene | **Resolved (`d79390ec95`)** | `log_recovery_2pc_restore_tran_unique_stats` now checks `zip->data_length < OR_BTID_ALIGNED_SIZE` before `OR_GET_BTID (zip->log_data, &btid)`. |

## TC PR #5070

The private TC adds an XA prepared-transaction restart shell test modeled on the neighbouring 2PC case `cbrd_28166`.
- **Setup:** PK + UNIQUE tables of 600 rows each.
- **Branches:** each XA branch prepares over JDBC XA and is decided through `xa_recover()`. Branches cover a commit before any kill, an INSERT (plus concurrent insert before decision), a DELETE, savepoint rollback inside a branch, and a rollback decision.
- **Scenarios:** a single kill (`case1`), two kills before the decision plus a kill after commit (`case2`), and a completed checkpoint between prepare and kill (`case3`).
- **What it compares:** at each stage, the unconditional `COUNT(*)` (served from unique statistics) against the heap count and the expected count (`after restart`, `after decision`, `after another kill`, `after clean restart`), followed by `checkdb -S`, zero `ER_FAILED_ASSERTION`, and zero core files.
- **Problem 2 is covered:** commit without a restart, then a kill before a checkpoint, with a checkpoint-count guard failing the case if a checkpoint slipped in.

**Execution.** Runs use the native testkit focused shell workflow (`SUPPORT_XA=true`):

| Run | Engine / TC | Result |
|---|---|---|
| Local native testkit, debug + `SUPPORT_XA=true` | head `54eb489e5b` / TC `9c1d242f5f` | **OK 25 / NOK 0** (120s, verify `total=1, success=1, fail=0`) |
| CI gha-ci run `45852709587`, shell shard 49 | prior head `681ee7a` / TC `053fbe58` | `cbrd_28200` **OK** |
| Local native testkit, debug + `SUPPORT_XA=true` | prior head `681ee7a` / TC `053fbe58` | **OK 25 / NOK 0** (125s, verify `total=1, success=1, fail=0`) |
| CI gha-ci run `45339799450`, shell shard 05 | prior head `aff1bae` / TC `c82181e` | `cbrd_28200` **OK** (~118 s) |
| Local native testkit, debug + `SUPPORT_XA=true` | prior head `aff1bae` / TC `c82181e` | **OK 25 / NOK 0**, verify PASS |
| Local native testkit, debug + `SUPPORT_XA=true` | prior base `051a19c` / TC `c82181e` | **OK 11 / NOK 14** (demonstrates the bug) |

**Build-configuration note.** A preset build without `SUPPORT_XA` leaves `CCI_XA` undefined, causing decisions on an open preparing connection to fail with `ER_LOG_2PC_UNKNOWN_GTID` (−107). CI and `build.sh` default to `SUPPORT_XA=true` (`-DCCI_XA`).

**TC comments (non-blocking).**

| ID | Priority | Status | Comment |
|---|---|---|---|
| T1 | P3, TC defect | **Resolved (`8f19dbd`)** | `case3` now waits for checkpoint completion (`-978`) rather than start (`-977`); `case2` adds a guard checking no checkpoint ran between decision and kill. |
| T2 | P3, coverage | **Resolved (TC `560aeafb4`)** | `COUNT(*)` observes only the PK index's object count. The UNIQUE index, null count and key count are checked only by the final `checkdb -S`. |
| T3 | P2, coverage (manual by author) | Open | Not automated in the TC: a 146 record spanning a log page or compressed, and a commit interrupted after a stats-commit record (verified manually by the author with fault injection and strace). |
| T4 | P3, coverage | Open | NULL keys, and branches whose net statistics change is zero. |
| T5 | info | Open | Requires a `CCI_XA` (`SUPPORT_XA=true`) engine build and CTP `wait_until`. |

## Unverified risks

| ID | Priority | Risk | Next check |
|---|---|---|---|
| U1 | P3, **resolved on the commit path (`42a7984`); residual `U3`** | **A restored BTID whose index is gone.** An online unique-index build can be rolled back at restart while a prepared transaction still has that index in its restored hash (`logtb_complete_mvcc` asserts in debug on commit; rollback path iterates restored entries). Attribute: no-restart variant pre-existing; restart variant new. Evidence: source only, level 2. | Online unique index + XA branch + kill during the build, then commit and rollback. Hardening: validate restored BTIDs or skip on failure. |
| U2 | — | Author-measured scenarios not independently replayed in this review: delay injection between stats-commit record and `LOG_COMMIT`, compressed/page-spanning 146 records read from archives, and old/new binary compatibility. | Optional |

## Pre-existing defect (separate issue, not caused by this PR)

- **P-1 (P2, source argument, not reproduced): a checkpoint can save a just-prepared participant as ACTIVE.** `log_2pc_prepare_global_tran` appends `LOG_2PC_PREPARE` (`log_2pc.c:1590`) and sets `tdes->state = TRAN_UNACTIVE_2PC_PREPARE` afterwards outside `prior_lsa_mutex` (`log_2pc.c:1602`). The same pattern exists for `LOG_2PC_COMMIT_DECISION` (`log_2pc.c:1949-1953`). Recommend a separate JIRA issue after a gdb probe.

## Checks run (consolidated)

| Check | Result |
|---|---|
| `cubrid-static-check` (`bed13689eb..54eb489e5b`) | 0 cppcheck, 0 clang-tidy, 0 CPD clones; lizard CCN 18 on `log_recovery_2pc_restore_tran_unique_stats` |
| Debug build of head `54eb489e5b` (`SUPPORT_XA=true`) | Success (`BUILD_RC=0`), 0 warnings in the 7 changed files |
| Release-flag recompile (`-O2 -DNDEBUG -Wall -Werror`), server and SA, of changed `.c` files (`54eb489e5b`) | 0 warnings, 0 errors |
| GNU `indent` (`-l120 -lc120`) on the 7 files (`54eb489e5b`) | 0 diff lines |
| `RV_fun` index ↔ enum script (`54eb489e5b`) | 147 entries (0..146), 0 mismatches |
| Pack/unpack probe with real `OR_*` macros (`aff1bae`, unchanged format in `54eb489e5b`) | Pass (1000 entries + 13 edge cases) |
| Native focused shell TC `cbrd_28200` (`SUPPORT_XA=true`) | Head `54eb489e5b` / TC `9c1d242f5f`: **OK 25/25** (120s, verify PASS); prior `681ee7a`: **OK 25/25**; prior `aff1bae`: **OK 25/25**; prior base `051a19c`: **OK 11 / NOK 14** |
| PR CI (`gha-ci 45852709587` on `681ee7ac4b`; static checks on `54eb489e5b`) | Static checks pass on `54eb489e5b`; `gha-ci` regression suites not yet run on `54eb489e5b` (passed `build`, `test_medium`, `test_sql`, `test_sql_by_cci`, and `cbrd_28200` on `681ee7ac4b`) |

Not run: gdb crash-point injection, the U1 probe, old-binary restart, `diagdb -d 8` on a 146 record, UBSan.

## Coverage and method

- **Initial review (`aff1bae`, 2026-11-26):** Five specialist reviewers (recovery, 2PC state/concurrency, systems/C++, HA/storage/perf, TC adequacy) + build/TC worker; bounded mode.
- **Delta re-review (`681ee7ac4b`, 2026-11-27):** Two specialist reviewers (`rev-rec`, `rev-tc`) covering engine delta `a117284`, `develop` merge `681ee7ac4b`, TC delta `8f19dbd` + `053fbe58`, CI run `45852709587`, and independent `SQ-Delta`, plus a shell build/test worker (`build`).
- **Delta re-review round 3 (`42a798436a`, 2026-12-08):** Three specialist reviewers (systems+storage on opus, recovery+concurrency on sonnet, HA+integration+TC on opus; shared question on `logtb_unique_stats_index_exists` given to the first two) plus coordinator build, static check and TC run. Bounded mode, no hard cap, account ai3. Reviewer reports, model and evidence are kept in the local run directory `CBRD-28200-pr8674-delta-42a798436a`.
- **Mini delta re-review (`54eb489e5b`, 2026-11-28):** Coordinator source/merge audit of `d79390ec95` (+16/−2) + `develop` merge `54eb489e5b` + shell build/test worker (`build`); bounded mode without a hard cap. Account-wide usage cannot be attributed to individual agents.
