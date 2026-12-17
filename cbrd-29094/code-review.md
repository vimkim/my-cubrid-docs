# Code review: CUBRID/cubrid#9305 (CBRD-29094), attempt 1

The goal is a self-review gate for [CUBRID/cubrid#9305](https://github.com/CUBRID/cubrid/pull/9305), "[CBRD-29094] Catch allocation failures in file tracker and backup paths", at the pinned head. The review checks that the new allocation-error helpers and the three call paths turn allocation failures into error codes, release latches, and leave the server and later backups consistent.

**Result.** The review found no defect that the change introduces, and no `P0`/`P1`/`P2` issue remains. The change does what the PR claims:
- The file tracker walk unfixes every latched page on the new error returns.
- `fileio_start_backup_thread` returns `ER_OUT_OF_VIRTUAL_MEMORY` before any reader starts, and its caller already cleans up after an error.
- The restore map insert either completes or leaves the map unchanged.

Seven non-blocking items remain (`minor_findings`). The most relevant one is an old defect that the new clean error return now reaches: `logpb_backup` silently ignores an error from the TDE keys-file copy, even after it wrote that file's header into the backup stream (M1).

## Verdict and follow-up

| Field | Value |
|---|---|
| Verdict | `no-confirmed-findings` |
| Confirmed findings | P0 0, P1 0, P2 0, P3 0 (none reproduced as a defect of this change) |
| `blocking_count` | 0 |
| Follow-up review required | **no**. No material unverified risk is attributable to this change. M1 is an older defect that needs a coincident out-of-memory failure, and it is tracked as a separate follow-up issue (see below). It is not a merge blocker. |
| Linked TC PRs | Both have 0 changed files. `cubrid-tc-rules-check` passes on both. |

## Pinned scope

| Item | Value |
|---|---|
| Repository | CUBRID/cubrid, PR #9305 (author `vimkim`, draft, base `develop`) |
| Base (PR `baseRefOid`) | `dd8965df30b1c7d60528878510e04172bbb462bd` |
| Merge base | `dd8965df30b1c7d60528878510e04172bbb462bd` |
| Head | `bace2190b64c812226f913d4478b1c5ca166f646` |
| Comparison | `git diff dd8965df30b1c7d60528878510e04172bbb462bd bace2190b64c812226f913d4478b1c5ca166f646` |
| Patch | 14 files, +660/-23, sha256 `f9421f6b0229dc2da9fe6ad403a74c652abb28ea7e7cd6f3c1279aa9adfd4e66` |
| Source | clean review checkout at head (`cubrid-role=review`); the implementation checkout is at the same head and clean (compile probes only) |
| Snapshot | 2026-12-17 KST |

Changed paths: `src/base/alloc_error.hpp` (new), `src/base/fault_injection.{c,h}`, `src/storage/file_io_backup.c`, `src/storage/file_manager.c`, `{cs,cubrid,sa,unit_tests}/CMakeLists.txt`, `unit_tests/alloc_error/{CMakeLists.txt,test_alloc_error.cpp,test_main.cpp}` (new), `src/AGENTS.md`, `unit_tests/AGENTS.md`. There are no renames, deletions, submodule changes or binary files.

## What changed and what keeps it safe

| Affected behavior | Safety fact | Owner | Evidence (level) |
|---|---|---|---|
| `cubmem::new_nothrow<T>` in SERVER/SA/CS/ASan | In SERVER_MODE, `memory_wrapper.cpp` replaces the global nothrow `operator new`, and it returns NULL. Placement `operator delete(void*, nothrow_t)` and `delete` both go to `cub_free`. If T's constructor throws, the matching placement delete runs: no leak and no double free. Including the header after `memory_wrapper.hpp` is a hard compile error, never a silent miscompile. | systems | ASan/LSan unit test, include-order probe (4) |
| `cubmem::catch_alloc_error` | It catches `bad_block_alloc` before `std::bad_alloc`, catches `std::length_error`, and lets other exceptions through. `__builtin_FILE/LINE` default arguments report the caller's location. ER -3 uses `%1$zu`, and `er_set` reads `size_t`, so the widths match. | systems | unit test -O0/-O2/ASan (4); `error_manager.c:3110-3125,3331` (2) |
| Reader-task construction | The lambda captures one pointer. With the real `thread_task.hpp` and libstdc++ 11 it makes exactly one allocation, the task itself. The old `std::bind` made a second, throwing allocation inside `std::function`. | systems, backup | `task_alloc_probe.txt`, `probe_alloc.out` (4) |
| `fileio_start_backup_thread` early error | Every OOM return comes before any push, so no reader exists and `thread_info->mtx` is never locked. The only caller, `fileio_backup_volume`, jumps to `error:`, and `logpb_backup` `error:` releases everything: it aborts the partial backup, destroys the pool, restores the checkpoint trigger, ends the page copy, and clears `backup_in_progress`. Reader tasks run only in Step 7, outside LOG_CS (`num_threads = 1` before `LOG_CS_ENTER`, `log_page_buffer.c:8916-8920`). This function already returned ER_FAILED on interrupt or read error at base. | backup, systems (shared Q1) | source (3) |
| Partial-failure cleanup | `while (--i >= 0) delete read_tasks[i];` deletes exactly the slots that were built. `malloc` and `free_and_init` are both `cub_alloc`/`cub_free`. A task that was never pushed is equivalent to a retired one. | backup, systems | source (3) |
| `fileio_restore_volume` insert | In C++17 the right side of `=` is evaluated first, and `operator[]` gives the strong guarantee, so a failed insert leaves the map unchanged. The `goto error` matches the existing `disk_set_link` and mount failure exits in the same block. | backup, systems | library probe (4), source (3) |
| File tracker walk | The new returns are at `file_manager.c:11851`, `12033` and `12052`. Each unfixes the item's own `page_fhead` exactly once. `file_tracker_map` `exit:` unfixes the tracker pages (10798-10807). The walk takes no mutex, critical section, lock or sysop. `xfile_tracker_clean_invalid_file` returns before it reads `invalid_files`, so nothing is deleted after an error. Latch order is unchanged. | filetracker | source (3) |
| Release builds | `FI_TEST` becomes `(NO_ERROR)`. Both changed `.c` files compile in SERVER/SA with the release-preset flags and `-DNDEBUG -Werror`. FI lookup is a linear scan, so array order does not matter. | systems | `tu_compile.txt` (4) |
| HA | No log record, protocol, on-disk format or replication change. These are local error exits of backupdb (Step 7) and restoredb (SA). | backup | source (3), N/A |

## Checks run

| Check | Revision / config | Result | Artifact |
|---|---|---|---|
| Coordinator standalone build and run of `unit_tests/alloc_error` (g++ 11.5, `-std=c++17 -Wall -Werror -DSERVER_MODE`) at `-O0 -g` and `-O2 -DNDEBUG` | head `bace2190b6` | **pass**, 41 assertions in 12 test cases, both modes, exit 0 | `coordinator/unit/run_O0g.txt`, `run_O2DNDEBUG.txt` |
| Systems reviewer: the same test with release warning flags, and under ASan/LSan | head | pass, exit 0; a UBSan link failed because the host lacks `libubsan.so` (environment, not a defect) | `reviewer-systems/evidence/unit_test_build_run.txt`, `unit_test_asan.txt` |
| Translation-unit compile of `file_io_backup.c` and `file_manager.c` in SERVER/SA, debug/release flags, from `compile_commands.json` | head | pass, exit 0 | `reviewer-systems/evidence/tu_compile.txt` |
| Include-order probe (`alloc_error.hpp` after `memory_wrapper.hpp`) | head | hard compile error, as documented; the correct order compiles | `reviewer-systems/evidence/macro_order.txt` |
| `std::function` allocation probe with the real `thread_task.hpp` | g++ 11.5 / 14.2 | 1 allocation (task only); old `std::bind` made 1 extra | `task_alloc_probe.txt`, `reviewer-backup/evidence/probe_alloc.out` |
| `cubrid-tc-rules-check --repo <cubrid-testcases> --pr 9305 --base origin/develop --fetch` | `origin/tc/pr-9305` `32a55be98c` | PASS, 0 TC files, exit 0 | `tc/rules-check-cubrid-testcases.txt` |
| `cubrid-tc-rules-check --repo <cubrid-testcases-private-ex> --pr 9305 --base origin/develop --fetch` | `origin/tc/pr-9305` `09a48b878a` | PASS, 0 TC files, exit 0 | `tc/rules-check-cubrid-testcases-private-ex.txt` |
| Runtime fault injection (FI 200005 with `cleanfiledb`, FI 100103 with `backupdb`) | not run | **not run** by the review; the results in the PR body are the author's | `my-cubrid-docs/cbrd-29094/fi-runtime-check.sh` |

Checker output (both repositories):

```text
cubrid-tc-rules-check origin/tc/pr-9305 (32a55be98c) vs origin/develop (merge-base b9936eb400)
PASS: 0 error(s), 0 warning(s), 0 waived, 0 TC file(s) checked, 0 skipped
Format only: label truth, the bug path, placement, and known wrong results need a reviewer.
exit=0
cubrid-tc-rules-check origin/tc/pr-9305 (09a48b878a) vs origin/develop (merge-base a98de1d241)
PASS: 0 error(s), 0 warning(s), 0 waived, 0 TC file(s) checked, 0 skipped
Format only: label truth, the bug path, placement, and known wrong results need a reviewer.
exit=0
```

**TC judgment.** Neither TC PR ([cubrid-testcases#5170](https://github.com/CUBRID/cubrid-testcases/pull/5170), [cubrid-testcases-private-ex#5916](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/5916)) changes a file. There is therefore no label, Coverage line, answer file or placement to judge, and no rulebook breach. The new error paths can only be reached through debug-only fault injection (FI 200005 and 100103) or a real out-of-memory condition. The PR covers the helper with a Catch2 unit test, and it ships the runtime fault-injection procedure as a docs script. Whether a shell TC that uses these fault IDs is wanted is a reviewer preference. It is not a rulebook requirement, so it is not a finding. Per policy, both TC PRs stay open until the final merge handoff.

## Minor, non-blocking items (`minor_findings`)

None of these is a defect introduced by the change. They are ordered by relevance.

**M1. TDE keys-file backup error is ignored after its header is written.** This is an old defect that the change now makes reachable through OOM. It is source-only, evidence level 3, and two reviewers found it independently (BK-1 and SR-1).
- **Where:** `log_page_buffer.c:8893-8900` ignores any `fileio_backup_volume` error for `LOG_DBTDE_KEYS_VOLID` ("keys file can be omitted"). `fileio_backup_volume` has already buffered the keys FILE_START header (`file_io_backup.c:2274-2282`) before it calls `fileio_start_backup_thread` (2313).
- **What happens:** if task creation fails there, `backupdb` can still report success with a keys entry that has a header but no pages and no end marker. `restoredb` then probably fails with a read error on the next entry.
- **Before this PR:** the same outcome already followed a read error or an interrupt during the keys copy. An OOM at this point was a NULL push and a server crash.
- **Fault injection:** with FI 100103, the keys copy fails first and is ignored; the backup then fails at VOLINFO. So the PR's own runtime test does not show the ignored case.
- **Fix direction, outside this PR:** ignore a keys-copy error only when the keys file is missing or cannot be opened, or allocate the tasks before the header is written.
- **Decisive check:** debug server, keys in-band, `-t 3`. In gdb, `break fileio_start_backup_thread if session_p->dbfile.volid == -6` and `return -3`. `backupdb` should report success, and `restoredb` should then fail.
- **Recommendation:** file a separate CBRD issue, for example under Epic CBRD-29093.

**M2. The default `cleanfiledb` dump mode drops the new error.** Old behavior, evidence level 2. `network_interface_sr.cpp:14959` discards the result of `xfile_tracker_dump_file_list`, and the base does the same. `util_cs.c:5873` casts `file_dump_file_list` to `(void)`. On OOM the user gets a truncated list and exit 0. The latch is still released and nothing is deleted. The `-c` clean path reports the error correctly.

**M3. Allocations still unhandled inside the latched walk, outside the stated scope.** `file_is_valid_heap_file` → `heap_get_class_record` can allocate a scan-cache area for a `REC_RELOCATION` or `REC_BIGONE` class record: a `new single_block_allocator`, then a `db_private_alloc` that is only checked with `assert`. In SERVER_MODE a NULL is dereferenced; in SA_MODE the allocation throws through the latched walk. Track this under Epic CBRD-29093.

**M4. `push_task` can still throw.** `thread_worker_pool_impl.hpp:1134/1145/1165` (`std::deque::push_back`) can throw after some readers have been pushed, and readers then wait for the writer. The PR explicitly defers this to CBRD-29121. The new comment "A failure here leaves no reader started" is accurate only for task creation; consider wording it that way.

**M5. Inconsistent error location in `new_nothrow`.** It reports `ARG_FILE_LINE`, the header's location (`alloc_error.hpp:152`), while `catch_alloc_error` reports the caller's. Use the same `CUBMEM_CALLER_FILE/LINE` default-argument technique so error logs point at the caller. This is a nit.

**M6. PR body wording about LOG_CS.** The AS-IS bullet says `backupdb` creates reader tasks "LOG_CS 를 쥔 채" (while holding LOG_CS). Reader tasks run only in Step 7, after `LOG_CS_EXIT` (`log_page_buffer.c:8569`). In the LOG_CS section `num_threads` is forced to 1 (8916). What is held is `backup_in_progress`, the checkpoint block and the page-copy mark. Correct the sentence.

**M7. Fault-injection coverage gap.** `fi_handler_fail` never resets, so FI 200005 always fails at the first `add_oid`. The `invalid_files->emplace` error branch (`file_manager.c:12043-12054`) is therefore unreachable with the existing injection. It is a textual copy of the `add_oid` branch, so the risk is low. The restore insert failure path is not exercised at runtime either, as the PR body states.

## Unverified risks and dropped candidates

| ID | Status | Disposition |
|---|---|---|
| BK-1 / SR-1 | duplicate root cause, source level 3 | Merged into M1. Old defect, not attributed to the change. Non-blocking because it needs a coincident OOM in a window of a few small allocations, and the same outcome already follows other errors there. Follow-up is a separate issue. |
| FT-1 | source level 2, base behavior identical | M2 |
| FT-2 | source level 2, outside the claimed scope | M3 |
| SR-2 | source level 2, deferred by the PR | M4 |
| BK-2 | wording | M6 |
| Systems nit | source | M5 |

Rejected hypotheses, with evidence in the reviewer reports:
- Silent miscompile caused by include order.
- An `operator new` override that ignores nothrow.
- Allocator mismatch: `new_nothrow` against `retire`/`delete`, or `malloc` against `free_and_init`.
- `std::function` allocating inside the task constructor.
- `size_t` vararg width mismatch.
- Release `-Werror` failure from the fault-injection helper or the `assert` in the lambda.
- Fault-injection array ordering.
- Readers waiting forever for a writer that never runs.
- Pool starvation.
- Dependence on the loop index or the push order.
- Restore map left half-inserted.
- Double unfix, or a leaked latch on the new file tracker returns.
- A partial `invalid_files` causing deletion.
- A latch-order change or deadlock with create/destroy.
- SA_MODE divergence.
- A missed STL mutation in `file_manager.c`.

Dropped counts by reviewer: systems 0 dropped, 1 P3 candidate and 1 residual; filetracker 0 dropped, 2 P3 candidates and 1 observation that is out of scope; backup 0 dropped, 2 P3 candidates.

Pre-existing defect noted by the filetracker reviewer, not attributed to the change: `file_is_valid_heap_file` treats any non-`S_SUCCESS`, including a transient `S_ERROR`, as "class invalid" (`file_manager.c:11705-11708`). That could let `cleanfiledb -c` delete files after a transient latch failure. The PR does not make this worse. Consider a separate issue after its reachability is checked.

## Coverage

See [code-review-coverage.md](code-review-coverage.md). Every changed path has an owner, and every assignment completed.

**Shared challenge Q1:** "After `fileio_start_backup_thread` returns `ER_OUT_OF_VIRTUAL_MEMORY`, is every caller clean and are later backups consistent?" The systems reviewer (opus) and the backup reviewer (opus) answered it independently. Both concluded it is clean, and both found the same keys-file exception (M1). The two seats ran on the same model, so model diversity for that question is reduced. The pstack pool is opus and sonnet, and the sonnet seat covered the file tracker.

Coverage limits:
- No runtime fault-injection replay by the review.
- The restore OOM path was not executed.
- MSVC/Windows was not compiled: `CUBMEM_CALLER_*` falls back to the header location there.
- No UBSan run (host library missing).
- No concurrent DDL interleaving during `cleanfiledb` was exercised. This is pre-existing behavior and unchanged.

## Budget

| Item | Value |
|---|---|
| Mode | Bounded (no absolute user budget). No hard cap was enforced; targets were given in prompts only. |
| Agents | 3 reviewers, no retries or continuations: systems (opus, 10.2 min wall, 151k tokens), filetracker (sonnet, 9.7 min, 187k tokens), backup (opus, 5.6 min, 135k tokens), plus the coordinator. Wall times and token counts are the harness-reported subagent totals. Some reviewers estimated their own durations, and those estimates differ from the measured ones. |
| Targets | 40, 35 and 40 minutes. All finished within target. |
| Coordinator usage | Unmeasured. |
| Remaining envelope | Not needed. No follow-up allocation is requested. |

## Artifacts

Artifact paths in the tables above are relative to the local review run directory and are not published; the decisive results are quoted in this report. The run directory holds `manifest.md`, `coverage.md`, `reviewer-*/report.md` (each saved verbatim from the subagent's final text) and `reviewer-*/evidence/`. Path: `/home/vimkim/.local/state/cubrid-pr-flow/runs/pr-9305-bace2190b6-review/`.
