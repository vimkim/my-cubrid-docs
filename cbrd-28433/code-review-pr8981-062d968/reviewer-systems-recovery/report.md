# Review report — CUBRID/cubrid#8981, systems / recovery / storage seat

<!-- Seat A: model opus, effort xhigh. Claude Code in-process subagent; text saved verbatim by the coordinator. -->

**Verdict: the change is correct and safe. It introduces no defect and exposes none that was previously hidden.** I found no pre-existing defect in the function on any path into `exit:`. Every claim below cites the head SHA. I ran no build or probe, so all evidence is from reading the source (levels 2–3).

**Identity:** HEAD is `062d9689d33e087306d83a1caf3af9b94d14ee71` and `git status --short` is empty. The diff against `cc83b86d2a` is exactly the 2-line init at `src/transaction/locator_sr.c:15443-15444`. `gh-pr-info` reports PR #8981, OPEN, head `CBRD-28433-init-scan-watcher`, base `develop`.

### (a) Defects introduced or exposed by this PR
None.

### (b) Pre-existing defects in the same function
Nothing on any path into `exit:`. Two pre-existing robustness notes, both reachable only through a malformed request, P3, evidence 2:
- **B1.** A NULL `oid_list[i]` makes `locator_sr.c:15476-15478` jump to `exit:` with `NO_ERROR`. The remaining partitions are silently not redistributed, and the client then drops the promoted partitions. The server checks only `nr_oids >= 1` (`network_interface_sr.cpp:11885`), not that the OIDs are non-NULL. Real clients always send valid OIDs (`execute_schema.c:6251-6256`). For i=0 on base this was also an uninitialized-watcher read; head now handles it safely (see C1).
- **B2.** The SA path (`network_interface_cl.c:11481-11485`) does not check `no_oids >= 1` the way the CS and server paths do (`network_interface_cl.c:11443`, `network_interface_sr.cpp:11885`). The callers guarantee at least one (`execute_schema.c:7944-7948`), and on head `no_oids == 0` would be harmless anyway.

### (c) Cleared risks
- **C1. The fix covers every path that reached `exit:` before the first scan start** (evidence 3).
  - **Root cause:** `HEAP_SCANCACHE` has no constructor (`heap_file.h:153-195`; line 188 is the "todo - add constructor" comment). `locator_sr.c` is compiled as C++ in both the server and SA builds (`cubrid/CMakeLists.txt:473,685`, `sa/CMakeLists.txt:473,736`), so the stack `scan_cache` really is uninitialized.
  - **Paths now safe:** parent `heap_get_class_hfid` (15446), `heap_scancache_start_modify` (15453), `partition_load_pruning_context` (15462), NULL `oid_list[0]` (15476), first partition `heap_get_class_hfid` (15481), and `heap_scancache_start`'s early `return ret` (`heap_file.c:7119-7123`). The PR description does not list the NULL `oid_list[0]` path, but the fix covers it.
  - **Impact on base:** a debug build fails the magic assert (`page_buffer.c:14458`). A release build dereferences garbage in `CAST_PGPTR_TO_BFPTR` (`page_buffer.c:149-154`), or `pgbuf_get_holder` returns NULL and `holder->last_watcher` (14475) dereferences it. Either way the server crashes, and restart recovery rolls back the DDL. There is no WAL damage, because nothing is fixed or logged on these early paths.
- **C2. Safety fact (1) holds.** `heap_scancache_start_internal` re-initializes `page_watcher` on success (`heap_file.c:7161`) and on `exit_on_error` (7197). The early return at 7119-7123 leaves it untouched, and nothing in the function reads `page_watcher` before 7161.
- **C3. Safety fact (2) holds.** The inner scan loop ends only after `pgbuf_replace_watcher` (15534, 15564). That calls `pgbuf_remove_watcher`, which sets `pgptr`, `next` and `prev` to NULL (`page_buffer.c:14708-14710`). `heap_scancache_end` goes through `heap_scancache_quick_end`, which does not unfix when `cache_last_fix_page` is false (7530; the call at 15489 passes false). It asserts the watcher is clean (7566) and does not re-init it. So when iteration i≥1 fails early, `pgptr` is already NULL.
- **C4. No watcher at `exit:` holds a page this function does not own, and nothing is unfixed twice** (evidence 3).
  - **`pgbuf_ordered_fix` on failure:** it refuses a watcher whose `pgptr` is non-NULL (13217). On error it unfixes and clears the requested watcher (13954). Watchers it unfixed while reordering are cleared (13637) and re-attached only if the re-fix succeeds. So a watcher's `pgptr` is always either NULL or a page this thread holds.
  - **Scan-loop errors:** every error in the loop (15521, 15530, 15552, 15560, 15596, 15604, 15609, 15629) leaves `scan_cache.page_watcher` either owned (`exit:` unfixes it at 15656) or NULL (skipped).
  - **Cleanup order:** the unfix at 15656 runs before `heap_scancache_end` at 15664, so the clean-watcher assert holds.
  - **Calls that might touch `scan_cache.page_watcher`:** `heap_get_visible_version` touches it only when `cache_last_fix_page` is set (`heap_file.c:34220`, 34278), which is not the case here. `heap_vacuum_all_objects` uses only local watchers and unfixes them at its exit (32342-32353, 32428-32436). After it fails (15501), `scan_cache.page_watcher` is still clean from 7161.
- **C5. `parent_scan_cache` and `pcontext` cleanup is correct.** `parent_scan_cache` is started with `cache_last_fix_page` false, so inserts never leave a page in its watcher. `partition_load_pruning_context` cleans up after its own failure (`partition.c` `error_return`).
- **C6. No change to the success path.** The new init writes only `scan_cache.page_watcher`. The only read before 7161 overwrites every field is at 15654. It compiles cleanly in both debug and release macro forms (`page_buffer.h:133-143`, `152-160`), the same form as line 15442. In debug it costs one `snprintf`.
- **C7. Rows deleted but not yet vacuumed are not resurrected.** I checked this because the scan uses no snapshot (`heap_file.c:33769`). The insert with `UPDATE_INPLACE_OLD_MVCCID` keeps the original MVCC header, including the delete ID (`heap_file.c:28114`, 28146), so a deleted row stays deleted in its new place.

### (d) Unverified risks
None that bear on this PR. An optional live check is a fault injection that fails `heap_get_class_hfid` for the first partition, run on a debug build at base and at head: base should hit the assert at `page_buffer.c:14458` if the stack garbage is non-NULL; head should return the error cleanly.

### Challenge question
- **Can `exit:` see a watcher this function does not own, or a stale or uninitialized one?** No, not on head, through C1–C4.
- **Does the added init change the success path?** No (C6).

### Commands I ran
- `git rev-parse HEAD`, `git status --short`, `git diff <base> <head>`, `gh-pr-info`
- `sed -n` / `grep -n` over the following files, plus `git log -S mvcc_satisfies_dirty`:
  - `src/transaction/locator_sr.c`
  - `src/storage/heap_file.{c,h}`
  - `src/storage/page_buffer.{c,h}`
  - `src/communication/network_interface_{sr.cpp,cl.c}`
  - `src/query/execute_schema.c`
  - `src/query/partition.c`
  - `src/base/error_manager.h`
  - `{cubrid,sa}/CMakeLists.txt`

**Coverage:** complete for the assigned scope. **Budget:** about 18 minutes, within target.

Subagent usage reported by harness: 140,966 tokens, 49 tool uses, 398 s.
