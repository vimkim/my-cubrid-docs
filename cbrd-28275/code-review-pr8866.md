# Code review: CUBRID/cubrid#8866

This review covers [CUBRID/cubrid#8866](https://github.com/CUBRID/cubrid/pull/8866), "[CBRD-28275] Check OOS references and find unreferenced OOS chains in checkdb", by YeunjunLee. No companion testcase PR was in scope.

- Reviewed snapshot (2026-12-02, Asia/Seoul): base and merge base [`7249e2e4b4`](https://github.com/CUBRID/cubrid/commit/7249e2e4b4f41bb097d56529e5eadab95ef66cdd), head [`493b3fe976`](https://github.com/CUBRID/cubrid/commit/493b3fe9762c6fb56198a685937f8ec6ffae1e50). Comparison: `git diff 7249e2e4b4f41bb097d56529e5eadab95ef66cdd 493b3fe9762c6fb56198a685937f8ec6ffae1e50`. The diff has 10 files, +1015/-16, and patch SHA-256 `88dbd1d727b8a7afafe228394fdcc9a944c2184c1fdea0fbf2d1a368b1fec985`.
- Method: `cubrid-code-review`. Four specialist reviewers (systems, concurrency, storage/performance, recovery) worked independently; two shared questions each went to two reviewers on different models. The coordinator built a debug binary of the head, replayed the candidate defects with gdb, and ran the online and crash probes below. HA was not applicable: checkdb logs nothing, ships nothing and changes no format.
- Review goal: false positives and negatives of the new checks, page latching and MVCC visibility while scanning, memory on large databases, error handling.

## Verdict

**No confirmed findings attributable to this PR. Follow-up review is not required.**

Both checks behave as the PR describes on every healthy workload we ran, online and stand-alone, including after crashes in the middle of a reclaim. Deliberately damaged data is reported with the right class, OID and error code. The remaining items are non-blocking: one pre-existing error path that the PR now reaches (reproduced), three error-path or reporting gaps found in the source, one risk on corrupted data, and a design question on the default cost.

Key results:

1. **No false report on healthy data.** 126 `cubrid checkdb -C --check-heap` runs (48 + 9 + 69) ran concurrently with OOS UPDATE, DELETE, INSERT, relocation and rollback traffic. Every run exited 0 and none raised `ER_HEAP_OOS_CHECK_BAD_REFERENCE` (-1428); each run printed the skip notice (-1430) once. Every later `checkdb -S` reported no unreferenced chain other than the one leaked on purpose. The reviewers' own stand-alone workloads were also clean: inheritance, partition DDL, TRUNCATE, DROP, ALTER, `loaddb --no-logging`, savepoint rollback, and crashes at three points of a stand-alone reclaim.
2. **The online exactness argument holds.** With gdb attached to `cub_server`, the vacuum worker ran `oos_delete` from `log_sysop_commit` inside `vacuum_heap_record` while `helper->home_page` was still fixed (page 6273). A chain is not reclaimed while a record in a latched heap page still names it.
3. **A crash in the middle of a vacuum reclaim converges.** `cub_server` was killed at the second chunk delete of a 3-chunk chain, after a forced log flush. After restart recovery, `checkdb -S` reported nothing new and the table's OOS file held 0 records.
4. **A positive control is reported exactly.** gdb made one reclaim skip its chain (stamp mismatch). `checkdb -S` exited 1 with `The out-of-row storage (OOS) value chain at head OOS OID 0|5207|2 (value length 3848) in OOS file 0|5184 of class dba.o2 is not referenced by any record.`

## Confirmed findings

None attributable to the reviewed change.

### Pre-existing path that the change now reaches

**F-1 (P3): an operational error inside the OOS check hits the old page-count-mismatch branch in stand-alone mode.**

- Where: [`heap_file.c:17940-17990`](https://github.com/CUBRID/cubrid/blob/493b3fe9762c6fb56198a685937f8ec6ffae1e50/src/storage/heap_file.c#L17940-L17990) (`heap_check_all_pages_internal`), reached from the new hooks in `heap_chkreloc_next` through `heap_chkoos_record` and `oos_check_chain`.
- What happens: when `oos_check_chain` fails (an I/O error on an OOS page, an interrupt), the heap walk ends early and `npages < file_numpages`. The stand-alone branch treats that as a heap/file-table mismatch. A debug build stops at [`assert (false)` on line 17964](https://github.com/CUBRID/cubrid/blob/493b3fe9762c6fb56198a685937f8ec6ffae1e50/src/storage/heap_file.c#L17964). A release build would log `ER_HEAP_MISMATCH_NPAGES` and return `DISK_INVALID` instead of the original error.
- Reproduction: gdb on `cub_admin checkdb -S`; at the 5th call of `oos_check_peek_chunk`, `er_set (ER_INTERRUPTED)` and `return -4`. Result: `heap_file.c:17964: ... heap_check_all_pages_internal(...): Assertion 'false' failed.`, SIGABRT. The systems reviewer reproduced it independently with `ER_GENERIC_ERROR` at the 41st `oos_check_chain` call.
- Server mode is not affected. Two reviewers expected `heap_chkreloc_end` to overwrite the error with `DISK_VALID` online. The same injection on `cub_server` gave `checkdb -C` exit 1, and the client received `ER_INTERRUPTED` (-4). That part was disproved.
- Attribution: the mismatch branch and its assert predate this PR, and any mid-walk heap error already reaches them. The PR adds a new source of mid-walk errors.
- Suggestion: skip the page-count comparison when the walk returned `DISK_ERROR`, and return the original error.

## Minor items and suggestions (non-blocking)

These come from source reading unless noted.

- **M-1 (P3, introduced):** [`heap_file.c:17951`](https://github.com/CUBRID/cubrid/blob/493b3fe9762c6fb56198a685937f8ec6ffae1e50/src/storage/heap_file.c#L17951) sets `refs_complete` from the heap-chain walk alone. The proof that the walk covered every page is the stand-alone page-count comparison that follows. If `file_get_num_user_pages ()` fails, the function returns `DISK_ERROR` at [lines 17954-17958](https://github.com/CUBRID/cubrid/blob/493b3fe9762c6fb56198a685937f8ec6ffae1e50/src/storage/heap_file.c#L17954-L17958), but `heap_chkoos_end ()` still runs the unreferenced search. A false leak would then need a second fault (a chain that misses pages). Suggestion: set the flag after the comparison, or clear it on that early return.
- **M-2 (P3):** when `oos_check_find_unreferenced_heads ()` fails, the loop at [`heap_file.c:18670`](https://github.com/CUBRID/cubrid/blob/493b3fe9762c6fb56198a685937f8ec6ffae1e50/src/storage/heap_file.c#L18670) still reports the heads found so far as `ER_HEAP_OOS_CHECK_UNREFERENCED_CHAIN`. The original error is replaced on the error stack and a partial list is logged as results. The exit status is unaffected. Suggestion: skip the report loop on error.
- **M-3 (P3):** when the walk is incomplete (`check_unreferenced && !refs_complete`, for example after `DISK_ERROR` or a failed `heap_chkreloc_start`), `skip_reason` is NULL. [`heap_chkoos_end` (line 18678)](https://github.com/CUBRID/cubrid/blob/493b3fe9762c6fb56198a685937f8ec6ffae1e50/src/storage/heap_file.c#L18678) then skips the check without the -1430 notice that the PR description promises. Separately, in a damaged database a record whose stub or offset table is malformed contributes no reference, so a healthy chain it still names is also reported as unreferenced; the PR's `t_e` example shows this as intended.
- **R-1 (risk, not reproduced):** [`oos_check_peek_chunk` (oos_file.cpp:4869)](https://github.com/CUBRID/cubrid/blob/493b3fe9762c6fb56198a685937f8ec6ffae1e50/src/storage/oos_file.cpp#L4869) latches the page that a stub or link names, unconditionally, before it checks the page type. The caller holds a heap page READ latch. A corrupted reference naming heap page Q of a live file, together with a vacuum or writer that holds Q for WRITE and then ordered-fixes the checker's page, can make `checkdb -C` and that thread wait for each other until the 300 s latch timeout. The read path has the same pattern, but the checker visits every stub. Suggestion: check that the page belongs to the heap's OOS file before latching. That would also cover the PR's "Not covered" item about a chain in another class's OOS file.
- **R-2 (design question):** both checks run in the default heap check. The checker walks every chain of every record on a heap page while it holds that page's READ latch, with serial OOS I/O; on a cold cache that can make writers and vacuum on the page wait. checkdb now also reads up to about twice the OOS data. The PR measured about 2x on an OOS-heavy table (warm cache, release build). The PR offers a `CHECKDB_*` flag; an opt-out, or walking the chains after copying the stubs and re-validating under the latch only on a bad verdict, would bound the cost. This is a model only; no cold-cache comparison was run.
- **N-1 (description nit):** the reference vector holds old and new buffers during reallocation, about 48 bytes per value at the peak, not "up to 32 bytes". On Linux with overcommit, the `bad_alloc` fallback may not trigger before an out-of-memory kill. This affects only a stand-alone check of an offline database.

## Safety facts outside the diff

| Effect | Fact that makes it safe | Evidence |
| --- | --- | --- |
| Online reference check is exact | No chain is reclaimed while a record in the latched heap page names it. Vacuum reclaims under the heap page latch. The stand-alone and non-MVCC eager reclaim runs at commit, after the record changed. INSERT and UPDATE rollback undo the heap record before the chunk inserts. An MVCC UPDATE hands dropped chains to vacuum (`RVOOS_NOTIFY_VACUUM`) after commit. | gdb on `cub_server` (vacuum frame); gdb operation order in stand-alone rollback, eager delete and savepoint rollback; online loads |
| No new latch cycle on healthy data | The checker holds heap(READ) and then one OOS page(READ). No writer or reclaimer holds an OOS latch while it requests a heap latch. The production read path `heap_get_record_data_when_all_ready` takes the same order. | source; online loads without stalls |
| The unreferenced check runs only when exact | Stand-alone only. `vacuum_sa_is_complete ()` is true only after `xvacuum` processed every block including the partial one. 2PC loose ends disable the check. Restart recovery reruns commit and sysop postpones before vacuum and checkdb. | source (`vacuum.c` `xvacuum`, `log_recovery_finish_all_postpone`); crash probes in stand-alone and server mode |
| Reference set and key | Every REC_HOME and REC_NEWHOME record of every page is collected; both orders of REC_NEWHOME and REC_RELOCATION were exercised. `(OID, stamp)` pairs are sorted and searched with one comparator, so duplicates are harmless. | gdb reference counts that match the row counts; three positive controls |
| Emptied and reused OOS pages (OOS-ADR-0011) | The walk enumerates allocated data pages from the sector table; empty pages and in-place reuse give no false report. | delete-vacuum-reinsert probe on 1335 OOS pages |
| `heap_oos_parse_inline_ref` read path | The decode was extracted unchanged; error code and return value are identical to the base. | side-by-side diff |
| checkdb stays read-only | The new code appends no log record and dirties no page. | gdb count of log appends and `pgbuf_set_dirty` during the heap check |
| Error catalog | -1428, -1429 and -1430 and `ER_LAST_ERROR` -1431 are in both catalogs, and the argument counts and types match the `er_set` calls. | source; messages observed in error logs |

## Checks run

All runs used a debug build of head `493b3fe976`.

| Check | Result |
| --- | --- |
| Build | Passes with `-DUNIT_TEST_OOS=OFF`. With the OOS unit tests enabled, `unit_tests/oos/test_oos_real_vacuum_server.cpp` fails to compile because it calls `heap_alloc_new_pages` with the old signature. The PR does not touch that file. |
| `cubrid-static-check` base..head | cppcheck 0, clang-tidy 0, duplicated code 0. Complexity growth only (`heap_chkreloc_next` CCN 38 to 44). |
| Online load and 48 `checkdb -C` runs | 300 rows, 5,000-byte and 40,000-byte incompressible values (1200 OOS records, 902 pages). 4 writers for about 13 s. All 48 runs exit 0; 0 x -1428, 48 x -1430. |
| `checkdb -S` after that load | Exit 0. gdb showed the check ran: `check_unref 1 refs_complete 1`, 261 references, no unreferenced head. |
| Rollback-heavy load and 78 `checkdb -C` runs | INSERT and UPDATE rollbacks, relocating UPDATEs, DELETE rollback. All runs exit 0, 0 x -1428. The final `checkdb -S` reported only the deliberate leak. |
| Crash in the middle of a vacuum reclaim | See key result 3. |
| F-1 fault injection | Stand-alone debug: the assert fires. Server: exit 1 with -4. |
| Reviewer probes | Stand-alone workloads listed under key result 1, crashes at three points of a stand-alone reclaim, three positive controls, and a no-write check of the heap check. |

Not run:

- release-build and cold-cache timing (R-2 is a model);
- the 2PC in-doubt gate (needs an XA client);
- server crashes inside the notification consumer and the UPDATE-drop postpone (source argument; same reclaimer as the crash that was run);
- the R-1 deadlock schedule.

Probe note: CUBRID compresses long `repeat ()` strings, and these stay inline. Every probe behind a result above used incompressible values and was checked with `SHOW HEAP OOS` or gdb (non-NULL OOS VFID).

## Rejected candidates

- The server-mode part of F-1 ("the error is reported as valid"): disproved by replay.
- "An UPDATE in stand-alone mode did not reuse stubs": expected; stub reuse applies to MVCC updates only, and `HEAP_UPDATE_IS_MVCC_OP` is false in stand-alone mode.
- Also rejected with evidence by the reviewers:
  - page-latch leaks;
  - out-of-bounds reads of the variable offset table;
  - a stale `er_errid` on verdict paths;
  - a missing error-code mirror;
  - header or non-chunk records counted as heads;
  - a page reinitialization racing the check;
  - a false "no OOS file" report for an OOS file created during the walk;
  - chains crossing heap files through partitions or inheritance;
  - repeated stamps from `loaddb --no-logging`;
  - REC_BIGONE records holding stubs (the layout gate rejects them).
