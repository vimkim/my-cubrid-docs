# Locator/storage review of PR #8839 at e6692c2d05 (attempt 3): F2 fix

The fix is correct. I found no new P0, P1 or P2 problem. Routing every load that has a non-empty ignored-error list to the per-row path removes F2: a filtered error now skips only its own row. Loads without an error control file stay on the batch path. Nothing in this commit loses rows, corrupts unique statistics, or leaves partial heap, index or OOS state. The cost is speed: ordinary classes loaded with any error control file now insert one row at a time. Everything below is from reading the source. I ran no build, database or probe, as the read-only assignment required. The strongest evidence is level 3, so the runtime facts are listed as unproven.

**Pinned identity**
- `git rev-parse HEAD` = `e6692c2d0542d0594a584a7bc6568d4d794bb0d4`; the checkout is clean.
- Base is `7bfcaf7c8c`; the previous reviewed head is `3480a79914`.
- Incremental diff: `load_server_loader.cpp` (+5/−1), `locator_sr.c` (−15), `locator_sr.h` (−1).

**Paths inspected**
- `src/loaddb/load_server_loader.cpp`: `flush_records` :966-1067, `finish_line` :884-960, `stop_scancache` :1418-1450.
- `src/loaddb/load_db.c`:720-742.
- `src/loaddb/load_object.c`:993-1167.
- `src/loaddb/load_common.cpp`:214, 252-301, 338.
- `src/loaddb/load_error_handler.cpp`:75-205.
- `src/transaction/locator_sr.c`: :6770-6800 (`locator_finalize_oos_record`), :6836-7187 (`locator_insert_force`), :16766-16922 (`locator_multi_insert_force`).
- `src/storage/heap_oos.cpp`:188-312 and 892-905.
- `src/storage/heap_pending_record.hpp`.
- `src/storage/btree.c`:33150-33176.
- `src/transaction/log_tran_table.c`:3894-3955.
- `src/storage/heap_file.c`:26965-27020.
- `src/base/error_code.h`.
- The base versions of `has_errors_filtered_for_insert` and `flush_records`.

## Invariants

### 1. When `m_ignored_errors` is non-empty (level 3)
- **Only one place fills it:** `load_db.c:741` `get_ignored_errors (args.m_ignored_errors)`, inside `if (!args.error_file.empty ())` (:720). The default constructor leaves it empty (`load_common.cpp:214`). The server reads it only from `unpack` (:296-302). No other writer exists; grep finds only these places and the reads at `load_error_handler.cpp:164` and `load_server_loader.cpp:1008`. `--syntax-check` together with an error control file is rejected (:722-729).
- **Any error control file makes it non-empty.** `er_filter_fileset` (`load_object.c:1050-1052`) calls `init_load_err_filter`, which sets:
  - index 0;
  - -24..-33 (`ER_DISK_*ALMOST_OUT_OF_SPACE`);
  - -125 (`ER_BO_NOTIFY_AUTO_VOLEXT`);
  - -614 (`ER_LOG_MAX_ARCHIVES_HAS_BEEN_EXCEEDED`).
  
  `get_ignored_errors` scans from i=0 and pushes `-0 = 0` (:1157-1166). An empty or comment-only file therefore yields 13 entries.
- **`+DEFAULT` still leaves an entry.** `default_clear_err_filter` (:1022-1032) clears 0, -24..-33 and -125, but not -614. So the list stays non-empty.
- **The only empty case:** `+DEFAULT` plus `+614`, with no `-` lines. Then nothing can be filtered on the server, because `is_error_filtered` does an exact lookup (`load_error_handler.cpp:162-170`). The batch path is correct there.

### 2. Equivalence between "a filter can apply" and the per-row path (level 3)
The server filters an error only through `is_error_filtered(er_errid())`, which looks up `m_ignored_errors`.
- If the list is empty, `on_failure` always calls `m_session.fail()` (:75-82, :136-139).
- The batch path (:1053-1065) runs only when the list is empty and HA is disabled. Any error there fails the session.
- The batch path's `return` without `m_recdes_collected.clear()` is reached only on a failed session. The next `flush_records` returns at `is_failed()` (:979).

So every load where a filtered error can arise during insert goes per-row. Every load without an error control file and with HA disabled goes batch.

