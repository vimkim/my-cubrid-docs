# Reviewer report: cubrid#8972 delta

Role: combined Systems/Concurrency, read-only. No build, no execution, no worktree, no repo edit, no GitHub post, no spawned agent. Scratch files went only to the session scratchpad (a copy of `page_buffer.c` at head, eace3b77 and base, plus two normalized patch extracts). Nothing is written under the run dir, so there is no evidence directory. Decisive outputs are quoted inline below.

## Pinned identity
- Repo/PR: CUBRID/cubrid#8972 (CBRD-28571), objects read from `/home/vimkim/gh/cb/develop` (`refs/review-tmp/8972`).
- New head: `5e3b371e0e5475bcf53f4fb717bfc3332ba272dd`. `gh pr view` confirms `headRefOid` is the same.
- New base = merge-base: `e0cedd82439bd5b3306e6258112fc742dbe5fd8c`.
- Previously approved head: `eace3b777d9dfd91b2ffefdfc121841878eb6740` (merge-base `03d0e4e6f7`).
- `git merge-base eace3b777d9d 5e3b371e0e54` = `eace3b77`, so the new head is a pure descendant. `eace3b77..5e3b371e` is two commits: develop merge `f64545ee51` and the reword `5e3b371e0e`.
- Reviewed: `diff.patch`, `old-reviewed.patch`, `interdiff.txt` in the run dir, and the prior report `/home/vimkim/gh/my-cubrid-docs/cbrd-28571/pr-8972-review.md`.
- Coverage: `complete` for the stated scope (delta, PR functions, develop changes in those functions). Evidence level 2–3, source only.

## Inspected paths and commands (key outputs inline)
1. **Code hunks vs eace3b77, normalized.** I stripped `@@` headers and `index` lines from both patches and diffed them. I ran this on `+/-` lines only and again on all lines including context.
   - `diff <(sed -E 's/^@@ [^@]*@@//; /^index /d' old-reviewed.patch) <(… diff.patch)` returned exit 1 with exactly 4 differing lines in 2 places.
   - Both places are the comment `/* keep er_status of this function as the error of the thread. */` replaced by:
     ```
     /* log only and leave the error of the thread as it is,
      * to stay consistent with er_status returned by this function. */
     ```
   - Every other `+/-` line and every context line is identical. Only `index` hashes and hunk line offsets differ, which comes from develop.
   - `git show 5e3b371e` confirms the same: 1 file, +4/-2, `page_buffer.c` only, two comment hunks (at 14249 and 14590).
2. **No develop change touches PR functions.** I listed the hunks of `git diff eace3b77 5e3b371e -- page_buffer.c`.
   - Hunks fall in `pgbuf_initialize`/`finalize`/`init_*` (CBRD-27194), `pgbuf_promote_read_latch_release` (CBRD-28171), `pgbuf_flush_all_and_wait_ongoing_writes` (new, CBRD-28265), `pgbuf_bcb_flush_with_wal` (CBRD-27262 and 28265), `pgbuf_initialize_page_quota`, and the `pgbuf_read_ahead` comment (CBRD-28240; its hunk header names `pgbuf_claim_bcb_for_fix`, but only the comment above `pgbuf_read_ahead` changed).
   - None fall in `pgbuf_search_hash_chain`, `pgbuf_fix_release`, `pgbuf_simple_fix`, `pgbuf_copy_*`, `pgbuf_flush_page_and_neighbors_fb`, `pgbuf_ordered_fix_release`, `pgbuf_ordered_callback_release`, or the new helpers.
   - The only hunks in or near the PR's changed regions are the two reworded comments.
3. **Read each develop commit's `page_buffer.c` diff.**
   - fe060e8e (CBRD-27194): moves single-mutex init/destroy into `pgbuf_initialize_mutexes`/`pgbuf_finalize_mutexes`. The hash-table and BCB mutex arrays are not touched.
   - 1b7b0592 (CBRD-27262): adds an `error_locked` cleanup inside `pgbuf_bcb_flush_with_wal`. It runs after the search and is not touched by the PR.
   - 8a960795 (CBRD-28171): debug-only `get_pgbuf_tracker ().decrement` in `pgbuf_promote_read_latch_release`.
   - 6b00f460 (CBRD-28240): one comment line.
   - 36a9038e (CBRD-28265): the new `pgbuf_flush_all_and_wait_ongoing_writes`. It scans the BCB array and uses `PGBUF_BCB_LOCK` and `pgbuf_block_bcb`, with no hash-chain search. It also adds a debug-only write-hold fault injection (`FI_TEST_BTREE_LOAD_NO_LOGGING_GATE_WRITE_HOLD`, 300003) and `#include "fault_injection.h"`.
