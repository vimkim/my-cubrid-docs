# Code review: CUBRID/cubrid#8864 and its testcase PR

This review covers [CUBRID/cubrid#8864](https://github.com/CUBRID/cubrid/pull/8864), "[CBRD-28280] Refuse copydb when the stand-alone vacuum of the source did not finish", by YeunjunLee. It also covers the companion testcase PR [CUBRID/cubrid-testcases-private-ex#5314](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/5314).

- Reviewed snapshot (2026-12-02, Asia/Seoul):
  - Engine: base and merge base [`7249e2e4b4`](https://github.com/CUBRID/cubrid/commit/7249e2e4b4f41bb097d56529e5eadab95ef66cdd), head [`97a3437219`](https://github.com/CUBRID/cubrid/commit/97a34372193c0165be015b278b5e942c08924964). Comparison: `git diff 7249e2e4b4f41bb097d56529e5eadab95ef66cdd 97a34372193c0165be015b278b5e942c08924964`. The diff has 7 files, +60/-9, and patch SHA-256 `7a46453530a633eb2e1305dd95373e93d19e3a9db1ebaa7b3c5ff4299eff18b3`.
  - Testcase: head `0027793fe955d26a82fa18a3278c7268e7bb3915`, 1 file, +116.
- Method: `cubrid-code-review`.
  - Two specialist reviewers worked independently. One reviewed systems and recovery: the copydb and vacuum path, and the error catalogs. The other reviewed storage, OOS and the testcase.
  - The coordinator rebuilt the code and ran the testcase on both the head and the base revision.

## Verdict

- **Engine #8864: no confirmed findings.** No follow-up review is required. Two optional comment-wording nits are listed below.
- **Testcase #5314: correct.** It fails without the fix and passes with it. Two optional hardening suggestions are listed below.

The gate is in the right place and does what it should. `xboot_copy` now refuses before it touches anything when the stand-alone vacuum of copydb's own boot did not finish.

A real copydb run with an injected OOS reclaim deferral showed both sides:

- **Without the fix (base):** copydb copied silently, and the copy kept 40 OOS records. Twenty of them are the leaked chains.
- **With the fix (head):** copydb refused and the source kept its pending work. A later copydb then produced a copy with 20 records.

## Confirmed findings

None.

## Minor items (non-blocking, P3)

- **CR-1:** [`src/query/vacuum.c:8475-8477`](https://github.com/CUBRID/cubrid/blob/97a34372193c0165be015b278b5e942c08924964/src/query/vacuum.c#L8475-L8477).
  - The comment on `vacuum_reset_data_after_copydb` says "the source database was completely vacuumed before the copy (xboot_copy refuses to copy otherwise)".
  - With `vacuum_disable=yes` the gate is skipped on purpose, so the claim does not hold in that case.
  - Suggested wording: "… unless vacuum is disabled". This affects only a hidden debugging parameter.
- **E-1:** [`src/storage/oos_file.cpp:3451-3453`](https://github.com/CUBRID/cubrid/blob/97a34372193c0165be015b278b5e942c08924964/src/storage/oos_file.cpp#L3451-L3453).
  - The comment says "an error, or an assertion notification in release builds".
  - Release builds write both. `spage_is_unknown_slot` raises `assert_release`, and `spage_get_record` also sets `ER_SP_UNKNOWN_SLOTID` (`slotted_page.c:3863-3869`).
  - The PR description already states it correctly ("and in release builds also"). This is wording only.

## Safety facts and effects outside the diff

| Effect | Fact that makes it safe | Source at head | Evidence |
|---|---|---|---|
| copydb refuses only when the copy would lose work | `is_vacuum_complete` becomes true only after three steps: the cursor loop drained every entry, the partial block ran, and the header cache was reset. Every failure or interrupt exits before that point. The flag is reset on every boot. | `vacuum.c:1038, 1047, 1093-1098, 1115, 1123, 1250` | Source path; testcase run |
| copydb's SA boot creates no vacuum work after `xvacuum` | SA heap and B-tree operations are non-MVCC (`HEAP_UPDATE_IS_MVCC_OP` is false outside SERVER_MODE), and `vacuum_notify_es_deleted` exists only in SERVER_MODE. A restart-recovery rerun appends `RVOOS_NOTIFY_VACUUM` and sets `does_block_need_vacuum`. `vacuum_recover_lost_block_data` then rebuilds those blocks at vacuum boot, before `xvacuum`. | `heap_file.h:284-289`; `log_append.cpp:1359-1366`; `boot_sr.c:2472, 2694` | Source path; testcase check 4 (the copy holds 20) |
| A skipped vacuum never makes copydb refuse by mistake | copydb registers as an ADMIN_UTILITY client. `skip_vacuum` is set only for SKIP_VACUUM_* clients, and `r_args` is NULL on both copydb boots. | `util_sa.c:1453`; `boot_sr.c:3292-3301, 4341` | Source |
| A refusal changes nothing | The gate runs before path resolution, the `databases.txt` mount, the `-r` delete, and `logpb_copy_database`. When `boot_copy` fails, `--delete-source` is skipped. | `boot_sr.c:4126-4137` vs 4140, 4281, 4306, 4377; `util_sa.c:1470-1478` | Testcase check 2 (no `databases.txt` entry, empty copy directory) |
| The source keeps its state after a refusal | At shutdown, `vacuum_sa_reflect_last_blockid` takes its `!complete` branch: it saves the entries and does not advance `last_blockid`. The partial-block flag is restored. | `vacuum.c:1098, 8262-8276` | Testcase check 3 (the source still holds 40); a later copydb succeeds |
| The OOS pre-check never hides a live chunk | Every writer of `REC_DELETED_WILL_REUSE` or `REC_MARKDELETED` also sets the offset to empty, and a live insert overwrites the record type. The page type is checked under the latch first. | `slotted_page.c:2128-2133, 4886-4893, 1757`; `oos_file.cpp:2676-2706` | Source, slot-state table |
| Error catalogs are consistent | Code -1428 and `ER_LAST_ERROR` -1429 match in `error_code.h` and both `.msg` files, and the message takes one argument. A tree-wide grep shows no other catalog needs this server-only code. | `error_code.h:1836-1838` | grep; build |

Shared challenge: "Is no vacuum work lost once `vacuum_sa_is_complete()` returns true?" Both reviewers concluded independently that nothing is lost. The coordinator confirmed the restart-recovery case in `log_append.cpp`.

Risks not proven at run time (non-blocking):

- No debugger probe showed that nothing calls `prior_update_header_mvcc_info` after "Stand-alone vacuum end" during copydb. The source argument and testcase check 4 make this a low risk.
- copydb forces `PB_NBUFFERS=1024`. If an OOS reclaim deferral caused by buffer pressure could recur every time in SA mode, the advice "run copydb again" would never succeed. This was not shown to be reachable: SA mode has no latch waits.
- Behavior change: a source whose vacuum always fails can no longer be copied. The PR's Remarks document this. The only bypass is the hidden `vacuum_disable`.

## Verification

| Check | Revision and configuration | Result |
|---|---|---|
| Debug build with unit tests (`debug_gcc`) | head | Fails in `unit_tests/oos/test_oos_real_vacuum_server.cpp`, which calls `heap_alloc_new_pages` with an old argument count. **The failure predates this PR:** `git diff 7249e2e4b4 97a3437219 -- unit_tests src/storage/heap_file.h` is empty. |
| Debug build without unit tests (`debug_gcc_nounit`) | head `97a3437` | Pass |
| Debug build without unit tests (`debug_gcc_nounit`) | base `7249e2e` | Pass |
| Native cubrid-testkit shell run, contained, of `shell/_06_issues/_26_2h/cbrd_28280` at testcase `0027793` | engine head | 6 of 6 runs pass: total=1, success=1, all four checks OK |
| Same run | engine base | Check 2 NOK: copydb exited 0 under the fault. Check 4 NOK: the copy holds 40 OOS records, so 20 chains leaked. |

Not run: a release build (where the testcase runs only checks 1 and 4) and CI.

## Testcase #5314

- **It exercises the change.** Fault-injection code 1000000 (`FI_TEST_OOS_RECLAIM_HEAD_FIX_TIMEOUT`) returns `ER_CSS_PTHREAD_COND_TIMEDOUT` at the chain-head fix. That error is transient, so vacuum defers with `ER_VACUUM_OOS_RECLAIM_DEFERRED`, and `xvacuum` stops before the end. `NDEBUG` compiles the fault out, and the testcase gates on `cubrid_rel | grep -c debug`.
- **Its expected answers are right.** The runs confirmed every one: 40 records first, then a refusal with no copy, then still 40 in the source, then 20 in each database.
- **It follows the conventions of the sibling testcases:** `cases/<name>.sh`, the `init.sh` helpers, `write_ok`/`write_nok`/`finish`, `change_db_parameter`/`restore_db_conf`, and `WINDOWS_NOT_SUPPORTED`.
- **Optional, T-1, line 67.** Checks 1 and 3 assume the server-mode vacuum has not reclaimed the 20 chains before `cubrid server stop`. That depends on where the log block boundary falls. It held in 6 of 6 runs. Running the server phase with `vacuum_disable=yes` would remove the dependency (precedent: `cbrd_27151`), with `restore_db_conf` before the SA steps.
- **Optional, T-2, line 103.** On an engine without the fix, check 2 leaves `db28280cp` registered. Check 4 then fails on "database exists" (rc=1), as the base run showed. Deleting the copy before check 4 would make that failure point at the leak itself.

## Coverage

| Area | Owner | Result |
|---|---|---|
| `boot_sr.c` copydb gate | Systems and recovery reviewer | Pass |
| `vacuum.c` / `vacuum.h` completion semantics | Systems and recovery reviewer | Pass |
| Error code and message catalogs | Systems and recovery reviewer | Pass |
| `oos_file.cpp` pre-check and Invariant 3 comment | Storage and OOS reviewer | Pass. The `log_recreate` "no restart recovery" wording was not traced; low risk. |
| Testcase #5314 | Storage and OOS reviewer, coordinator | Pass. Fail-before and pass-after shown by execution. |
| Concurrency | — | Not applicable: SA single-threaded utility |
| HA | — | Not applicable: offline utility with no change to log records or replication |

Candidates that were dropped:

- A shutdown-time `er_clear` after a bestspace-checkpoint failure can erase the copydb error. This predates the PR and is outside its scope.
- A `REC_UNKNOWN` slot with an empty offset still logs. It is not realistically reachable on an OOS page.
- Two testcase nits were dropped: an unset `CUBRID_DATABASES` (CTP always sets it) and leftover `*.err` files (the sibling testcases leave them too).

Budget: bounded mode with no hard cap. Two in-process reviewers ran with no retries.