### 3. Per-row skip leaves no partial state (level 3)
In `locator_insert_force`, the per-row call passes `from_copyarea=true` and the pending record (:1016-1019). The order of operations is:
1. OOS finalize (`locator_finalize_oos_record` → `heap_oos_finalize_record`, which writes the OOS chains).
2. `heap_insert_logical`. The per-row path does not set `LC_FORCE_FLAG_BULK_LOGGING`, so `heap_log_insert_physical` is undo-logged (`heap_file.c:27010-27013`).
3. Index insert (`locator_add_or_remove_index`, where a function index can raise -784).
4. The FK check, skipped by `LC_FORCE_FLAG_DONT_CHECK_FK`.

All of these run inside the per-row `log_sysop_start`. On error the code calls `heap_oos_begin_insert_publication` (clears thread `oos_oids` and the tdes queue, `heap_oos.cpp:892-905`), then `on_failure`, then `log_sysop_abort` (:1026-1031). The abort undoes the heap row, every index entry already inserted, and the OOS chunks.

Unique stats: SINGLE_ROW_INSERT goes through `logtb_tran_update_unique_stats(..., true)` (`btree.c:33163-33172`). That writes an undo-logged `RVBT_MVCC_INCREMENTS_UPD` (`log_tran_table.c:3906-3927`), so the stats roll back with the system operation. The scan cache's `m_index_stats` stays empty, and `stop_scancache` (:1425-1445) adds zeros. The heap, index, unique-stats and OOS code is unchanged from `3480a79914`; this commit only changes which loads reach it.

### 4. Errors raised in `finish_line` (level 2)
Errors from `heap_attrinfo_prepare_record`, -1395 and the partition check (:897-922) are unchanged. They drop the row before it is collected and never reach `flush_records`.

### 5. The removal compiles (level 2)
No callers of `has_errors_filtered_for_insert` remain in `src/`. `<algorithm>` (`locator_sr.c:27`) was there before the PR, and an unused include is harmless. `locator_sr.h` still uses `std::vector` at :230.

## Safety facts
| ID | Fact | Evidence | Status |
|---|---|---|---|
| SF-1 | The ignored-error list is non-empty exactly when an error control file is given (with the `+DEFAULT +614` exception, which filters nothing) | `load_db.c:720-742`, `load_object.c:1004-1166` | Level 3 |
| SF-2 | With an empty list, no error is filtered, so the batch path never silently drops a batch | `load_error_handler.cpp:162-190`, `:75-82` | Level 3 |
| SF-3 | A filtered error on the per-row path rolls back exactly one row's heap, index, unique-stats and OOS writes | `locator_sr.c:6836-7187`, `btree.c:33163-33172`, `log_tran_table.c:3906-3927`, `heap_file.c:27010` | Level 3; runtime unproven at this head |
| SF-4 | The operation type is fixed for the whole session (`m_ignored_errors` is fixed), so one scan cache never mixes `m_index_stats` accumulation with logged stats | `load_server_loader.cpp:1008, 1015` | Level 3 |

## Candidate findings
None.

## Source-only risks (not new, not blocking)
- **SR-a [P4, pre-existing semantics]:** index 0 is in the list by default. In a release build, if a callee returns an error without calling `er_set`, `er_errid()==0` counts as filtered and the row is skipped silently. `ASSERT_ERROR` catches this in debug builds. On base the same case dropped a whole batch, so head is no worse. Fix direction: skip 0 in `get_ignored_errors`, or make `is_error_filtered` ignore 0.

## Cleared risks and rejected hypotheses
- **"A load with a filtered insert error still reaches the batch path"** — rejected by SF-1 and SF-2.
- **"`+DEFAULT` empties the list and reopens F2"** — rejected: -614 stays set, and an empty list filters nothing.
- **"A load without an error control file moves off the batch path"** — rejected: an empty list and HA disabled always take the batch branch (:1011).
- **"Unique violation with a control file that lacks -670 now behaves differently"** — not a defect. SINGLE_ROW_INSERT raises -670 at the insert instead of at `stop_scancache`. The session still fails, and only the reported line differs.
- **"A notification overwrites `er_errid` after a real failure and gets filtered"** — not new. The window is inside `locator_insert_force`'s error path, before `on_failure`. It existed on base for both paths, and base lost a whole batch in that case.
- **"A user filters -72 or -495 (unilateral abort or interrupt)"** — pre-existing. The base partition and -670 per-row paths behaved the same way.

