# Code Review Report — CUBRID/cubrid#9030 (CBRD-28187)

- **Review Goal**: Independent code review of [CUBRID/cubrid#9030](https://github.com/CUBRID/cubrid/pull/9030) (`[CBRD-28187] Cache permanent-volume sector bitmaps for OOS reads`) and its linked testcase PRs at pinned snapshot `e4c3c1ccb7`.
- **Repository**: `CUBRID/cubrid` (Draft PR `#9030`, author `vimkim`, ticket [CBRD-28187](https://jira.cubrid.org/browse/CBRD-28187))
- **Comparison**: `git diff e228a2a9d0342c4c0c04950932300f467a1d3a5c e4c3c1ccb708ed7684ab0ef68b93d5116a1155a1` (8 files changed, +836 / -6)
  - **Base SHA**: `1232b013953eefdba0fafe2610ded23443a572a2` (`develop`)
  - **Merge-base SHA**: `e228a2a9d0342c4c0c04950932300f467a1d3a5c`
  - **Head SHA**: `e4c3c1ccb708ed7684ab0ef68b93d5116a1155a1`
- **Linked TC PRs**:
  - [CUBRID/cubrid-testcases#4830](https://github.com/CUBRID/cubrid-testcases/pull/4830) (`tc/pr-9030`, `813ed6e2faf1a83ea1f69caff5b3c7bcb7c634ce` vs `develop` `bbf7e68f8445ce23cb87f920c8b62db77ad1b029`): 0 changed files.
  - [CUBRID/cubrid-testcases-private-ex#5560](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/5560) (`tc/pr-9030`, `4f4012a39539297c7ada9eb5d3272e8c74b0603d` vs `develop` `ec88118bf4716ccca894413b37f06f6694efb8ef`): 0 changed files.
- **Review Date**: 2026-12-08 (Asia/Seoul)

---

## Verdict and Follow-up

- **Verdict**: `changes-required`
- **Blocking Defects**: `1` (`P0: 0`, `P1: 0`, `P2: 1`, `P3: 0`)
- **Follow-up review required**: `no` (for snapshot `e4c3c1ccb7`; all planned specialist coverage and verification for this snapshot are complete with no material unproven risk. A fresh delta review is required once a fix commit for `F-1` is pushed).
- **Principal Result**: The lock-free `DISK_STAB_SNAPSHOT` design (`std::atomic` acquire/release publication, `PGBUF_LATCH_WRITE` + `CSECT_DISK_CHECK` writer serialization, retired-snapshot retention until `disk_cache_final`, and runtime/recovery hook placement) is sound across OOS reads, CDC/flashback, HA standby, and normal crash recovery, and passes 13/13 OOS/`pgbuf` CTests. However, `disk_stab_cache_load_all_volumes()` iterates `0 .. disk_Cache->nvols_perm - 1` unconditionally right after `log_initialize()`, which crashes (`SIGABRT` in Debug, restart failure in Release) during incomplete recovery when `log_recovery_notpartof_volumes()` -> `log_unformat_ahead_volumes()` has unmounted and deleted an ahead permanent volume without decrementing `disk_Cache->nvols_perm` (`F-1`).

---

## Confirmed Findings

#### F-1 [P2] `disk_stab_cache_load_all_volumes` fails `boot_restart_server` after incomplete recovery when ahead permanent volumes are unformatted

- **Priority / Disposition**: `P2` — **Confirmed, Blocking** (independently identified by Concurrency (`CONC-1`) and Recovery & Storage (`REC-1`) under Shared Challenge #1; confirmed via coordinator Level-5 `gdb` reproduction and base comparison).
- **Pinned Locations & Symbols**:
  - [`src/storage/disk_manager.c:3076-3094`](https://github.com/CUBRID/cubrid/blob/e4c3c1ccb708ed7684ab0ef68b93d5116a1155a1/src/storage/disk_manager.c#L3076-L3094) (`disk_stab_cache_load_all_volumes`, calling `disk_stab_cache_load_volume`)
  - [`src/transaction/boot_sr.c:2484-2489`](https://github.com/CUBRID/cubrid/blob/e4c3c1ccb708ed7684ab0ef68b93d5116a1155a1/src/transaction/boot_sr.c#L2484-L2489) (`boot_restart_server`)
  - Interacting unchanged paths: [`src/transaction/log_recovery.c:969-972`](https://github.com/CUBRID/cubrid/blob/e4c3c1ccb708ed7684ab0ef68b93d5116a1155a1/src/transaction/log_recovery.c#L969-L972), [`src/transaction/log_recovery.c:5569-5624`](https://github.com/CUBRID/cubrid/blob/e4c3c1ccb708ed7684ab0ef68b93d5116a1155a1/src/transaction/log_recovery.c#L5569-L5624) (`log_unformat_ahead_volumes`, `log_recovery_notpartof_volumes`), [`src/storage/disk_manager.c:3157-3162`](https://github.com/CUBRID/cubrid/blob/e4c3c1ccb708ed7684ab0ef68b93d5116a1155a1/src/storage/disk_manager.c#L3157-L3162) (`disk_cache_load_all_volumes`), [`src/storage/disk_manager.c:4755-4761`](https://github.com/CUBRID/cubrid/blob/e4c3c1ccb708ed7684ab0ef68b93d5116a1155a1/src/storage/disk_manager.c#L4755-L4761) (`disk_is_page_sector_reserved_uncached`)
- **Preconditions, Actors, and Input**:
  - `boot_restart_server()` (`restoredb` or crash restart, `SA_MODE` or `SERVER_MODE`) performing **incomplete recovery** (`did_incom_recovery == true`) where at least one permanent volume extension (`volid >= 1`) was mounted during `boot_find_rest_volumes()` from an ahead `_vinf` file (the exact scenario handled by `log_recovery_notpartof_volumes()` comment *"FIRST: ASSUME VOLUME INFORMATION WAS AHEAD OF US"*), and the recovery stop point precedes that volume's creation (`boot_Db_parm->last_volid < volid`).
- **Violated Invariant**:
  - `disk_stab_cache_load_all_volumes()` assumes every `volid` in `[0, disk_Cache->nvols_perm)` remains mounted after `log_initialize()`. However, `log_unformat_ahead_volumes()` calls `fileio_unformat()` directly without calling `disk_unformat()` or decrementing `disk_Cache->nvols_perm`.
- **Source Argument**:
  1. `boot_restart_server()` calls `boot_find_rest_volumes()` (`boot_sr.c:2415`), mounting vol 0 and vol 1 when vol 1 is listed in `_vinf`.
  2. `disk_manager_init(thread_p, true)` (`boot_sr.c:2422`) calls `disk_cache_load_all_volumes()` -> `fileio_map_mounted(..., disk_cache_load_volume)`, setting `disk_Cache->nvols_perm = 2`.
  3. `log_initialize()` (`boot_sr.c:2482`) -> `log_recovery()` stops early (`did_incom_recovery == true` with `boot_Db_parm->last_volid == 0`) and invokes `log_recovery_notpartof_volumes()` -> `fileio_map_mounted(..., log_unformat_ahead_volumes, &start_volid)` (`start_volid = 1`).
  4. `log_unformat_ahead_volumes()` invalidates buffer pages and calls `fileio_unformat()` on `volid = 1`, dismounting and deleting the file without decrementing `disk_Cache->nvols_perm` (which stays `2`).
  5. Immediately after `log_initialize()` returns, `boot_restart_server()` calls `disk_stab_cache_load_all_volumes()` (`boot_sr.c:2484`), which loops `for (volid = 0; volid < disk_Cache->nvols_perm; volid++)` and calls `disk_stab_cache_load_volume(thread_p, 1)` -> `disk_get_volheader(thread_p, 1, PGBUF_LATCH_READ, ...)`.
  6. Because `volid = 1` is dismounted (`fileio_get_volume_descriptor(1) == NULL_VOLDES`), `pgbuf_fix_debug()` calls `pgbuf_is_valid_page(..., no_error=false)` -> `disk_is_page_sector_reserved_uncached(..., debug_crash=true)`, triggering `assert(!debug_crash)` (`SIGABRT`) in Debug builds and failing `pgbuf_fix` / `boot_restart_server` in Release builds.
- **Coordinator Level-5 Reproduction & Base Attribution**:
  - **Environment**: `debug_gcc` build of pinned `e4c3c1ccb7`. Created `rec1db`, took Level-0 backup (`vol 0`), executed `CREATE TABLE` + `INSERT` + `COMMIT`, added permanent volume `rec1db_x001` (`volid = 1`), and ran `cub_admin restoredb -d ... -B ... rec1db` under `gdb -batch` injecting the ahead `rec1db_vinf` (entries for `0` and `1`) right before `boot_find_rest_volumes`.
  - **Expected result**: Incomplete recovery unformats `rec1db_x001`, updates `rec1db_vinf` to `volid 0` only, and completes `restoredb` with exit status `0`.
  - **Actual observed output (`e4c3c1ccb7`)**:
    ```text
    HIT boot_find_rest_volumes: injecting ahead vinf
    HIT log_unformat_ahead_volumes: volid=0 start_volid=1 nvols_perm=2
    HIT log_unformat_ahead_volumes: volid=1 start_volid=1 nvols_perm=2
    HIT disk_stab_cache_load_all_volumes: nvols_perm=2
    cub_admin: .../src/storage/disk_manager.c:4758: DISK_ISVALID disk_is_page_sector_reserved_uncached(THREAD_ENTRY*, VOLID, PAGEID, bool): Assertion `!debug_crash' failed.

    Program received signal SIGABRT, Aborted.
    #5  ... in disk_is_page_sector_reserved_uncached (..., volid=1, pageid=0, debug_crash=true) at disk_manager.c:4758
    #6  ... in disk_is_page_sector_reserved_with_debug_crash (..., volid=1, pageid=0, debug_crash=true) at disk_manager.c:4736
    #7  ... in pgbuf_is_valid_page (..., vpid=..., no_error=false) at page_buffer.c:11990
    #8  ... in pgbuf_fix_debug (..., caller_func="disk_get_volheader_internal") at page_buffer.c:2308
    #9  ... in disk_get_volheader_internal (..., volid=1, ...) at disk_manager.c:3681
    #10 ... in disk_stab_cache_load_volume (..., volid=1) at disk_manager.c:3059
    #11 ... in disk_stab_cache_load_all_volumes (...) at disk_manager.c:3087
    ```
  - **Base comparison**: Re-running the exact same state and `gdb` injection while short-circuiting `disk_stab_cache_load_all_volumes` (`return 0`, matching `e228a2a9d0` before PR #9030) exited normally (`[Inferior 1 ... exited normally]`), unformatted `rec1db_x001`, and wrote clean `rec1db_vinf` containing only `volid 0`.
  - **Evidence Level**: Level 5 (reproduced in running CUBRID utility `cub_admin restoredb` with base comparison).
- **Impact & Suggested Fix**:
  - **Impact**: Point-in-time / incomplete recovery fails to complete when an ahead permanent volume was mounted before recovery.
  - **Fix Direction**: In `disk_stab_cache_load_all_volumes()` (`src/storage/disk_manager.c:3076-3094`), iterate currently mounted volumes using `fileio_map_mounted()` (matching `disk_cache_load_all_volumes()` at `disk_manager.c:3161`) and skip non-permanent volumes, instead of looping `0 .. disk_Cache->nvols_perm - 1`. This also eliminates the `clang-tidy` `bugprone-too-small-loop-variable` finding at `disk_manager.c:3085`. Optionally, update `log_unformat_ahead_volumes()` (`log_recovery.c:5569`) to synchronize `disk_Cache->nvols_perm` and `disk_Cache->vols[volid]` as well.

---

## Safety Facts and Effects Outside the Diff

| Area | Changed Behavior & Consumers | Safety Facts | Evidence Level & Source |
|---|---|---|---|
| Lock-free snapshot memory model & writer serialization | `disk_is_page_sector_reserved_with_debug_crash` reads `stab_snapshot`, `nsect_total`, and `units[unit_index]` without latches; writers mirror `PAGE_VOLBITMAP` and `nsect_total` updates | (1) `stab_snapshot` uses `exchange(..., acq_rel)` paired with `load(acquire)`; all immutable fields and `placement_new` atomics happen-before publication. (2) Every `disk_stab_cache_store_unit` caller (`disk_stab_unit_reserve`, `disk_rv_reserve_sectors`, `disk_rv_unreserve_sectors`, `disk_stab_unit_unreserve`) holds `PGBUF_LATCH_WRITE` on the `PAGE_VOLBITMAP` page and `CSECT_DISK_CHECK` reader latch. (3) Every `disk_stab_cache_set_nsect_total` caller holds `PGBUF_LATCH_WRITE` on `page_volheader` (`disk_volume_expand` holds `mutex_extend` + `CSECT_DISK_CHECK` reader). `nsect_total` expands before `disk_extend` exposes free sectors in `[old_total, new_total)`. | Level 4 (`disk_manager.c:2882-3147`, `4088`, `4413`, `4538`, `5465`, `2050`, `2142`, `2198`; exercised by `ConcurrentSectorReserveUnreserveAndOosReadsStayConsistent`) |
| Retired snapshot lifetime & `disk_check_volume` | Superseded/invalidated `DISK_STAB_SNAPSHOT` structs are linked onto `stab_retired` (`mutex_stab_retire`) instead of freed immediately; `disk_check_volume` verifies/repairs `snap` | (1) `stab_retired` is freed only in `disk_cache_final()` (`disk_manager.c:2811-2857`), invoked only from `boot_server_all_finalize()` after all clients, vacuum, bestspace, CDC, DWB, and parallel query threads stop, or single-threaded `disk_manager_init()`. (2) `disk_check_volume` (`disk_manager.c:7072, 7158-7244`) holds `CSECT_DISK_CHECK` exclusively, preventing lost updates against runtime writers. | Level 4 (`disk_manager.c:2811-2890`, `7072-7255`; `boot_sr.c:3172-3245, 4112`) |
| `file_destroy` / `pgbuf_fix_if_not_deallocated` / OOS / CDC / Flashback | `oos_fix_page_if_oos`, `file_probe_heap_header`, `heap_bsmap_*`, `btree_*`, `vacuum_heap_page`, CDC (`log_manager.c`), Flashback (`flashback.c`) rely on `DISK_INVALID` for destroyed files | Base `e228a2a9d0` already released both `page_volheader` and `page_stab` read latches before returning from `disk_is_page_sector_reserved`; removing those latches widens no race. `disk_rv_unreserve_sectors` stores the cleared unit with `memory_order_release` before unfixing `PAGE_VOLBITMAP`. Omitting `logtb_set_check_interrupt` / `logtb_set_thread_wait_msecs` on the cached path is behaviorally identical because the cached path never fixes pages or waits. | Level 4 (`oos_file.cpp:2675`, `page_buffer.c:16542`, `disk_manager.c:4538`; verified by `StaleReadOfDestroyedFileAfterFlushFailsCleanlyWithZeroSectorFetches`) |
| Boundary & untrusted caller inputs (`SHOW SLOTTED PAGE`, `HEAP_ISVALID_OID`) | `slotted_page.c:4979, 5139` pass SQL-supplied `(volid, pageid)`; `pgbuf_is_valid_page` passes `debug_crash = !no_error` | (1) `pageid < 0` returns `DISK_INVALID` before lookup. (2) `volid < 0`, `volid > LOG_MAX_DBVOLID`, unmounted volumes, and `DB_TEMPORARY_VOLTYPE` volumes have `snap == NULL` and fall back to `disk_is_page_sector_reserved_uncached` (which validates `fileio_get_volume_descriptor`). (3) `SECTOR_FROM_PAGEID(INT_MAX) = 33554431` does not overflow, and `sectid >= nsect_total` fixes the pre-existing off-by-one (`>` vs `>=`) at `pageid == DISK_SECTS_NPAGES(nsect_total)`. (4) All 3 `DISK_INVALID` returns preserve `assert(!debug_crash)`. | Level 4 (`disk_manager.c:4694-4790`, `slotted_page.c:4976-5145`; `SectorCacheMatchesDiskAcrossReserveUndoDestroyAndCheck`) |
| Permanent temp-purpose volumes, HA, backup/restore, `copydb` | `addvoldb -p temp`, HA standby (`cub_applylogdb`, promotion), `backupdb`, `copydb`, `deletedb`, `emergency_patch` | (1) Permanent temp-purpose volumes keep `nsect_total == nsect_max` (`608`), sync both `disk_stab_unit_reserve` (`4088`) and immediate `disk_stab_unit_unreserve` (`5465`), and are reset by `disk_volume_boot` (`2595`) during `disk_manager_init` *before* `disk_stab_cache_load_all_volumes`. (2) No WAL record, on-disk header/bitmap, or replication format changes; HA standby boots via `boot_restart_server` and replays DDL/DML through `disk_manager`. (3) `deletedb` and `emergency_patch` leave `stab_snapshot == NULL` (uncached fallback). | Level 3 (`disk_manager.c:608, 756-760, 2590-2601, 5465`, `boot_sr.c:2422, 2484, 5542, 5820`, `server_support.c:1661-1785`) |
| Memory footprint | `DISK_CACHE::vols[]` and per-volume `DISK_STAB_SNAPSHOT` | `+256 KB` static pointer array in `DISK_CACHE`; `32 B + ceil(nsect_max / 64) * 8 B` per permanent volume (1 bit per 1 MB sector; max `4 MB` for a max-size 32 TB volume). | Level 3 (`disk_manager.c:167, 242-251, 2986`) |

---

## Minor / Non-Blocking Findings

The following items do not block correctness for valid runtime/database states (`blocking_count` excludes them), and are recommended as low-risk cleanups:

1. **`SYS-1` (Test failure-path UB & pool leak)**: [`unit_tests/oos/test_oos_server.cpp:1911-1971`](https://github.com/CUBRID/cubrid/blob/e4c3c1ccb708ed7684ab0ef68b93d5116a1155a1/unit_tests/oos/test_oos_server.cpp#L1911-L1971) — In `ConcurrentSectorReserveUnreserveAndOosReadsStayConsistent`, if any `ASSERT_EQ` inside the 15-iteration churn loop fails while running with `--gtest_break_on_failure=0`, early return unwinds `stop`, `reader_errors`, `done`, `live_ref`, `live_oid`, and `live_payload` while the two worker threads still reference them, and skips `destroy_worker_pool(pool)`. Guard stop/wait/pool destruction (and `live_rec`/`rec` frees) with `scope_exit` / `auto_freed_recdes_ptr`.
2. **`SYS-2` (Release-mode volume-header bounds defense)**: [`src/storage/disk_manager.c:2967-3042`](https://github.com/CUBRID/cubrid/blob/e4c3c1ccb708ed7684ab0ef68b93d5116a1155a1/src/storage/disk_manager.c#L2967-L3042), [`3117-3147`](https://github.com/CUBRID/cubrid/blob/e4c3c1ccb708ed7684ab0ef68b93d5116a1155a1/src/storage/disk_manager.c#L3117-L3147) — Unlike `disk_stab_cache_init_vol`, `disk_stab_cache_load_volume_with_header` checks `unit_idx == n_units` and header invariants only via debug `assert` (`disk_verify_volume_header`), and does not validate `nsect_max > 0` or `nsect_total <= nsect_max` at runtime in `-DNDEBUG`. On a corrupt on-disk volume header in Release, this could publish an undersized/uninitialized `units[]` array or allow OOB reads. Add runtime bounds checks (`nsect_max > 0`, `nsect_total >= 0 && nsect_total <= nsect_max`, `stab_first_page == DISK_VOLHEADER_PAGE + 1`, `unit_idx == n_units`) and invalidate the snapshot on out-of-range `store_unit`/`set_nsect_total`.
3. **`SYS-3` (Test failure-path sysop leak)**: [`unit_tests/oos/test_oos_identity_stamp.cpp:1606-1612`](https://github.com/CUBRID/cubrid/blob/e4c3c1ccb708ed7684ab0ef68b93d5116a1155a1/unit_tests/oos/test_oos_identity_stamp.cpp#L1606-L1612) — In `SectorCacheMatchesDiskAcrossReserveUndoDestroyAndCheck`, if `ASSERT_EQ (disk_reserve_sectors (...), NO_ERROR)` fails under `--gtest_break_on_failure=0`, `log_sysop_abort (thread_p)` at line 1612 is skipped; guard it with `scope_exit`.
4. **`REC-2` (Cache-line false sharing, unmeasured code-model observation)**: [`src/storage/disk_manager.c:162-170`](https://github.com/CUBRID/cubrid/blob/e4c3c1ccb708ed7684ab0ef68b93d5116a1155a1/src/storage/disk_manager.c#L162-L170) — `DISK_CACHE_VOLINFO` packs `purpose` (4 B), `nsect_free` (4 B), and `stab_snapshot` (8 B) into 16 B, placing 4 volumes per 64-byte cache line. Frequent `nsect_free` updates during sector reserve/unreserve invalidate the cache line read by hot `stab_snapshot.load(acquire)`. Moving `stab_snapshot` pointers to a separate array in `DISK_CACHE` avoids false sharing at zero memory cost.
5. **`REC-3` (Lifecycle defense-in-depth)**: [`src/storage/disk_manager.c:756-760`](https://github.com/CUBRID/cubrid/blob/e4c3c1ccb708ed7684ab0ef68b93d5116a1155a1/src/storage/disk_manager.c#L756-L760), [`864-878`](https://github.com/CUBRID/cubrid/blob/e4c3c1ccb708ed7684ab0ef68b93d5116a1155a1/src/storage/disk_manager.c#L864-L878), [`1426-1497`](https://github.com/CUBRID/cubrid/blob/e4c3c1ccb708ed7684ab0ef68b93d5116a1155a1/src/storage/disk_manager.c#L1426-L1497) — `disk_format` initializes `stab_snapshot` before `disk_set_link` / `fileio_reset_volume` and relies on `disk_add_volume`'s `log_sysop_abort` (`disk_rv_undo_format`) rather than invalidating in its own `error_code != NO_ERROR` path; moving `disk_stab_cache_init_vol` after those steps (or invalidating on error) and adding symmetric `disk_stab_cache_invalidate_vol` in `disk_rv_redo_format` (matching `disk_rv_redo_init_map`) makes both self-contained.
6. **`HA-1` (Stale header comment)**: [`src/storage/oos_file.hpp:238-239`](https://github.com/CUBRID/cubrid/blob/e4c3c1ccb708ed7684ab0ef68b93d5116a1155a1/src/storage/oos_file.hpp#L238-L239) — Header doc comment above `oos_read` / `oos_read_many` still mentions *"two fixes of cached volume pages"*, whereas `oos_file.cpp` and `page_buffer.c` were updated to describe the in-memory sector cache.

---

## Coverage and Verification

### Coverage Summary

| Subsystem / Scope | Owner(s) | Invariant / Check | Outcome |
|---|---|---|---|
| `src/storage/disk_manager.h`, `disk_manager.c` (memory/types/bounds) | Systems | C++17 compilation, `std::atomic` in `malloc`, bounds, OOM cleanup | Complete (`SYS-1..3` minor) |
| `src/storage/disk_manager.c` (concurrency/atomics/latches) | Concurrency | Acquire/release ordering, `PGBUF_LATCH_WRITE` + `CSECT_DISK_CHECK`, `stab_retired` | Complete (**`CONC-1`/`F-1` [P2]**) |
| `src/storage/disk_manager.c`, `boot_sr.c`, `log_recovery.c` | Recovery & Storage | All 10 `RVDK_*` callbacks, boot/utilities, `disk_check_volume`, footprint | Complete (**`REC-1`/`F-1` [P2]**; `REC-2,3` minor) |
| `oos_file.cpp`, `page_buffer.c`, HA & all callers | HA & Caller-Boundary | HA standby/failover/`restoredb`/`copydb`, complete caller audit | Complete (`HA-1` minor) |
| Shared Challenge #1 (cache sync across all mutations & volume lifecycle) | Concurrency + Recovery & Storage (independent) | Both reviewers independently found `CONC-1`/`REC-1`; coordinator confirmed at Level 5 | **Confirmed `F-1` [P2]** |
| `unit_tests/oos/*.cpp` | Systems + Coordinator | `unit_tests/oos/AGENTS.md` compliance + `debug_gcc` CTest execution | Complete (13/13 PASS) |
| Linked TC PRs (`#4830`, `#5560`) | Coordinator | `cubrid-tc-rules-check` + rulebook inspection | Complete (0 changed TC files, PASS) |

### Checks Executed in This Review

1. **Formatting (`.github/workflows/codestyle.sh`)**:
   - GNU `indent` 2.2.11 + `astyle` 3.1 across all 8 modified files -> exit `0`, zero formatting diff.
2. **Static Analysis (`cubrid-static-check`)**:
   - Command: `cubrid-static-check --compile-db build_preset_debug_gcc/compile_commands.json 1232b013953eefdba0fafe2610ded23443a572a2 e4c3c1ccb708ed7684ab0ef68b93d5116a1155a1`
   - Result (exit `1` due to complexity/tidy annotations):
     - `cppcheck` (high-signal rules): `0` new
     - `clang-tidy` (`bugprone-*`): `1` new (`src/storage/disk_manager.c:3085` `bugprone-too-small-loop-variable` on `VOLID volid` vs `int nvols_perm` — eliminated automatically when switching `disk_stab_cache_load_all_volumes` to `fileio_map_mounted` for `F-1`)
     - Duplicated code (PMD CPD, 100+ tokens): `0` new
     - Function complexity (lizard): `2` flagged (`disk_check_volume` CCN `19 -> 37`, `+90` lines; `disk_cache_final` CCN `2 -> 7`, `+29` lines)
3. **`debug_gcc` Build & OOS/`pgbuf` CTest**:
   - Build note: Full `configure-build-and-install` fails on pre-existing `develop` base mismatch in `unit_tests/oos/test_oos_vacuum_server.cpp` and `test_oos_real_vacuum_server.cpp` (`heap_alloc_new_pages` too few arguments, unrelated to PR #9030). All other targets (`libcubrid`, `libcubridsa`, `libcubridcs`, `cub_server`, `cub_admin`, `csql`, and the remaining OOS test targets) compiled cleanly and installed to a scratch `CUBRID` prefix.
   - CTest command:
     ```bash
     ctest --test-dir "$CUBRID_BUILD_DIR" --no-tests=error --output-on-failure \
       -R "^(oos_setup_db|oos_cleanup_db|oos_setup_server_crash_db|oos_cleanup_server_crash_db|test_oos_identity_stamp|test_oos_server|test_oos_server_crash_recovery|test_oos_remove_file|test_oos_remove_file_server|test_oos|test_oos_delete|test_oos_delete_server|test_pgbuf_conditional_latch_server)$"
     ```
   - Observed result: Exit `0`, **13/13 tests passed** (`100% tests passed, 0 tests failed out of 13`, `16.58 sec`).
4. **Linked Testcase PR Rulebook Check (`cubrid-tc-rules-check`)**:
   - `CUBRID/cubrid-testcases#4830` (`tc/pr-9030` `813ed6e2fa` vs `origin/develop` `bbf7e68f84`, `0` changed files):
     ```text
     cubrid-tc-rules-check origin/tc/pr-9030 (813ed6e2fa) vs origin/develop (merge-base bbf7e68f84)
     PASS: 0 error(s), 0 warning(s), 0 waived, 0 TC file(s) checked, 0 skipped
     Format only: label truth, the bug path, placement, and known wrong results need a reviewer.
     ```
   - `CUBRID/cubrid-testcases-private-ex#5560` (`tc/pr-9030` `4f4012a395` vs `origin/develop` `ec88118bf4`, `0` changed files):
     ```text
     cubrid-tc-rules-check origin/tc/pr-9030 (4f4012a395) vs origin/develop (merge-base ec88118bf4)
     sql/rules/writing-rules.md [warning] rule=cubrid-tc-rules-check#rulebook-sync rulebook-missing: the base has no sql/rules/writing-rules.md; this checker follows that rulebook
     PASS: 0 error(s), 1 warning(s), 0 waived, 0 TC file(s) checked, 0 skipped
     Format only: label truth, the bug path, placement, and known wrong results need a reviewer.
     ```
5. **Checks Not Executed in This Review (Coverage Limits)**:
   - `release_gcc` (`-Werror`, `-DNDEBUG`) compilation and runtime benchmark replay (already documented in the PR's `cbrd-28187/report.md`, not re-executed by the reviewer).
   - Live multi-node HA cluster execution (standby boot, `cub_applylogdb`, promotion).

---

## Cleared Risks and Pre-Existing Notes

- **Cleared hypotheses**:
  1. **C++17 / C compatibility**: `disk_manager.c` compiles only as C++17 (`cubrid` `SERVER_MODE`, `sa` `SA_MODE`), never in `cs` or as C.
  2. **`std::atomic` inside `malloc` / `free_and_init`**: `placement_new`-constructed, 8-byte aligned inside `max_align_t` allocations, trivially destructible, and never zeroed/copied via `memset`/`memcpy`.
  3. **`VOLID` loop in `disk_stab_cache_load_all_volumes` overflow**: `nvols_perm <= LOG_MAX_DBVOLID (32766) < SHRT_MAX (32767)` (still must switch to `fileio_map_mounted` for `F-1`).
  4. **Bit-ordering equivalence**: `bit64_is_set(unit, sectid % 64)` (`1ULL << off`) matches `disk_stab_cursor_is_bit_set` and `bit64_set_trailing_bits(0, rem)`.
  5. **Permanent volume with `DB_TEMPORARY_DATA_PURPOSE` (`addvoldb -p temp`)**: Synchronized on `disk_format`, `disk_stab_unit_reserve`, immediate `disk_stab_unit_unreserve`, and reboot reset via `disk_volume_boot` prior to `disk_stab_cache_load_all_volumes` (`fileio_reset_volume` only updates LSAs).
- **Pre-existing unrelated defects observed (not attributed to PR #9030)**:
  - `src/storage/heap_file.c:6069, 6072` (`heap_hfid_isvalid` under `#if defined(CUBRID_DEBUG)`) omits `thread_p` in `disk_is_page_sector_reserved(...)`.
  - `unit_tests/oos/test_oos_vacuum_server.cpp` and `test_oos_real_vacuum_server.cpp` fail to compile on `develop` due to `heap_alloc_new_pages` signature drift.

---

## Budget Accounting

- **Mode**: Bounded (default; no explicit user ceiling).
- **Hard-Cap Enforcement**: None (`none`; prompt-scoped finite assignments and coordinator reservation).
- **Agents Launched**: 4 read-only `research` subagents (`Systems`, `Concurrency`, `Recovery & Storage`, `HA & Caller-Boundary`) + 1 coordinator, `0` retries.
- **Model Diversity**: All 4 subagents used `inherit` (Gemini 4 Neon High); reduced vendor diversity disclosed.
- **Usage Telemetry**: Per-agent token/credit usage unavailable from harness (`unknown`); scope and target completion achieved within 1 round without retries.