4. **Callers and residual readers at head.**
   - `git grep pgbuf_search_hash_chain 5e3b371e`: every one of the 8 call sites passes 4 arguments (2406, 2770, 5336, 5448, 5555, 13066, 14243, 14587). There is no stale 3-argument caller.
   - `git grep ER_CSS_PTHREAD_MUTEX_TRYLOCK` in `src` and `unit_tests`: only the `error_code.h` definition and the single set in `pgbuf_set_bcb_trylock_error` (8595). There is no `er_errid ()` reader left.
   - `pgbuf_claim_bcb_for_fix` has one caller (2444). `pgbuf_simple_fix` callers (`file_manager.c:4080`, `:4312`) both `continue` on NULL, and that file is unchanged by develop in this respect. `OLD_PAGE_IF_IN_BUFFER` has 10 uses at both the old and new bases.
5. **Error-stack machinery.**
   - `er_stack_push`/`er_stack_pop` in `error_manager.c`: develop's CBRD-27549 (2f8869ff) adds `er_stmt_fail_*` calls only under `#if !defined (SERVER_MODE)`. The SERVER_MODE push/pop and `er_set_internal` logic are unchanged.
   - `er_stmt_fail_kind` does not treat -803 as a statement failure (it knows only server-down, `ER_LK_UNILATERALLY_ABORTED`, lock timeouts and `ER_INTERRUPTED`).
   - The trylock path (the BCB `PGBUF_BCB_TRYLOCK` in `pgbuf_search_hash_chain`) and the FI hook are SERVER_MODE only. `pgbuf_log_bcb_trylock_error` can therefore not run in SA_MODE with the stmt-fail bookkeeping.
   - `context::push_error_stack` is `m_stack.emplace (m_logging)`. `get_current_error_level` returns `m_stack.top ()` when the stack is non-empty, and the base level otherwise. `pop_error_stack_and_destroy` discards that top.
6. **Fault-injection file.** `git diff eace3b77 5e3b371e -- fault_injection.h/.c` shows develop adding only 300003 and 300004 (header) and two array entries (`.c`). The PR's `1100000` is unique in the enum. `fi_test_on` is unchanged and unaffected (it looks the code up in the `fault_injection_ids` list, so the code needs no `fi_Test_array` entry).
7. **GitHub read (status only).** The `gha-ci: build (debug)` and `build (release)` status contexts are SUCCESS on the head. `test_medium` is SUCCESS. `test_shell`, `test_sql` and `test_sql_by_cci` are PENDING. `code-style`, `pr-style`, `cppcheck`, `license` and `memory-monitor-check` are SUCCESS. `TC Merge Gate / Check TC PRs` is FAILURE with the message "TC changes are not on TC develop yet", which is a merge-ordering gate and not an engine defect.

## Delta summary
- Comment-only: no code line of the PR changed between eace3b77 and 5e3b371e, apart from develop line offsets and `index` hashes.
- The develop merge adds about 5 commits touching `page_buffer.c`, all outside the PR's functions.

## Safety facts (evidence level)
| # | Safety fact | Evidence | Level |
|---|---|---|---|
| D1 | The PR's code hunks at head equal the hunks at eace3b77 token for token. Only 2 comment bodies changed. | Normalized `old-reviewed.patch` vs `diff.patch` diff; `git show 5e3b371e` (+4/-2). | 3 |
| D2 | The prior report's concurrency/lock facts S1-S4 and S6-S8 carry over unchanged. Each of those facts depends only on `pgbuf_search_hash_chain`, the 8 call sites, the FI hook and the new helpers. Develop edited none of them. | Hunk list of `git diff eace3b77 5e3b371e -- page_buffer.c`. | 3 |
| D3 | The reworded comments are true. `pgbuf_log_bcb_trylock_error` is `er_stack_push (); er_set_with_oserror (FATAL, -803); er_stack_pop ();`. Push gives a fresh top level, so `er_set_internal` writes to that level, logs and dumps the call stack as usual, and pop discards it. The thread's previous error level is restored intact. The helper therefore logs without changing the thread error, which is the new wording ("log only and leave the error of the thread as it is"). | `error_context.cpp` push/pop/`get_current_error_level`; `er_set_internal` (it logs before `end:`); helper doc comment at head 8599-8605. | 3 |
| D4 | The reworded rationale ("to stay consistent with er_status returned by this function") is true at both sites. Both sites are in the `exit:` cleanup loops of `pgbuf_ordered_fix_release` (14249) and `pgbuf_ordered_callback_release` (14590). `er_status` is fully computed before each loop (`req_page_gone` / `er_status_get_hfid` fold-in at 14206-14214, `er_status = callback_status` at the callback exit). A failed trylock there only logs, so `er_status` and the thread error stay in the same relation as before the loop. Setting -803 would have replaced the last error, whereas the function derived `ER_PB_BAD_PAGEID` from "the warning the fix set is still the last error" and returns `NO_ERROR` or `callback_status` on other paths. | `page_buffer.c` at head 14195-14271 and 14490-14640. | 2-3 |
| D5 | The doc comments elsewhere in the file are consistent with the reworded ones: `pgbuf_simple_fix` header ("error is logged, but the thread error is kept as it was"), the helper note, and the inline comments at the simple-fix and flush sites ("skips the page as if it were not in the buffer", "handled as a page not found"). | Head source. | 2 |
| D6 | There is no semantic conflict with develop in the trylock/search-result logic. CBRD-27194 touches only the single-instance mutexes (invalid list, Aout, free-holder set, show-status, discard-redo, rv-unreserved-sectors), not the hash-anchor or BCB mutex arrays. CBRD-27262 and CBRD-28265 act on the flush path after a BCB is chosen. CBRD-28171 is a debug tracker decrement. CBRD-28240 is a comment. | The 5 commit diffs above. | 3 |
| D7 | The PR's `er_stack_push`/`er_stack_pop` idiom is still SERVER_MODE-neutral after CBRD-27549, because the stmt-fail additions are `!SERVER_MODE` only. | `git diff 03d0e4e6 e0cedd82 -- error_manager.c`. | 3 |