## Performance model (code-based; the coordinator measures)
Path changes compared with base:
- **Ordinary class, HA off, control file without -670:** batch (MULTI_ROW_INSERT) → per-row SINGLE_ROW_INSERT. This is the main slowdown. Base silently lost batches here (F2 on ordinary classes).
- **Ordinary class, -670 filtered (HA on or off):** per-row MULTI_ROW_INSERT → per-row SINGLE_ROW_INSERT. Expected since `ca127dd6ed` (stats correctness).
- **Partition, no file, HA off:** per-row with pruning → batch. This is the PR's gain.
- **Partition, with file:** per-row SINGLE with pruning → per-row SINGLE without pruning. About equal.

Compared with `3480a79914`: any class with a control file that does not list -670 or -886 goes from batch to per-row.

Per-row cost drivers:
- one system operation per row;
- one logged heap insert per row instead of one page-image redo per page plus `heap_log_postpone_heap_append_pages`;
- one `RVBT_MVCC_INCREMENTS_UPD` record per unique index per row;
- no new-page bulk allocation.

Attempt 2 measured the per-row path about 20% slower in a debug build.

**Alternative: retry a failed batch row by row.** It is feasible, but it is not cheap or simple. It would have to handle:
1. **OOS (main obstacle).** `locator_multi_insert_force` first calls `heap_oos_finalize_record` on every row (`locator_sr.c:16799-16808`). That overwrites each inline stub with the chain head OID (`heap_oos.cpp:293-299`) and sets the pending record to `finalized` (`heap_pending_record.hpp` `finish`). `log_sysop_abort` then deletes those chains. A per-row retry would see `is_finalized()`, only validate (`heap_oos.cpp:202-205`), and insert heap rows that point to rolled-back OOS chains. The original stub index is overwritten, so `resolve()` cannot rebuild it. A retry needs a pristine copy of each record before the batch, or must be limited to batches without OOS values.
2. **Unique stats.** MULTI_ROW_INSERT adds to `scan_cache->m_index_stats` without logging (`btree.c:33153-33162`), and the abort does not revert it. Snapshot `m_index_stats` before the batch and restore it after the abort. This part is cheap.
3. **Page fixes.** Some error returns in `locator_multi_insert_force` (big-record path :16820-16826, tail loop :16904-16912) leave `scan_cache->page_watcher` fixed with `cache_last_fix_page` set. Unfix it and reset the cache before the abort and retry.
4. **Error handling.** The first filtered failure has already cleared the error and set the line flag, so reset the flag before retrying. Rows may fail in a different order because the batch groups small records per page.
5. **Cost profile.** Each batch with a bad row costs up to about twice its work. That is good when bad rows are rare and worse than per-row when they are dense.

**Cheaper partial refinement:** treat the default notification codes {0, -24..-33, -125, -614} as not insert-filtering. A control file with only comments or `+DEFAULT` would then keep the batch path. Real control files usually list error codes, so this helps little. Removing 0 from that set would also fix SR-a.

## Shared challenge answer
- Every load in which a filtered error can be raised during insert goes per-row (SF-1, SF-2).
- Every load without an error control file and with HA disabled stays on the batch path.
- No load now loses rows beyond the failing row, corrupts unique statistics, or leaves partial heap, index or OOS state (SF-3, SF-4). The evidence is level 3 and needs runtime confirmation.

## Suggested probes
1. Rerun the F2 probe (`coordinator/probe-fidx`) on this head with `-784` filtered. Expect 99 rows for both `tf__p__p0` and the ordinary `tfo`; base gave 99 and 0, `3480a79914` gave 0 and 0. Then run `checkdb -S`.
2. Table with a PK and a function index, filtering -670 and -784, input with duplicate keys and bad dates. Expect `COUNT(*)` to equal the valid rows, the index header to match, and `checkdb -S` to exit 0.
3. Class with an OOS-sized column; one bad row that carries an OOS value; -784 filtered. Expect `checkdb` clean and no orphan OOS chain.
4. Path check: with `gdb -batch` breakpoints on `locator_multi_insert_force` and `locator_insert_force`, confirm the batch path with no file and the per-row path with an empty or comment-only file.
5. Performance: ordinary table with about 1M rows, no file versus an empty control file, on base and head.

**Coverage:** complete for assignments 1-5 and the shared question, at source level. **Budget:** about 30 tool calls, within the target.
