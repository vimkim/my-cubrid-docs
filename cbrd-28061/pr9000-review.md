# PR #9000 code review — CBRD-28061 (merged file table page)

Goal: first review of [CUBRID/cubrid#9000](https://github.com/CUBRID/cubrid/pull/9000) ("Bring back the contents of a merged table page when the deallocation that reused it is rolled back") together with its testcase PR CUBRID/cubrid-testcases-private-ex#5517.

**Result:** no confirmed defect in either PR.
- **Engine change.** Every file table page that `file_perm_dealloc ()` deallocates now logs its body. Rollback and crash restart therefore bring the page back in the exact state that the earlier undo records of the same system operation expect.
- **New TC.** `cbrd_28061_merge` passed (3/3 OK) when the coordinator replayed it on a debug build of the exact head. The replay included a server kill inside the held system operation and a successful restart.
- **Recommendation:** approve both PRs. A few non-blocking improvements are listed below.

## Snapshot

| Item | Value |
| --- | --- |
| Engine PR | CUBRID/cubrid #9000, author YeunjunLee, base `develop` |
| Base / merge base | `46a1e782fbfbac330cbd60933933a8f8eb22be5d` (same commit) |
| Head | `9eeaf00a5e9f3df14ffd74e31ca1e368c4b86ef3` |
| Comparison | `git diff 46a1e782fbfbac330cbd60933933a8f8eb22be5d 9eeaf00a5e9f3df14ffd74e31ca1e368c4b86ef3` |
| Patch SHA-256 | `91dd4b206ea66b4ca783a95332cf421f1766f6a854b1f9dab788901f2ebc263b` |
| Changed paths | `src/base/fault_injection.c`, `src/base/fault_injection.h`, `src/storage/file_manager.c`, `src/storage/page_buffer.c`, `src/storage/page_buffer.h` (+29 / −6). No renames, deletions, submodules, or binaries |
| TC PR | CUBRID/cubrid-testcases-private-ex #5517, `tc/pr-9000`, base `1924ee4db7058677de3a6a7542bc5dc55ef91012`, head `3aec37119165a369a556bf5c2dfbde887b58c9c1` |
| TC patch | one new file `shell/_06_issues/_26_2h/cbrd_28061_merge/cases/cbrd_28061_merge.sh` (+251), SHA-256 `027a26fc0832d569adb5a75066592b9ecd1bc59773f2888d5b9f3e4b549405b5` |
| Snapshot | 2026-12-08 KST; both heads rechecked unchanged before publication |
| Predecessor | #8616 (`9ad04814b0`), which added `PGBUF_DEALLOC_SAVE_CONTENTS`; reviewed in [pr8616-review.md](pr8616-review.md) |

## Verdict and follow-up

- **Verdict:** `no-confirmed-findings` (engine and TC).
- **Follow-up review required:** no. The unexercised paths below are covered by complete source arguments, and the change applies to them by construction. More runtime evidence would be useful but is not needed before merge.
- **Merge prerequisites outside code review:** CI on the head, and TC PR #5517 being reviewed and finalized through the TC Merge Gate.

## Confirmed findings

None.

## What changed and why it is safe

### The bug

`file_perm_dealloc ()` moves a full sector back to the partial table. When it removes the sector from the full table, a full table page can become mergeable. The merged page M is then deallocated in the same system operation. Before this PR that deallocation used `PGBUF_DEALLOC_KEEP_CONTENTS`, which logs only the page type and the flags.

If the partial table is full, the same call allocates a new partial table page. [`file_perm_alloc ()`](https://github.com/CUBRID/cubrid/blob/9eeaf00a5e9f3df14ffd74e31ca1e368c4b86ef3/src/storage/file_manager.c#L5200-L5212) takes the first free page of the first partial sector, and that page can be M. The new partial table is then written over M.

When the system operation rolls back, the undo of the deallocation brings back the type of M but keeps the new body. The next undo is `RVFL_EXTDATA_REMOVE` on M. Its undo function, `file_rv_extdata_add ()`, inserts a `VSID` into an extensible data whose item size is now that of a partial sector, so the [assertion at file_manager.c:2213](https://github.com/CUBRID/cubrid/blob/9eeaf00a5e9f3df14ffd74e31ca1e368c4b86ef3/src/storage/file_manager.c#L2213) fails. A debug server cannot restart, and in release the full table is corrupted.

### The fix

1. **End of `file_perm_dealloc ()`.** A table page is now deallocated with `PGBUF_DEALLOC_SAVE_CONTENTS` instead of KEEP ([file_manager.c:6728-6729](https://github.com/CUBRID/cubrid/blob/9eeaf00a5e9f3df14ffd74e31ca1e368c4b86ef3/src/storage/file_manager.c#L6728-L6729)). User pages still use CLEAR. This covers the merged page of another sector, through the recursion at :6542, and the user page table page at :6837.
2. **Same-sector merged page.** A merged full table page that belongs to the sector being moved also uses SAVE ([file_manager.c:6590](https://github.com/CUBRID/cubrid/blob/9eeaf00a5e9f3df14ffd74e31ca1e368c4b86ef3/src/storage/file_manager.c#L6590)).
3. **Fault injection for the TC.** `FI_TEST_FILE_MANAGER_REUSED_MERGED_FTAB_PAGE_HOLD` (200004) is debug-only. It flushes the log and holds for 120 s when the new partial table page is the merged page ([file_manager.c:6682-6697](https://github.com/CUBRID/cubrid/blob/9eeaf00a5e9f3df14ffd74e31ca1e368c4b86ef3/src/storage/file_manager.c#L6682-L6697)).
4. **Comment wording.** The comments for SAVE change from "reuses the page at once" to "may reuse the page".

### Log sequence and rollback (TC scenario)

The system operation is the postponed deallocation in `file_rv_dealloc_internal ()`. The recovery reviewer derived this sequence from the source:

| # | Record | Page |
|---|---|---|
| 1 | `RVFL_EXTDATA_REMOVE` (undo: position, count, `VSID`) | M |
| 2–3 | `RVFL_EXTDATA_MERGE` undo-only, then redo-only | header (destination only) |
| 4–5 | `RVFL_PARTSECT_DEALLOC`, `RVFL_FHEAD_DEALLOC` (recursive dealloc of M) | header |
| 6 | `RVPGBUF_DEALLOC`, offset 2 (SAVE): 8-byte undo data plus the `DB_PAGESIZE` body | M |
| 7–9 | `RVFL_PARTSECT_ALLOC`, `RVFL_FHEAD_ALLOC`, `RVFL_EXTDATA_SET_NEXT` | header / last partial component |
| 10 | `RVPGBUF_INIT_NEW_PAGE` (nothing to undo) | M |
| 11 | `RVPGBUF_NEW_PAGE` (undo resets the type to `PAGE_UNKNOWN`) | M |
| — | FI 200004 holds here, with the log flushed | |
| 12–13 | `RVFL_FHEAD_DEALLOC`, `RVPGBUF_DEALLOC` CLEAR (the user page) | |

The undo runs newest first:

1. Undo of record 11 makes M `PAGE_UNKNOWN`, which satisfies the assertion in `pgbuf_rv_dealloc_undo ()`.
2. Undo of record 6 restores the type, `pflag` and the saved body, and writes a CLR that carries the same body.
3. Undo of record 1 finds the full table body it expects.

### Safety facts

| # | Fact | Evidence | Level |
| --- | --- | --- | --- |
| S1 | The body saved at the deallocation is the right base for every earlier undo on M. The merge writes only the destination page: `extdata_src` is `const` in [`file_extdata_merge_pages ()`](https://github.com/CUBRID/cubrid/blob/9eeaf00a5e9f3df14ffd74e31ca1e368c4b86ef3/src/storage/file_manager.c#L2484), and both merge records target `page_dest`. So M at the deallocation is exactly the state after record 1 | recovery and systems reviewers, independently | 3 |
| S2 | After this PR no caller deallocates with KEEP. `pgbuf_dealloc_page ()` has three callers, all in file_manager.c: :4852 (SAVE, from #8616), :6590 (SAVE), and :6728 (SAVE for table pages, CLEAR for user pages). Heap, B-tree, overflow and the tracker deallocate through `file_dealloc ()`, which postpones the work to a separate system operation | `grep` at head, both reviewers (shared question Q1) | 3 |
| S3 | The undo, the CLR and the CLR redo all restore the body ([page_buffer.c:16416](https://github.com/CUBRID/cubrid/blob/9eeaf00a5e9f3df14ffd74e31ca1e368c4b86ef3/src/storage/page_buffer.c#L16416), [:16427](https://github.com/CUBRID/cubrid/blob/9eeaf00a5e9f3df14ffd74e31ca1e368c4b86ef3/src/storage/page_buffer.c#L16427)). The CLR redo overwrites the whole body and is gated by the page LSA, so it is idempotent. The copy covers only the page body, not `FILEIO_PAGE_RESERVED` | source; unchanged since #8616 | 3 |
| S4 | Redo of a SAVE deallocation does not clear the body. Only CLEAR (offset 1) clears it ([page_buffer.c:16349-16354](https://github.com/CUBRID/cubrid/blob/9eeaf00a5e9f3df14ffd74e31ca1e368c4b86ef3/src/storage/page_buffer.c#L16349-L16354)). Records 10 and 11 then rebuild M in order | source | 3 |
| S5 | Crash and restart inside the system operation: restart redoes records 1–11, aborts the atomic system operation (`log_recovery_abort_all_atomic_sysops`) before it finishes postpones, and then reruns the postponed deallocation on the restored tables | source + **coordinator replay of the TC (level 5)** | 5 |
| S6 | Log consumers are unaffected. `RVPGBUF_DEALLOC` and its compensate record have no dump function. The HA applier, CDC and flashback filter by record index and skip them. Restart redo, rollback and the end-of-log scan handle zipped multi-page undo data generically. Logs from older servers (8-byte undo data) skip the restore | systems reviewer, reader table with file:line | 3 |
| S7 | Latch order does not change. SAVE copies the body into the undo crumb while the page is still write-latched, and the copy is complete before `log_append_undoredo_crumbs ()` returns. Every access to file table pages goes through the file header latch, and the system operation holds it in write mode | systems reviewer | 3 |
| S8 | FI 200004 is debug-only (`#if !defined (NDEBUG)`), cannot match a null `vpid_merged`, and does not deadlock while it holds. During the hold a checkpoint can stall for up to 120 s, but only in a debug test. The TC turns the code on with `SET SYSTEM PARAMETERS`, which lives in server memory, so it is off again after the restart | source; TC line 202 and restart at line 158 | 3 |
| S9 | Log volume grows by one page (LZ4-compressed when `log_compress` is on, the default) only when a merge empties a file table page. That happens about once per ~2,000 sectors released with 16K pages. File table pages are never TDE-encrypted | source | 3 |

### Paths the TC does not exercise

- **Other-page merge variant.** In `file_extdata_find_and_remove_item ()` the item can be removed from the previous page, and the next page is then merged into it ([file_manager.c:2661-2668](https://github.com/CUBRID/cubrid/blob/9eeaf00a5e9f3df14ffd74e31ca1e368c4b86ef3/src/storage/file_manager.c#L2661-L2668)). In that case no record touches M before its deallocation. With KEEP, the full table chain would point at a partial table body, and the sectors would be lost **without any assertion**. SAVE fixes this by construction, because it restores the whole body. Source argument only (level 3).
- **Same-sector site (:6590).** Within the same call, the sector of M is not yet in the partial table when `file_perm_alloc ()` runs, so M cannot be reused there. Reuse later in the same system operation is possible but narrow, in either of two ways:
  - through a nested merge, where the recursive call at :6542 itself takes this branch;
  - through the user page table merge at :6837 for numerable (extendible hash) files.

  Even where M is never reused, SAVE is harmless. It costs only log volume.

## Testcase PR #5517

`cbrd_28061_merge` builds a heap of 360 sectors and arranges a merge-and-reuse:
- 4K pages and `FORCE_INLINE` rows, 22,878 rows in total.
- Full table pages in the header and one more page.
- After vacuum frees the deleted rows, the partial table is full.

The TC then turns on FI 200004, deletes one row, waits for the "reused the merged table page" debug log line, kills the server, and checks:
1. a restart and a row count of 15,449;
2. an insert;
3. `checkdb`.

On release builds the FI code is compiled out, so the release branch is a happy-path smoke test.

The TC reviewer read it against the shell rulebook (`shell/AGENTS.md`, `shell/rules/writing-rules.md`, `shell/rules/test-perspectives.md`):
- Header, `init.sh`/`finish`, `change_db_parameter`, and cleanup all conform.
- Waits use `wait_until` with bounds.
- The kill targets one PID found by an anchored `pgrep`.
- Every failure path writes a NOK.
- The FI message matches the engine text exactly, and `er_log_debug` flushes after each write.

`cubrid-tc-rules-check` covers only SQL TCs, so it skipped this file (exit 0, 1 skipped).

### Non-blocking suggestions (TC)

| # | Line | Suggestion |
| --- | --- | --- |
| T1 | [209](https://github.com/CUBRID/cubrid-testcases-private-ex/blob/3aec37119165a369a556bf5c2dfbde887b58c9c1/shell/_06_issues/_26_2h/cbrd_28061_merge/cases/cbrd_28061_merge.sh#L209) | The log pushes stop at the first failed `push_log`, even while the server is still alive, and are capped at 100. A transient csql failure would then end in a 300 s wait and a misleading NOK. Loop while `kill -0 $pid` succeeds instead |
| T2 | [204](https://github.com/CUBRID/cubrid-testcases-private-ex/blob/3aec37119165a369a556bf5c2dfbde887b58c9c1/shell/_06_issues/_26_2h/cbrd_28061_merge/cases/cbrd_28061_merge.sh#L204) | `pid=$(server_pid)` is not checked. The sibling `cbrd_28061` does `[ -n "$pid" ] \|\| abort_test` |
| T3 | [194](https://github.com/CUBRID/cubrid-testcases-private-ex/blob/3aec37119165a369a556bf5c2dfbde887b58c9c1/shell/_06_issues/_26_2h/cbrd_28061_merge/cases/cbrd_28061_merge.sh#L194) (and 222) | The exit status of the setup delete is not checked. A failure would surface later as a misleading NOK |
| T4 | [215](https://github.com/CUBRID/cubrid-testcases-private-ex/blob/3aec37119165a369a556bf5c2dfbde887b58c9c1/shell/_06_issues/_26_2h/cbrd_28061_merge/cases/cbrd_28061_merge.sh#L215) | The layout has no margin: 360 sectors, 240 + 119 table capacity, and the 1% expansion. Any engine change to sector use breaks it loudly but with an unclear NOK. Name the layout assumption (rows, sectors, page size) in this NOK text |

Style-only items (TC reviewer F8–F11) are not raised on GitHub:
- `cd $db` without a guard;
- the duplicated vacuum-wait block;
- unwaited background jobs on one abort path;
- a 1 s poll interval against the 120 s hold (still a wide margin).

## Coverage and verification

| Owner (model) | Scope | Invariant | Result |
| --- | --- | --- | --- |
| Recovery + storage reviewer (Opus 5.5, xhigh) | file_manager.c hunks, page_buffer.c/h, undo, redo, compensation, log volume | I1 restored body matches earlier undo; I2 no reuse without a saved body; I3 CLR idempotent; I4 prv header untouched | complete, no finding (2 doc/coverage notes) |
| Systems + concurrency + HA reviewer (Sonnet 5.5, xhigh) | fault_injection.c/h, FI hunk, latches, release build, log consumers | FI table and macros, hold safety, latch order, consumer table | complete, no finding (3 P3 notes, 1 disproven below) |
| TC reviewer (Sonnet 5.5, xhigh) | TC #5517 | rulebook, determinism, false PASS, debug and release branches | complete (static), 12 notes, no P0/P1 |
| Verification runner (Sonnet 5.5) | TC replay | the TC passes on the head's debug build | PASS |
| Coordinator (Opus 5.5) | all paths | build, static check, adjudication | done |

**Shared question Q1:** after this PR, can a file table page that a system operation deallocated be reused later in the same system operation without a saved body? The recovery and systems seats answered it independently on different models. Both enumerated the three `pgbuf_dealloc_page ()` callers and answered **no** (S2).

Checks run:

| Check | Revision / configuration | Result |
| --- | --- | --- |
| Debug build: `just configure-build-and-install` (preset debug_gcc) | head `9eeaf00` | The first attempt failed in `unit_tests/oos/test_oos_vacuum_server.cpp` and `test_oos_real_vacuum_server.cpp` (the `heap_alloc_new_pages` argument count). These targets are built only with the personal preset's `UNIT_TEST_OOS=ON`, and the PR does not touch them. Rebuilt with `-DUNIT_TEST_OOS=OFF`: exit 0. The changed files compiled for both the server and SA builds with no warnings |
| `cubrid-static-check 46a1e782 9eeaf00a` | merge base..head | cppcheck 0, clang-tidy (`bugprone-*`) 0, new clones 0. Lizard: `file_perm_dealloc` CCN 24 → 27, length 301 → 320, below the flag threshold |
| `git diff --check` | base..head | clean |
| Focused TC replay with native cubrid-testkit (`TESTKIT_NATIVE=shell TESTKIT_CONTAIN=1`, one slot, `scenario_disk=on`, no retry) | engine `9eeaf00` debug install, TC `3aec371` | **PASS**: `total=1 success=1 fail=0`. `cbrd_28061_merge-1/2/3: OK`. The TC set 200004 on server pid 486, matched "reused the merged table page", ran `kill -9 486`, and restarted (new pid 833). The heap held 15,449 rows, then 22,878 after the insert, and `checkdb` returned 0. Wall time 38 s |
| `cubrid-tc-rules-check` | TC `3aec371` vs `origin/develop` | exit 0. It skipped the shell file (implemented for SQL only), so the shell rulebook was applied by hand |
| `bash -n`, `sh -n`, `shellcheck` on the TC | TC `3aec371` | syntax OK; shellcheck reports info and style items only |

Not exercised:
- **Release build.** It was neither compiled nor run. The FI block sits inside `#if !defined (NDEBUG)`, and gha-ci builds release. The author reports 4/4 release runs.
- **The TC on develop without the fix.** It was not replayed. Develop lacks FI 200004, so there the TC would only time out with a NOK. The author reports that develop plus the FI code alone fails restart 3/3 at the `file_rv_extdata_add ()` assertion.
- **The variants that the TC does not reach** (other-page merge, same-sector reuse). Covered by source argument only.
- **A crash during the rollback itself,** after the CLR. Covered by source argument only (S3); the same mechanism was reviewed for #8616.
- **Page sizes other than 4K, and the zip branch for the larger undo record.** Covered by source argument only.
- **The server error log line itself.** The contained slot discarded it, so the evidence that the FI hold was hit is the TC's own grep succeeding and the error log growing from 9,298 to 12,580 bytes.

## Unverified risks and dropped candidates

- **Material unverified risk:** none.
- **Non-blocking engine notes:**
  - **M1** (recovery N1, systems C3): [page_buffer.h:499](https://github.com/CUBRID/cubrid/blob/9eeaf00a5e9f3df14ffd74e31ca1e368c4b86ef3/src/storage/page_buffer.h#L499) and the `pgbuf_dealloc_page ()` header comment still describe KEEP as a mode a caller passes. After this PR no caller passes it; it remains only for redo of offset 0 in older logs. Suggest saying so in the comment.
  - **M2** (recovery N2, systems C2, TC F12): the TC covers only the other-sector, remove-from-M variant. Optionally state in the PR that the other-page merge variant and the same-sector site are covered by construction.
- **Dropped candidates:**
  - **Systems C1**, "FI 200004 stays armed after the restart and re-holds the rerun postpone": disproven. The TC sets the code in server memory with `SET SYSTEM PARAMETERS` (line 202), and the restart (line 158) reads a `cubrid.conf` without it.
  - **TC F1** (P2 proposed), "the TC PR body lacks run evidence the rulebook asks for": a PR-description process item, not a code defect. This report's replay now supplies the evidence. Downgraded to a suggestion.
  - **TC F3:** the release branch passes vacuously after a layout drift. This is inherent to release builds, which compile the FI code out; the description already says so.
  - **TC F5:** a 1 s poll against a 120 s hold. The margin is wide.
- **Pre-existing, unrelated:** the `heap_alloc_new_pages` signature mismatch in `unit_tests/oos/test_oos_vacuum_server.cpp:1243` and `test_oos_real_vacuum_server.cpp`. It appears only with `UNIT_TEST_OOS=ON`.

## Budget accounting

- **Mode:** bounded, with no user limit. No hard cap was enforced.
- **Plan:** 3 specialist seats (targets of 35–45 min each) plus a coordinator reserve. The reserve covered the build, the static check and one TC replay runner.
- **Actual:** 4 subagents, with no retries.

| Subagent | Tokens | Duration |
| --- | --- | --- |
| Recovery | 205,824 | 10.1 min |
| Systems | 264,464 | 12.3 min |
| TC | 246,063 | 14.3 min |
| Runner | 125,864 | 4.9 min |

Coordinator usage was not measured. All targets were met, as far as wall time shows.