## Candidate findings
None at P0-P2. The merged tree has one P3 style nit, which is not a defect:

**P3-A (merge-introduced redundancy).** `page_buffer.c` at head includes `fault_injection.h` twice.
- Line 39 comes from develop (CBRD-28265, 36a9038e). Line 72 is the PR's own addition.
- It is harmless: the header has the `_FAULT_INJECTION_H_` include guard.
- Optional: drop the PR's line 72 include. It is not a reason to withhold approval.
- Evidence level 2 (`grep -n 'fault_injection.h' pb_head.c`: 39 and 72).

The previous report's M-1 (loose `er_status` comment) is resolved by this reword (it matches the wording suggested there). M-2, M-3, M-4 and M-5 are unaffected by the delta.

## Cleared risks
- A code change slipped in under "comment only": cleared by the normalized diff (D1).
- The merge silently changed PR code or its context: cleared. Develop hunks do not overlap any PR function, and the PR diff against the new base differs from the old one only in the 4 comment lines.
- A stale caller of the new signature, or a stale `er_errid () == ER_CSS_PTHREAD_MUTEX_TRYLOCK` reader added by develop: cleared by `git grep` (all 8 callers use the 4-argument form; 0 residual readers).
- FI id collision or registration: cleared. 1100000 is unique, and develop's new FI codes are 300003 and 300004.
- Stmt-fail bookkeeping from CBRD-27549 interacting with the push/pop logging: cleared (`!SERVER_MODE` only, and -803 is not a statement-failure kind).
- A new develop reader of -803 from `pgbuf_simple_fix` or `pgbuf_fix (OLD_PAGE_IF_IN_BUFFER)`: cleared. The `pgbuf_simple_fix` callers in `file_manager.c` still `continue` on NULL, and the count of `OLD_PAGE_IF_IN_BUFFER` uses is 10 at the old and new bases.
- Compile of the merged tree: not run here (builds are forbidden). CI reports `build (debug)` and `build (release)` SUCCESS on the head, which covers the merged tree. The statuses are attached to the head commit, and I did not open the run to check which SHA each job built.

## Unresolved questions
- None blocking.
- Optional evidence, as in the prior report's U-1 to U-4: the propagate branch of `pgbuf_fix` and the flush/ordered skip branches have still not been executed. The delta does not change them, and the prior approval already accepted their level-3 source arguments.
- `gha-ci: test_shell`, `test_sql` and `test_sql_by_cci` are still PENDING (run 49241631948). I did not check their outcome.
- `TC Merge Gate` FAILURE ("TC changes are not on TC develop yet") means the paired TC PR (cubrid-testcases-private-ex#5479) has to land first. It is a merge-ordering gate, not an engine finding.

## Recommended verdict
**no-confirmed-findings.** The delta is comment-only. The reworded comments are factually correct against the code at head (the thread error is left as it is, and that matches the returned `er_status`). No develop commit since the old base modifies a function the PR depends on in a way that conflicts with its trylock/search-result logic. The one nit, a redundant include, is optional. No material unverified risk blocks re-confirming the earlier APPROVE. The remaining check is CI completion: the `test_shell`, `test_sql` and `test_sql_by_cci` jobs are still pending, and the paired TC PR must land first because of the TC Merge Gate.

## Budget status
About 27 tool calls, roughly 15-18 minutes, within the ~20-minute target. Coverage is complete for the assigned scope. Evidence level is 2-3 (source only), with no execution, as instructed.
