# Code Review Report — CUBRID/cubrid#9515 (CBRD-29145)

## Review Goal & Headline Result

- **Repository:** `CUBRID/cubrid`
- **Pull Request:** [CUBRID/cubrid#9515](https://github.com/CUBRID/cubrid/pull/9515) — `[CBRD-29145] Keep the files of a class whose record cleanfiledb cannot read or that another transaction is dropping or creating`
- **Author:** `InChiJun`
- **Reviewed Snapshot (`2026-12-28` KST):**
  - **Base / Merge-base SHA:** `2d59fee350e64b0923450329070bdbd8b666161d`
  - **Head SHA:** `24dee3a647a4dd14ce2e519cd74c1db6ea9e54c9`
  - **Comparison:** `git diff 2d59fee350e64b0923450329070bdbd8b666161d 24dee3a647a4dd14ce2e519cd74c1db6ea9e54c9`
  - **Changed Files (3 files, +204 / -41):**
    - [`src/base/fault_injection.c`](https://github.com/CUBRID/cubrid/blob/24dee3a647a4dd14ce2e519cd74c1db6ea9e54c9/src/base/fault_injection.c) (+1/-0)
    - [`src/base/fault_injection.h`](https://github.com/CUBRID/cubrid/blob/24dee3a647a4dd14ce2e519cd74c1db6ea9e54c9/src/base/fault_injection.h) (+1/-0)
    - [`src/storage/file_manager.c`](https://github.com/CUBRID/cubrid/blob/24dee3a647a4dd14ce2e519cd74c1db6ea9e54c9/src/storage/file_manager.c) (+202/-41)

### Verdict and Follow-up

- **Verdict:** `no-confirmed-findings` (zero confirmed `P0`/`P1`/`P2` blocking defects introduced by this PR; three non-blocking `P3` minor improvements noted)
- **Follow-up review required:** `no` — all planned specialist domains (Systems, Concurrency, Storage & Recovery; HA marked N/A) completed, independent adversarial checks agreed with zero live-file deletion or deadlock risks introduced, debug runtime probes passed across `HEAP`, `BTREE`, and `OOS` files in `CS_MODE` and `SA_MODE`, and all modified translation units compiled cleanly under release (`-Werror -DNDEBUG`).

---

## Confirmed Findings

None (`P0`: 0, `P1`: 0, `P2`: 0, `P3`: 0 confirmed defects requiring changes before merge).

### Non-blocking `P3` Minor Improvements

1. **`P3` — Stale `er_errid()` leak in `file_header_dump_descriptor()` for `FILE_BTREE` ([`src/storage/file_manager.c#L1497-L1504`](https://github.com/CUBRID/cubrid/blob/24dee3a647a4dd14ce2e519cd74c1db6ea9e54c9/src/storage/file_manager.c#L1497-L1504))**
   - In `file_tracker_item_dump_file()` (`invalid_only == true`), when an absent/unreadable `FILE_BTREE` is dumped, `file_header_dump_descriptor()` calls `heap_get_indexinfo_of_btid()` ([`src/storage/heap_file.c#L19944-L20046`](https://github.com/CUBRID/cubrid/blob/24dee3a647a4dd14ce2e519cd74c1db6ea9e54c9/src/storage/heap_file.c#L19944-L20046)), which leaves `er_errid() == ER_HEAP_UNKNOWN_OBJECT` set on failure without calling `er_clear()` (unlike `file_print_name_of_class()` at [`src/storage/file_manager.c#L3128-L3130`](https://github.com/CUBRID/cubrid/blob/24dee3a647a4dd14ce2e519cd74c1db6ea9e54c9/src/storage/file_manager.c#L3128-L3130)).
   - Because `cleanfiledb` default listing now uses `er_errid()` in `file_check_owner_class()` ([`file_manager.c#L11759`](https://github.com/CUBRID/cubrid/blob/24dee3a647a4dd14ce2e519cd74c1db6ea9e54c9/src/storage/file_manager.c#L11759)) and `file_check_owner_class_locked()` ([`file_manager.c#L11794`](https://github.com/CUBRID/cubrid/blob/24dee3a647a4dd14ce2e519cd74c1db6ea9e54c9/src/storage/file_manager.c#L11794)), if an orphaned `FILE_BTREE` already exists in the tracker and a later live class hits a failure path that preserves `er_errid()` (specifically `ER_LK_PAGE_TIMEOUT` at [`heap_file.c#L37450`](https://github.com/CUBRID/cubrid/blob/24dee3a647a4dd14ce2e519cd74c1db6ea9e54c9/src/storage/heap_file.c#L37450) or debug-only `FI_TEST_FILE_MANAGER_OWNER_CLASS_READ_FAIL`), `file_check_owner_class_locked()` enters the conditional-lock branch and, if that class is also locked by another session, returns `FILE_OWNER_CLASS_SKIP` instead of printing `"Owner class check failed"`.
   - **Impact:** Affects `cleanfiledb` read-only listing output only (never affects `cleanfiledb -c` deletion safety, because `file_tracker_item_collect_invalid_file()` never calls `file_header_dump_descriptor()`).
   - **Suggested fix:** Add `else { er_clear (); }` in `file_header_dump_descriptor()` (`FILE_BTREE` branch), and clear any non-`ER_INTERRUPTED` error before `heap_get_class_record()` in `file_check_owner_class()`.

2. **`P3` — Uninitialized `RECDES recdes;` in `file_check_owner_class()` ([`src/storage/file_manager.c#L11718`](https://github.com/CUBRID/cubrid/blob/24dee3a647a4dd14ce2e519cd74c1db6ea9e54c9/src/storage/file_manager.c#L11718))**
   - `file_check_owner_class()` passes uninitialized `RECDES recdes;` to `heap_get_class_record(..., PEEK)`. `heap_init_get_context()` ([`src/storage/heap_file.c#L37543`](https://github.com/CUBRID/cubrid/blob/24dee3a647a4dd14ce2e519cd74c1db6ea9e54c9/src/storage/heap_file.c#L37543)) unconditionally reads `recdes->data != NULL` to compute `context->keep_recdes_buffer` (inherited from removed `file_is_valid_heap_file()`).
   - Runtime misbehavior on the `PEEK` path was disproved (`spage_get_record(..., PEEK)`, `REC_RELOCATION`, `REC_BIGONE`, and `heap_oos_expansion_doesnt_fit` all ignore/overwrite it under `PEEK`), so this is formal C++17 UB (MSan/Valgrind warning) rather than a runtime bug.
   - **Suggested fix:** Initialize `RECDES recdes = RECDES_INITIALIZER;`.

3. **`P3` — `file_tracker_item_dump_file()` keeps `page_fhead` fixed during `file_check_owner_class_locked()` ([`src/storage/file_manager.c#L11867-L11976`](https://github.com/CUBRID/cubrid/blob/24dee3a647a4dd14ce2e519cd74c1db6ea9e54c9/src/storage/file_manager.c#L11867-L11976))**
   - `file_tracker_item_collect_invalid_file()` explicitly unfixes `page_fhead` before calling `file_check_owner_class_locked()` ([`file_manager.c#L12119-L12122`](https://github.com/CUBRID/cubrid/blob/24dee3a647a4dd14ce2e519cd74c1db6ea9e54c9/src/storage/file_manager.c#L12119-L12122)), whereas `file_tracker_item_dump_file()` keeps `page_fhead` `PGBUF_LATCH_READ`-fixed across `file_check_owner_class_locked()`.
   - Does not introduce a new deadlock cycle (`rootclass_hfid` has `NULL_OID` and returns early at [`file_manager.c#L11722`](https://github.com/CUBRID/cubrid/blob/24dee3a647a4dd14ce2e519cd74c1db6ea9e54c9/src/storage/file_manager.c#L11722), and `LK_COND_LOCK` uses `LK_FORCE_ZERO_WAIT`), so it only extends the `page_fhead` read-latch window during listing.

---

## Safety Facts & Effects Outside the Diff

| Behavior / Effect | Safety Fact & Source Proof | Evidence Level | Tested Conditions & Remaining Uncertainty |
|---|---|---|---|
| Four-state classification (`EXISTS`, `ABSENT`, `UNKNOWN`, `SKIP`) | `FILE_OWNER_CLASS_ABSENT` requires `scan == S_DOESNT_EXIST && er_errid() == ER_HEAP_UNKNOWN_OBJECT` ([`file_manager.c#L11743-L11749`](https://github.com/CUBRID/cubrid/blob/24dee3a647a4dd14ce2e519cd74c1db6ea9e54c9/src/storage/file_manager.c#L11743-L11749)). Every `S_DOESNT_EXIST` return from `heap_get_class_record()` (`is_heap_scan == false`, `old_chn == NULL_CHN`) overwrites `er_errid()` with `ER_HEAP_UNKNOWN_OBJECT` or `ER_HEAP_NODATA_NEWADDRESS` unless `ER_INTERRUPTED` is set ([`error_manager.c#L1554-L1687`](https://github.com/CUBRID/cubrid/blob/24dee3a647a4dd14ce2e519cd74c1db6ea9e54c9/src/base/error_manager.c#L1554-L1687)), so I/O/OOM/latch-timeout/interrupt errors never misclassify as `ABSENT`. | Level 5 (FI `200005` in CS & SA) + Level 3 source trace | Tested `FI_TEST_FILE_MANAGER_OWNER_CLASS_READ_FAIL` (`-2`); non-FI `ER_IO_READ`/`ER_PAGE_LATCH_ABORTED` verified by source trace (`S_ERROR` -> `UNKNOWN`). |
| Uncommitted `DROP TABLE` protection & `ROLLBACK` safety | `DROP TABLE` ([`schema_manager.c#L13978`](https://github.com/CUBRID/cubrid/blob/24dee3a647a4dd14ce2e519cd74c1db6ea9e54c9/src/object/schema_manager.c#L13978)) acquires `SCH_M_LOCK` on `class_oid` before deleting the root-heap record and holds it through `log_rollback()` ([`log_manager.c#L6044-L6059`](https://github.com/CUBRID/cubrid/blob/24dee3a647a4dd14ce2e519cd74c1db6ea9e54c9/src/transaction/log_manager.c#L6044-L6059)) and `log_tran_do_postpone()` ([`log_manager.c#L5897-L5944`](https://github.com/CUBRID/cubrid/blob/24dee3a647a4dd14ce2e519cd74c1db6ea9e54c9/src/transaction/log_manager.c#L5897-L5944)). `file_check_owner_class_locked()` probes `SCH_M_LOCK` with `LK_COND_LOCK` (`LK_FORCE_ZERO_WAIT` on both `oid_Root_class_oid` `IX_LOCK` and `class_oid_p`), skipping contended classes (`FILE_OWNER_CLASS_SKIP`, logging `ER_CANNOT_CHECK_FILE` `-1194`). | Level 5 (CS uncommitted `DROP` + `cleanfiledb -C -c` + `ROLLBACK`) | Verified with `t_drop` (`HEAP_REUSE_SLOTS`, 2x `BTREE`, `OOS`) + 1 orphan `FILE_HEAP`. |
| Uncommitted `CREATE TABLE` (`REC_ASSIGN_ADDRESS`) protection | Own transaction's `REC_ASSIGN_ADDRESS` sets `ER_HEAP_NODATA_NEWADDRESS` (`FILE_OWNER_CLASS_EXISTS`); another transaction's `REC_ASSIGN_ADDRESS` sets `ER_HEAP_UNKNOWN_OBJECT` with `S_ERROR` ([`heap_file.c#L8816-L8826`](https://github.com/CUBRID/cubrid/blob/24dee3a647a4dd14ce2e519cd74c1db6ea9e54c9/src/storage/heap_file.c#L8816-L8826)), cleared and re-checked under conditional `SCH_M_LOCK` ([`file_manager.c#L11794-L11804`](https://github.com/CUBRID/cubrid/blob/24dee3a647a4dd14ce2e519cd74c1db6ea9e54c9/src/storage/file_manager.c#L11794-L11804)), which the creator holds from `heap_get_insert_location_with_lock()` ([`heap_file.c#L31582`](https://github.com/CUBRID/cubrid/blob/24dee3a647a4dd14ce2e519cd74c1db6ea9e54c9/src/storage/heap_file.c#L31582)). | Level 3 (source path proof) | Not deterministically reproduced at runtime (creator inserts class record shortly after address assignment; failure path is fail-safe `UNKNOWN`/`SKIP`, never `ABSENT`). |
| Absent class lock retention (`keep_lock = true`) | Once `FILE_OWNER_CLASS_ABSENT` is confirmed under `SCH_M_LOCK`, `cleanfiledb -c` keeps `SCH_M_LOCK` until `db_shutdown()`, preventing `CREATE TABLE` from reusing that `class_oid` slot ([`heap_file.c#L31648`](https://github.com/CUBRID/cubrid/blob/24dee3a647a4dd14ce2e519cd74c1db6ea9e54c9/src/storage/heap_file.c#L31648)) before `file_delete_invalid_file()` runs. | Level 3 (source trace) | Early abort on `FILE_OWNER_CLASS_UNKNOWN` releases held locks via `db_shutdown()` -> `log_abort_local()` -> `lock_unlock_all()`. |
| All `FILE_TYPE` owner descriptors | All 16 `FILE_TYPE` enum values ([`file_manager.h#L39-L57`](https://github.com/CUBRID/cubrid/blob/24dee3a647a4dd14ce2e519cd74c1db6ea9e54c9/src/storage/file_manager.h#L39-L57)) audited; all 7 class-owned types (`FILE_HEAP`, `FILE_HEAP_REUSE_SLOTS`, `FILE_MULTIPAGE_OBJECT_HEAP`, `FILE_OOS`, `FILE_INTERNAL_LOB`, `FILE_BTREE`, `FILE_BTREE_OVERFLOW_KEY`) map to their exact `class_oid` descriptor fields. | Level 5 (`HEAP`, `HEAP_REUSE_SLOTS`, `BTREE`, `OOS`) + Level 3 | `FILE_MULTIPAGE_OBJECT_HEAP`, `FILE_INTERNAL_LOB`, `FILE_BTREE_OVERFLOW_KEY` verified by source inspection. |
| `SA_MODE` & `NDEBUG` release builds | `lock_object` returns `LK_GRANTED` and `lock_unlock_object` is a no-op in `SA_MODE` ([`lock_manager.c#L7595`](https://github.com/CUBRID/cubrid/blob/24dee3a647a4dd14ce2e519cd74c1db6ea9e54c9/src/transaction/lock_manager.c#L7595), [`#L9794`](https://github.com/CUBRID/cubrid/blob/24dee3a647a4dd14ce2e519cd74c1db6ea9e54c9/src/transaction/lock_manager.c#L9794)); `FI_TEST(...)` compiles to `(NO_ERROR)` under `-DNDEBUG` ([`fault_injection.h#L42`](https://github.com/CUBRID/cubrid/blob/24dee3a647a4dd14ce2e519cd74c1db6ea9e54c9/src/base/fault_injection.h#L42)). | Level 5 (`SA_MODE` probe) + Level 4 (`-Werror` release object build) | Full local release link hit unrelated `src/object/object_domain.c:3624`; CI `gha-ci: build (release)` passed. |

---

## Coverage & Verification

| Domain | Reviewer Model | Scope | Result |
|---|---|---|---|
| Systems | `Gemini Neon (High)` | `fault_injection.h/.c`, `file_manager.c` error/type/build variants + shared challenge | Complete (3 non-blocking P3 notes, 0 blocking defects) |
| Concurrency | `Gemini Neon (High)` | Conditional `SCH_M_LOCK`, `file_tracker_map` latches, DROP/CREATE/ROLLBACK + shared challenge | Complete (0 blocking defects; 2 pre-existing concurrency issues noted) |
| Storage & Recovery | `Gemini Hydrogen (High)` | All 16 `FILE_TYPE`s, `heap_get_class_record` states, `file_delete_invalid_file`, 2PL undo/recovery | Complete (0 blocking defects; zero WAL/on-disk changes) |
| HA / Replication | N/A | Read-only class lookup + conditional lock + debug-only FI | Not Applicable (no WAL/replication/on-disk changes) |

### Checks Executed

- **Static analysis (`cubrid-static-check 2d59fee350e64b0923450329070bdbd8b666161d 24dee3a647a4dd14ce2e519cd74c1db6ea9e54c9`):** 0 new `cppcheck`, 0 new `clang-tidy`, 0 new `PMD CPD` clones; 1 `lizard` complexity flag on `file_tracker_item_dump_file` (CCN `17 -> 23`, length `108 -> 132`).
- **Debug build & install (`debug` preset):** exit `0`.
- **Release compile check (`RelWithDebInfo` with `-Wall -Werror -DNDEBUG -O2`):** full build hit unrelated pre-existing GCC 11 error in `src/object/object_domain.c:3624` (`-Werror=return-local-addr`); targeted compilation of all modified translation units (`src/base/fault_injection.c`, `src/storage/file_manager.c` in both `SERVER_MODE` and `SA_MODE`) exited `0`.
- **Runtime probes (debug build at `24dee3a647`, disposable DB `db29145`):**
  - Setup: table `t_drop` (20 rows, primary key `pk_t_drop`, secondary index `i_t_drop`, 20,000-byte incompressible random `bit varying` stored in `OOS` verified via `cleanfiledb -C -l`) + `DONT_REUSE_OID` orphan `FILE_HEAP`.
  - **FI `200005` (`CS_MODE`):** `cleanfiledb -C db29145` exited `0` marking `Owner class check failed (error -2)` on live `HEAP_REUSE_SLOTS`, `BTREE`, and `OOS` files; `cleanfiledb -C -c db29145` exited `1`, deleted `0` files, logged `cleanfiledb: cannot check class 0|193|2 of file 0|768 (type HEAP): error -2`. After `fault_injection_ids=0`, `cleanfiledb -C -c db29145` exited `0`, destroyed `Heap 1` (`Total 1`), and `t_drop` passed PK/index/`OOS` integrity queries (`count(*)=20`, `sum(val)=210`, `sum(bit_length(big))=3200000`).
  - **Uncommitted `DROP TABLE` + `ROLLBACK` (`CS_MODE`):** `cleanfiledb -C db29145` listed only the 1 orphan heap; `cleanfiledb -C -c db29145` exited `0`, destroyed only `Heap 1` (`Total 1`), logged `CODE = -1194` (`ER_CANNOT_CHECK_FILE`); after `rollback;`, `t_drop` remained intact (`20` rows, `heap 210 3200000`).
  - **`SA_MODE` + `checkdb`:** `cubrid cleanfiledb -S -c db29145` with `fault_injection_ids=200005` exited `1` (`0` files deleted); without FI exited `0`; `cubrid checkdb -S db29145` exited `0` before and after.

---

## Pre-Existing Issues & Unverified Risks (Outside PR #9515 Scope)

1. **`CBRD-29395` (`P1`, pre-existing):** `DONT_REUSE_OID` `FILE_HEAP` (`is_marked_deleted`) can be reassigned to a new class (`C_new != C_old`) by `file_tracker_reuse_heap()` ([`file_manager.c#L11009`](https://github.com/CUBRID/cubrid/blob/24dee3a647a4dd14ce2e519cd74c1db6ea9e54c9/src/storage/file_manager.c#L11009)) after `file_tracker_map` finishes and before `file_delete_invalid_file()` calls `file_destroy()`, bypassing the lock on `C_old` (already disclosed in PR #9515 Remarks and filed separately as `CBRD-29395`).
2. **`P2` (pre-existing):** AB-BA page-latch inversion between `file_tracker_map()` (holding `file_Tracker_vpid` while calling `heap_get_class_record()` -> `pgbuf_ordered_fix` on `rootclass_hfid`) and `heap_ovf_find_vfid(..., docreate=true)` on `rootclass_hfid` ([`heap_file.c#L7542-L7577`](https://github.com/CUBRID/cubrid/blob/24dee3a647a4dd14ce2e519cd74c1db6ea9e54c9/src/storage/heap_file.c#L7542-L7577), holding root heap header page `PGBUF_LATCH_WRITE` while calling `file_tracker_register()` -> `pgbuf_fix(file_Tracker_vpid)`). Present on base `2d59fee350`; PR #9515 makes `cleanfiledb -c` fail safely on `ER_PAGE_LATCH_ABORTED` instead of deleting files.
3. **Caller error propagation (`pre-existing`):** `sfile_tracker_dump_file_list()` ([`network_interface_sr.cpp#L15183`](https://github.com/CUBRID/cubrid/blob/24dee3a647a4dd14ce2e519cd74c1db6ea9e54c9/src/communication/network_interface_sr.cpp#L15183)) and `cleanfiledb()` ([`util_cs.c#L6251`](https://github.com/CUBRID/cubrid/blob/24dee3a647a4dd14ce2e519cd74c1db6ea9e54c9/src/executables/util_cs.c#L6251), [`#L6260`](https://github.com/CUBRID/cubrid/blob/24dee3a647a4dd14ce2e519cd74c1db6ea9e54c9/src/executables/util_cs.c#L6260)) ignore the return code of `xfile_tracker_dump_file_list()` / `file_dump_file_list()`, so early returns on `ER_INTERRUPTED` / `ER_LK_UNILATERALLY_ABORTED` exit `0` with a truncated listing.
4. **Other pre-existing items:** Uncaught `std::bad_alloc` from `std::unordered_set`/`std::unordered_map` in `file_manager.c` while holding `pgbuf_fix` latches; unfreed `index_name` in `file_header_dump_descriptor()` ([`file_manager.c#L1500`](https://github.com/CUBRID/cubrid/blob/24dee3a647a4dd14ce2e519cd74c1db6ea9e54c9/src/storage/file_manager.c#L1500)).
5. **Unverified at runtime:** Concurrent `CREATE TABLE` `REC_ASSIGN_ADDRESS` branch, orphaned `FILE_BTREE` + `file_header_dump_descriptor` stale-error interaction, and MSan/Valgrind check of `RECDES` (all verified at Evidence Level 3).

---

## Budget Accounting

- **Budget mode:** Bounded (default; no explicit ceiling supplied by user). **No hard spending cap was enforced by the harness**; overshoot is possible.
- **Agents launched:** 3 specialist `research` subagents (`Systems`, `Concurrency`, `Storage & Recovery`), 0 retries, 0 nested subagents.
- **Telemetry:** Per-agent token/quota attribution is unavailable in this harness (`unknown`).
