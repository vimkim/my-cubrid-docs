# Code review: CUBRID/cubrid#9342 (`CBRD-28526`)

This review evaluates [CUBRID/cubrid#9342](https://github.com/CUBRID/cubrid/pull/9342) (`[CBRD-28526] Report the failure of a page flush that a thread waited for, so that a checkpoint does not count the page as written`) at its pinned snapshot on 2026-12-28 (Asia/Seoul).

**Result**

- **Verdict:** `changes-required` (formal review event: `REQUEST_CHANGES`).
- **Follow-up review required:** `yes` — fix `F-01` (P1 confirmed) and resolve `R-01` and `R-02` (P2 material unverified risks), then re-review the delta before merge.
- **Core durability goal:** The core checkpoint redo-LSA folding (`pgbuf_flush_seq_list ()` and `pgbuf_chkpt_fold_flushing_lsa ()`), time-limit index advancement (`seq_flusher->flush_idx++`), `pgbuf_flush_with_wal ()` retry loop structure, and `tde_change_mk ()` error propagation address the target durability gap, **except** for the three PR-introduced defects/risks below (`F-01`, `R-01`, `R-02`).

---

## Snapshot

| Field | Value |
|---|---|
| Repository | `CUBRID/cubrid` |
| PR | [CUBRID/cubrid#9342](https://github.com/CUBRID/cubrid/pull/9342) (author: `InChiJun`) |
| Related Ticket & TC PR | `CBRD-28526`; [CUBRID/cubrid-testcases-private-ex#5958](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/5958) (`tc/pr-9342`, not modified/reviewed here) |
| Base = Merge-base SHA | `531e34d0c71abac31ded256dacf687871d9913be` (`develop`) |
| Head SHA | `a8f6fe54857f6403cb355fa686904ca7c223f7a6` (`CBRD-28526`) |
| Comparison command | `git diff 531e34d0c71abac31ded256dacf687871d9913be a8f6fe54857f6403cb355fa686904ca7c223f7a6` |
| Diff size | 9 files, +171 / -49 |
| Snapshot time | 2026-12-28 14:19 KST (`2026-12-28T05:19:04+00:00`) |

---

## Verdict and Follow-up

| Verdict | Confirmed findings | Material unverified risks | Minor notes (non-blocking) | Follow-up review required |
|---|---|---|---|---|
| `changes-required` | **1** (`F-01`, **P1**) | **2** (`R-01` P2, `R-02` P2) | **3** (`M-01`..`M-03`, P3) | **yes** (precedes merge) |

Three pre-existing unrelated/adjacent defects (`PRE-01`, `PRE-02`, `PRE-03`) are documented separately below and excluded from PR blame.

---

## Confirmed Findings

### `F-01` (`SYS-01`, P1): Unscoped `er_errid ()` inspection and `er_clear ()` in `pgbuf_flush_with_wal ()` and `pgbuf_invalidate_all ()` wipe caller errors and skip retries under `ER_INTERRUPTED`

- **Priority:** `P1`
- **Pinned locations & symbols:**
  - `pgbuf_flush_with_wal ()`: [`src/storage/page_buffer.c:4266-4276`](https://github.com/CUBRID/cubrid/blob/a8f6fe54857f6403cb355fa686904ca7c223f7a6/src/storage/page_buffer.c#L4266-L4276)
  - `pgbuf_invalidate_all ()`: [`src/storage/page_buffer.c:3612-3636`](https://github.com/CUBRID/cubrid/blob/a8f6fe54857f6403cb355fa686904ca7c223f7a6/src/storage/page_buffer.c#L3612-L3636)
  - Interacting error-manager & undo paths: [`src/base/error_manager.c:1555-1559, 1685-1688`](https://github.com/CUBRID/cubrid/blob/a8f6fe54857f6403cb355fa686904ca7c223f7a6/src/base/error_manager.c#L1555-L1559), [`src/storage/file_manager.c:4256, 4265, 4409`](https://github.com/CUBRID/cubrid/blob/a8f6fe54857f6403cb355fa686904ca7c223f7a6/src/storage/file_manager.c#L4256), [`src/storage/disk_manager.c:877`](https://github.com/CUBRID/cubrid/blob/a8f6fe54857f6403cb355fa686904ca7c223f7a6/src/storage/disk_manager.c#L877), [`src/transaction/log_page_buffer.c:10326`](https://github.com/CUBRID/cubrid/blob/a8f6fe54857f6403cb355fa686904ca7c223f7a6/src/transaction/log_page_buffer.c#L10326)
- **Reachable preconditions & actors:**
  - `SERVER_MODE` and `SA_MODE` (both `debug` and `release`), whenever `pgbuf_flush_with_wal ()` or `pgbuf_invalidate_all ()` runs on an error-cleanup or sysop-abort undo path with an active error in `cuberr::context` (`er_errid () != NO_ERROR`):
    - **Mode A (caller error wiped):** `log_sysop_abort ()` -> `log_rollback ()` -> `file_rv_destroy ()` -> `file_destroy ()` -> `pgbuf_flush_with_wal ()`, or `pgbuf_rv_flush_page ()` -> `pgbuf_flush ()`, or `disk_format ()` / `logpb_copy_volume ()` cleanup -> `pgbuf_invalidate_all ()`, when attempt 1 hits `ER_IO_WRITE` (either own write or waited-for flush) and attempt 2 succeeds.
    - **Mode B (`ER_INTERRUPTED` suppresses retry):** An interrupted transaction rolling back `file_create ()` via `log_sysop_abort ()` -> `file_rv_destroy ()` -> `file_destroy ()` -> `pgbuf_flush_with_wal ()` (`er_errid () == ER_INTERRUPTED` while `tdes->interrupt` was already cleared by `logtb_is_interrupted ()`) encounters a transient or waited-for `ER_IO_WRITE`.
- **Violated invariants:**
  1. Functions returning an error code `!= NO_ERROR` must preserve `er_errid () != NO_ERROR` (`ASSERT_ERROR ()` in `src/base/error_manager.h:266`).
  2. `pgbuf_flush_with_wal ()` must retry once on `ER_IO_WRITE` before failing fatal undo paths such as `file_rv_destroy ()` (`assert_release (false)` at `file_manager.c:4409`).
- **Source mechanism & attribution:**
  - Neither `log_sysop_abort ()` / `log_rollback ()` / `file_rv_destroy ()` nor `disk_format ()` / `logpb_copy_volume ()` pushes an error stack frame before invoking `pgbuf_flush_with_wal ()` or `pgbuf_invalidate_all ()`.
  - In **Mode A**, `pgbuf_flush_with_wal ()` calls `er_clear ()` unconditionally at line 4274 (and `pgbuf_invalidate_all ()` calls `if (error_code == NO_ERROR) er_clear ();` at lines 3624-3627). When retry succeeds, `er_errid ()` is left `NO_ERROR` (`0`), wiping the caller's saved error and tripping `ASSERT_ERROR ()` in callers such as `disk_add_volume ()` / `disk_extend ()`.
  - In **Mode B**, `er_set_internal ()` (`error_manager.c:1555-1559, 1685-1688`) pushes a temporary stack frame whenever `prev_err.err_id == ER_INTERRUPTED` and pops it before returning, so `er_errid ()` stays `ER_INTERRUPTED` even after `fileio_write ()` or `pgbuf_block_bcb ()` reports `ER_IO_WRITE`. Line 4267 (`er_errid () != ER_IO_WRITE`) skips the retry and returns `NULL`, crashing `file_rv_destroy ()` at `file_manager.c:4409`.
  - On base (`531e34d0c7`), neither `pgbuf_flush_with_wal ()` nor `pgbuf_invalidate_all ()` called `er_clear ()`, and `pgbuf_block_bcb (..., PGBUF_LATCH_FLUSH, ...)` never returned `ER_IO_WRITE`. Both failure modes are introduced by this PR.
- **Level 5 Coordinator Reproduction (debug build `a8f6fe54857f`, `double_write_buffer_size=0`, `stored_procedure=no`, `csql -S`):**
  - SQL workload (`AUTOCOMMIT OFF`): `CREATE TABLE t1 (a INT); INSERT INTO t1 VALUES (1); ROLLBACK;` (triggers `log_rollback ()` -> `file_rv_destroy ()` -> `file_destroy ()` -> `pgbuf_flush_with_wal ()` on `page_fhead` `0|5696`).
  - **Probe A (`Mode A`):** At `file_rv_destroy` entry, set caller error `ER_OUT_OF_VIRTUAL_MEMORY (-3)` via `er_set(1, "repro_probe.c", 1, -3, 0)`; inject `vol_fd = -1` on the first data-page `fileio_write` inside `pgbuf_bcb_flush_with_wal` (`page_id == 5696`) so attempt 1 fails with `ER_IO_WRITE` and retry attempt 2 runs with the real `vol_fd=113`.
    - *Expected:* `file_rv_destroy` exits with `er_errid() == -3` preserved.
    - *Actual (exit 0):*
      ```text
      [PROBE_A] enter file_rv_destroy: initial er_errid=0
      [PROBE_A] simulated caller error er_errid=-3
      [PROBE_A] enter pgbuf_flush_with_wal: er_errid=-3
      [PROBE_A] pgbuf_bcb_flush_with_wal: target vpid=0|5696, er_errid=-3
      [PROBE_A] data-page fileio_write #1 (vol_fd=113, page_id=5696, er_errid=-3)
      [PROBE_A] injecting vol_fd=-1 on write #1
      [PROBE_A] pgbuf_bcb_flush_with_wal: target vpid=0|5696, er_errid=0
      [PROBE_A] data-page fileio_write #2 (vol_fd=113, page_id=5696, er_errid=0)
      [PROBE_A] after pgbuf_flush_with_wal (in file_destroy): er_errid=0, writes=2
      ```
  - **Probe B (`Mode B`):** Same workload and one-shot `vol_fd = -1` on write #1, setting `ER_INTERRUPTED (-4)` at `file_rv_destroy` entry.
    - *Expected:* `pgbuf_flush_with_wal` retries write #2 on `ER_IO_WRITE` and succeeds.
    - *Actual (`SIGABRT`):*
      ```text
      [PROBE_B] enter file_rv_destroy: initial er_errid=0
      [PROBE_B] simulated ER_INTERRUPTED er_errid=-4
      [PROBE_B] enter pgbuf_flush_with_wal: er_errid=-4
      [PROBE_B] pgbuf_bcb_flush_with_wal: target vpid=0|5696, er_errid=-4
      [PROBE_B] data-page fileio_write #1 (vol_fd=113, page_id=5696, er_errid=-4)
      [PROBE_B] injecting vol_fd=-1 on write #1
      csql: ../src/storage/file_manager.c:4409: int file_rv_destroy(THREAD_ENTRY*, LOG_RCV*): Assertion `false' failed.

      Program received signal SIGABRT, Aborted.
      [PROBE_B] crashed! er_errid=-4, writes=1
      #5  0x00007ffff6a8321b in file_rv_destroy (thread_p=0x555555671310, rcv=0x7fffffff2850) at ../src/storage/file_manager.c:4409
      ```
- **Suggested fix direction:** Isolate the retry error context inside `pgbuf_flush_with_wal ()` and `pgbuf_invalidate_all ()` whenever `er_errid () != NO_ERROR` on entry (or around the retry loop). Push an error frame (`er_stack_push ()`, guarding `std::bad_alloc` if used in C++ / checking `er_stack_push_if_exists ()` semantics) so `er_errid ()` starts at `NO_ERROR` inside the retry scope: `ER_IO_WRITE` is never shadowed by `ER_INTERRUPTED`, `er_clear ()` clears only the local frame, `er_stack_pop ()` restores the caller's error on success, and `er_stack_pop_and_keep_error ()` preserves failure errors on error return.

---

## Unverified Material Risks (Require Follow-up)

### `R-01` (`CONC-1`, P2): Data race and missing happens-before on `resume_status` and `flush_wait_error` in `pgbuf_block_bcb ()` (`PGBUF_LATCH_FLUSH`)

- **Owner:** Concurrency.
- **Locations:** [`src/storage/page_buffer.c:8076-8120`](https://github.com/CUBRID/cubrid/blob/a8f6fe54857f6403cb355fa686904ca7c223f7a6/src/storage/page_buffer.c#L8076-L8120) (`pgbuf_block_bcb`), [`page_buffer.c:12308-12310`](https://github.com/CUBRID/cubrid/blob/a8f6fe54857f6403cb355fa686904ca7c223f7a6/src/storage/page_buffer.c#L12308-L12310) (`pgbuf_wake_flush_waiters`), [`page_buffer.c:12934-12951`](https://github.com/CUBRID/cubrid/blob/a8f6fe54857f6403cb355fa686904ca7c223f7a6/src/storage/page_buffer.c#L12934-L12951) (`pgbuf_wakeup_uncond`), [`src/thread/thread_entry.cpp:598-616, 895-914`](https://github.com/CUBRID/cubrid/blob/a8f6fe54857f6403cb355fa686904ca7c223f7a6/src/thread/thread_entry.cpp#L598-L616).
- **Evidence Level:** Level 3 (complete actor schedule) + Level 4 (`objdump -dC -r` of release `page_buffer.c.o`).
- **Mechanism:**
  1. Waiter `W` sets `flush_wait_error = NO_ERROR`, locks `th_entry_lock`, unlocks `bufptr->mutex`, and calls `thread_suspend_wakeup_and_unlock_entry ()`, which unlocks `W->th_entry_lock` on return (`thread_entry.cpp:615`).
  2. If `W` wakes from an interrupt (`THREAD_RESUME_DUE_TO_INTERRUPT`), `W` executes `if (cur_thrd_entry->resume_status != THREAD_PGBUF_RESUMED)` (`8078`) and reads `cur_thrd_entry->flush_wait_error` (`8112`) **without holding `th_entry_lock` or `bufptr->mutex`**.
  3. Concurrently, flusher `F` in `pgbuf_wake_flush_waiters ()` writes `crt_waiter->flush_wait_error = flush_error` (`12309`, **outside `th_entry_lock`**) and calls `pgbuf_wakeup_uncond ()`, which locks `th_entry_lock` (`12938`) and writes `resume_status = THREAD_PGBUF_RESUMED` (`12939`).
  4. Release `objdump` confirms `0x104(%r13)` (`flush_wait_error`) is stored before `thread_lock_entry` in `pgbuf_wake_flush_waiters`, and `0xf8(%r14)` (`resume_status`) + `0x104(%r14)` (`flush_wait_error`) are loaded unlocked in `pgbuf_block_bcb`.
- **Consequence:** Unconditional C++17 data race (UB / TSan failure) on `resume_status` and `flush_wait_error`. Because `pthread_mutex_lock` is acquire-only, on weakly ordered architectures (ARM64) or under reordered loads, `W` can observe `resume_status == THREAD_PGBUF_RESUMED` with stale `flush_wait_error == NO_ERROR` and return `NO_ERROR` for a failed flush.
- **Cheapest decisive check:** Run a ThreadSanitizer (`TSan`) multi-threaded test interrupting a thread waiting in `pgbuf_block_bcb (..., PGBUF_LATCH_FLUSH, ...)` concurrently with `error_locked` -> `pgbuf_wake_flush_waiters ()`.
- **Fix direction:** Assign `crt_waiter->flush_wait_error = flush_error` inside `crt_waiter->th_entry_lock` (before `resume_status = THREAD_PGBUF_RESUMED`), and in `pgbuf_block_bcb ()` re-acquire `thread_lock_entry (cur_thrd_entry)` before reading `resume_status` and `flush_wait_error` (matching `pgbuf_timed_sleep ()` at `page_buffer.c:8314-8345`).

### `R-02` (`SYS-02`, P2): `pgbuf_flush_seq_list ()` unconditional `er_clear ()` wipes caller error in `SA_MODE` via `log_sysop_end_final ()`

- **Owner:** Systems.
- **Locations:** [`src/storage/page_buffer.c:5341`](https://github.com/CUBRID/cubrid/blob/a8f6fe54857f6403cb355fa686904ca7c223f7a6/src/storage/page_buffer.c#L5341) (`pgbuf_flush_seq_list`), [`src/transaction/log_manager.c:4166, 4517`](https://github.com/CUBRID/cubrid/blob/a8f6fe54857f6403cb355fa686904ca7c223f7a6/src/transaction/log_manager.c#L4166).
- **Evidence Level:** Level 3 (source path proof; runtime execution unrun).
- **Mechanism:** In `!defined (SERVER_MODE)` (`SA_MODE`), `log_sysop_abort ()` -> `log_sysop_end_final ()` invokes `(void) logpb_checkpoint (thread_p)` without `er_stack_push ()` (contrast `log_run_deferred_restart_checkpoint ()` at `log_manager.c:1193`). Any page write failure during that checkpoint triggers `er_clear ()` at `page_buffer.c:5341`, wiping the error that caused the sysop abort.
- **Cheapest decisive check:** In `SA_MODE` debug build, abort a sysop when `LOG_ISCHECKPOINT_TIME ()` is true and inject a `pwrite` error in `pgbuf_flush_seq_list ()`; check `er_errid ()` after `log_sysop_abort ()`.
- **Fix direction:** Wrap `logpb_checkpoint ()` in `log_sysop_end_final ()` (`log_manager.c:4166`) or `pgbuf_flush_seq_list ()` with `er_stack_push ()` / `er_stack_pop ()` when an error is set.

---

## Minor Non-Blocking Notes (P3)

- **`M-01` (`SYS-03` / `REC-02`, P3):** [`src/transaction/boot_sr.c:6669`](https://github.com/CUBRID/cubrid/blob/a8f6fe54857f6403cb355fa686904ca7c223f7a6/src/transaction/boot_sr.c#L6669) casts `(void) heap_flush (thread_p, boot_Db_parm_oid);` without calling `er_clear ()` on failure, leaving a stale `ER_IO_WRITE` on the thread when `boot_dbparm_save_volume ()` returns `NO_ERROR` (crash recovery is unaffected because WAL already holds `RVHF_UPDATE` + `RVPGBUF_FLUSH_PAGE`).
- **`M-02` (`SYS-04`, P3):** In [`pgbuf_invalidate_all ()`](https://github.com/CUBRID/cubrid/blob/a8f6fe54857f6403cb355fa686904ca7c223f7a6/src/storage/page_buffer.c#L3620-L3628), if page 1 fails permanently with a distinct error (e.g., `ER_IO_WRITE_OUT_OF_SPACE`) and page 2 hits a transient `ER_IO_WRITE` that succeeds on retry, page 2's `er_set` already overwrote page 1's error before line 3624 skips `er_clear ()`. Isolating the retry error stack (`F-01` fix) resolves this automatically.
- **`M-03` (`CONC-3`, P3):** In [`pgbuf_invalidate_all ()`](https://github.com/CUBRID/cubrid/blob/a8f6fe54857f6403cb355fa686904ca7c223f7a6/src/storage/page_buffer.c#L3620-L3659), after a failed first attempt clears `ER_IO_WRITE` (when `error_code == NO_ERROR`), if another thread picks up the page (`!dirty && is_flushing`) or fixes it (`fcnt > 0`) before `PGBUF_BCB_LOCK (bufptr)` at line 3629, `pgbuf_invalidate_all ()` skips `pgbuf_invalidate_bcb ()` safely via `pgbuf_bcb_avoid_victim ()` (`3655`) and returns `NO_ERROR` without waiting for the new flush.

---

## Pre-Existing Defects (Not Caused by PR #9342)

1. **`PRE-01` (`CONC-2` / `REC-01`, P2):** [`src/storage/page_buffer.c:5282-5286`](https://github.com/CUBRID/cubrid/blob/a8f6fe54857f6403cb355fa686904ca7c223f7a6/src/storage/page_buffer.c#L5282-L5286) — `assert (LSA_ISNULL (&bufptr->oldest_unflush_lsa) || LSA_GT (&bufptr->oldest_unflush_lsa, &seq_flusher->flush_upto_lsa))` reads non-atomic `bufptr->oldest_unflush_lsa` twice without holding `bufptr->mutex` when `pgbuf_bcb_safe_flush_internal ()` blocked (`locked_bcb == false`) and without checking `VPID_EQ`. Confirmed by debug object disassembly (`LSA_ISNULL` and `LSA_GT` calls precede the re-lock at line 5306). Directly adjacent to the PR's modified hunk at lines 5289-5291; line 5282 could use `pgbuf_bcb_safe_flush_force_lock ()` + `VPID_EQ`.
2. **`PRE-02` (`SP-PRE-01` / `SYS-PRE-01`):** [`src/storage/overflow_file.c:314, 338-343, 352, 668-681`](https://github.com/CUBRID/cubrid/blob/a8f6fe54857f6403cb355fa686904ca7c223f7a6/src/storage/overflow_file.c#L314) — `overflow_traverse (..., OVERFLOW_DO_FLUSH)` fixes each overflow page with `PGBUF_LATCH_WRITE` and never unfixes `pgptr` on either success or error (`pgbuf_flush_with_wal ()` does not unfix). Currently unreachable from `tde_change_mk ()` (`tde_Keyinfo_oid`) and `boot_dbparm_save_volume ()` (`boot_Db_parm_oid`), which are small `REC_HOME` records, though this PR promotes `overflow_flush ()` to return `int`.
3. **`PRE-03` (`SYS-PRE-02` / `OLD-1`):** [`src/storage/page_buffer.c:3518-3522`](https://github.com/CUBRID/cubrid/blob/a8f6fe54857f6403cb355fa686904ca7c223f7a6/src/storage/page_buffer.c#L3518-L3522) — `pgbuf_invalidate ()` returns `ER_FAILED` without unfixing `pgptr` on flush failure; production `DISK_FLUSH_AND_INVALIDATE` callers run in `SA_MODE` (`restoredb`), and `SERVER_MODE` exposes only the `!NDEBUG` fault-injection helper `pgbuf_fi_move_page ()`.

---

## Safety Facts & Effects Outside the Diff

| # | Behavior / Unchanged Consumer | Safety Fact & Tested Conditions | Evidence Level | Uncertainty / Scope Limit |
|---|---|---|---|---|
| **SF-1** | `pgbuf_flush_seq_list ()` checkpoint `chkpt_smallest_lsa` & `logpb_checkpoint ()` (`log_page_buffer.c:7505-7900`) | Every failed/waited/in-flight page (`<= flush_upto_lsa`) folds `flushing_lsa` (5257, 5313) or `oldest_unflush_lsa` (5333-5339) under `bufptr->mutex` with `VPID_EQ` and `<= flush_upto_lsa` guards; `fileio_synchronize_all ()` flushes DWB and volumes before `LOG_END_CHKPT`. | Level 3 | Subject to `R-01` (`CONC-1`) under concurrent interrupt + weak memory ordering; runtime checkpoint fault-injection not re-run on `a8f6fe54857f` (author tested prior commit). |
| **SF-2** | `pgbuf_flush_seq_list ()` time-limit break (`5358-5361`) | `seq_flusher->flush_idx++` before `break` ensures strict progress per interval (`<= flush_cnt`) and avoids infinite loops on slow failing writes while counting only `done_flush == true` in `flushed_pages` / `control_flushed`. | Level 3 | Source proof; not executed at runtime. |
| **SF-3** | `pgbuf_flush_with_wal ()` under `PGBUF_LATCH_READ` (`heap_file.c:7219,7266`, `file_manager.c:4256`) and `WRITE` (`file_manager.c:4265`, `overflow_file.c:672`) | Holding `READ`/`WRITE` blocks concurrent `WRITE` latchers; loop exits with `pgptr` only when `!dirty && !flushing` under `bufptr->mutex`, bounded to at most 1 `ER_IO_WRITE` retry. | Level 3 (plus `file_destroy` Level 5 probe for `F-01`) | Subject to `F-01` (`SYS-01`) when caller already holds an error, and `R-01` (`CONC-1`). |
| **SF-4** | `pgbuf_bcb_flush_with_wal ()` error code vs `er_errid ()` (`12183`) | Setting `error = ER_FAILED` at line 12183 preserves the underlying `er_errid ()` (`ER_IO_WRITE`, `ER_IO_WRITE_OUT_OF_SPACE`, `ER_TDE_*`, `ER_DWB_DISABLED`), so non-`ER_IO_WRITE` errors do not trigger useless retries. | Level 3 | Source proof. |
| **SF-5** | `pgbuf_invalidate_all ()` never drops dirty/flushing pages (`3637-3666`); `dwb_load_and_recover_pages ()` (`double_write_buffer.cpp:3350`), `log_unformat_ahead_volumes ()` (`log_recovery.c:5715`) | Failed pages stay buffered and set `error_code = ER_FAILED`; `pgbuf_bcb_avoid_victim ()` (`3655`) skips `DIRTY \| FLUSHING` BCBs. Recovery callers abort safely before overwriting/unformatting. | Level 3 | Retry path in `pgbuf_invalidate_all ()` was not executed at runtime (`M-03`, `F-01`). |
| **SF-6** | `log_final ()` (`log_manager.c:2053`), `log_recovery ()` (`log_recovery.c:1007`) | `pgbuf_flush_all_helper ()` returns `ER_FAILED` on waited-for flush failure without `er_clear ()`, preventing `is_shutdown = true` or premature `is_restore_incomplete = 0`. | Level 3 | Source proof. |
| **SF-7** | `tde_change_mk ()` (`tde.c:735`), `xtde_change_mk_without_flock ()` (`tde.c:1527`), `boot_reset_mk_after_restart_from_backup ()` (`boot_sr.c:3350`) | `heap_flush ()` error aborts commit/shutdown cleanly so DBA does not remove previous master key when DWB is off. | Level 3 | Async DWB flush failure propagation (`CBRD-29072`) is out of scope per PR description. |
| **SF-8** | `fileio_get_volume_label (flush_vpid.volid, PEEK)` (`page_buffer.c:8117-8118`) | `er_estimate_size ()` and `er_vsprintf ()` (`error_manager.c:3358-3362, 3757-3763`) handle `NULL` `%s` safely as `"(null)"`. | Level 3 | Source proof. |
| **SF-9** | `PGBUF_BCB_ASYNC_FLUSH_REQ` cleared on `error_locked` vs `pgbuf_wakeup_reader_writer ()` assert (`8509`) | Every path clearing `FLUSHING_TO_DISK_FLAG` wakes all `PGBUF_LATCH_FLUSH` waiters under the same `bufptr->mutex` hold before releasing. | Level 3 | Source proof. |

---

## Coverage and Verification

Full path-by-path matrix and shared challenge records are in [pr-9342-review-coverage.md](pr-9342-review-coverage.md) (promoted alongside this report as `pr-9342-review-coverage.md`).

| Check | Revision / Preset | Result | Notes |
|---|---|---|---|
| `direnv exec . just configure-build` | `a8f6fe54857f` (`debug_gcc`) | **Pass** (exit 0, `1748/1748` targets) | 0 warnings in all 9 modified files; installed cleanly via `just install` into isolated worktree prefix. |
| `direnv exec . just configure-build` | `a8f6fe54857f` (`release_gcc`) | **Blocked on unrelated base code** (exit 1) | Failed at `src/object/object_domain.c:3624` (`-Werror=return-local-addr` on GCC 11.5.0); unrelated to PR #9342. |
| Direct `-O2 -DNDEBUG -Wall -Werror -S -o /dev/null` compile of all 14 modified TUs (`cubrid`, `sa`, `cs`, `cs_mc`) | `a8f6fe54857f` (`release_gcc` flags) | **Pass** (exit 0, 14/14 TUs) | 0 warnings and 0 errors across `SERVER_MODE`, `SA_MODE`, `CS_MODE`, and `NDEBUG`. |
| `cubrid-static-check 531e34d0c7... a8f6fe54857f...` (against `debug_gcc` compile DB) | `531e34d0c7..a8f6fe54857f` | **0 defects / 2 complexity flags** (exit 1 from lizard threshold) | `cppcheck`: 0, `clang-tidy`: 0, `PMD CPD`: 0; `lizard` flagged `pgbuf_invalidate_all` (CCN 18->25, len 63->96) and `pgbuf_flush_with_wal` (CCN 5->10, len 30->62). |
| `ctest --test-dir build_preset_debug_gcc --output-on-failure --no-tests=error` | `a8f6fe54857f` (`debug_gcc`) | **Not applicable** (exit 8: 0 tests configured) | `debug_gcc` disables unit-test targets; no `unit_tests/page_buffer/` directory exists in tree. |
| `objdump -dC` inspection of `page_buffer.c.o` (`release_gcc` & `debug_gcc`) | `a8f6fe54857f` | **Confirmed `R-01` & `PRE-01` codegen** (exit 0) | Verified unlocked `resume_status` / `flush_wait_error` loads/stores and unlocked two-read `oldest_unflush_lsa` assert. |
| Level 5 `csql -S` + `gdb -nx -batch` probes (`F-01` Mode A & Mode B) | `a8f6fe54857f` (`debug_gcc`, DWB off) | **Reproduced `F-01` Mode A & Mode B** | Probe A: `er_errid` `-3 -> 0` (`writes=2`); Probe B: `er_errid=-4`, `writes=1`, `SIGABRT` at `file_manager.c:4409`. |

**Coverage gaps / unexecuted checks:** Multi-threaded `TSan`/ARM64 runtime check (`R-01`), `SA_MODE` checkpoint-on-sysop-abort probe (`R-02`), live-server checkpoint + `pgbuf_invalidate_all ()` fault-injection replay, and TC PR #5958 execution (`cbrd_28526`) were not executed in this review.

---

## Unverified Risks and Dropped Candidates

- **Retained unverified material risks:** `R-01` (`CONC-1`, P2) and `R-02` (`SYS-02`, P2) above.
- **Dropped candidates by reviewer:**
  - **Systems:** 0 dropped (all 4 candidates retained: `SYS-01` -> `F-01`, `SYS-02` -> `R-02`, `SYS-03` -> `M-01`, `SYS-04` -> `M-02`; 2 pre-existing retained as `PRE-02`, `PRE-03`; 6 rejected hypotheses stayed cleared).
  - **Concurrency:** 0 dropped (`CONC-1` -> `R-01`, `CONC-2` merged with `REC-01` -> `PRE-01`, `CONC-3` -> `M-03`; `OLD-1` -> `PRE-03`, `OLD-2` -> `PRE-02`, `OLD-3` noted under `INV-6`; 6 rejected hypotheses stayed cleared).
  - **Storage and Performance:** 0 dropped (`SP-PRE-01` merged -> `PRE-02`; 6 rejected hypotheses stayed cleared).
  - **Recovery:** 0 dropped (`REC-01` merged -> `PRE-01`, `REC-02` merged with `SYS-03` -> `M-01`; 7 rejected hypotheses stayed cleared).

---

## Budget Accounting

- **Budget mode:** Bounded (default; no explicit user spending ceiling; no hard cap enforced, overshoot possible).
- **Planned & actual agents:** 4 read-only `research` subagents (`Systems`: `Gemini Neon (XHigh)`; `Concurrency`: `Gemini Neon (XHigh)`; `Storage and Performance`: `Gemini Neon (High)`; `Recovery`: `Gemini Neon (High)`) + Coordinator verification/replay (`debug_gcc` build/install, `release_gcc` `-Werror` object builds, `cubrid-static-check`, `objdump`, Level 5 `csql -S` + `gdb` probes). `HA` marked not applicable with source-based justification.
- **Cross-vendor diversity note:** Reduced diversity (`invoke_subagent` exposes Gemini models only; Shared Challenges #1 and #2 were assigned independently to separate Gemini Neon seats).
- **Telemetry / measured usage:** Per-agent token/quota telemetry is unavailable in this harness (unknown per-agent consumption). All 4 specialist reports and coordinator verification completed within bounded scope without retries or restarts.
