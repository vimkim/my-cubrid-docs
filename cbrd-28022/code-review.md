# Code review: PR #8964 (CBRD-28022), release vacuum heap pages before the OOS reclaim

Goal: an independent, evidence-backed self-review of [CUBRID/cubrid#8964](https://github.com/CUBRID/cubrid/pull/8964) for the `cubrid-pr-flow` review gate (attempt 1). The PR makes vacuum unfix the home page (and the forward page of a REC_RELOCATION row) of a removed OOS-bearing row right after `LOG_SYSOP_START_POSTPONE` is appended, before the OOS reclaim postpone runs. It then fixes the home page again.

**Result.** We found no confirmed defect. Two reviewers worked independently, each with its own model, and both concluded that releasing the latches at `LOG_SYSOP_START_POSTPONE` is safe. The release survives abort, restart undo, and WAL ordering against another transaction that reuses the freed slot.
- An extended TLA+ model passes all five properties at the PR's release point.
- Moving the release one step earlier makes the slot-undo properties fail, as expected.
- The new focused ctest passes on the PR head and fails on an emulation of the old latch hold.

One source-only robustness risk remains. If a concurrent vacuum job deallocates the home page during the release window, the re-fix fails (R-1). That job must run during an interrupted-block rerun. The failure trips a debug assertion; release builds log it and continue. It is recorded as a non-blocking hardening item.

| Item | Value |
|---|---|
| Verdict | `no-confirmed-findings` |
| Follow-up review required | no (R-1 is a low-impact, non-material robustness risk; its probe is optional) |
| Repository | CUBRID/cubrid, PR #8964 (Draft), base `develop` |
| Base / merge base | `a76b0c0f689b3148eb70d63901817872bfbdd3ce` (same commit) |
| Head | `13caf84f897153a8956efa6995de523ec6f6955f` |
| Comparison | `git diff a76b0c0f689b3148eb70d63901817872bfbdd3ce 13caf84f897153a8956efa6995de523ec6f6955f` |
| Patch | 10 files, +469/-27, sha256 `f20665890217469217602413586d59a0bf69a5ddb844ac955bd18d17ac7893aa` |
| TC PRs | [CUBRID/cubrid-testcases#4742](https://github.com/CUBRID/cubrid-testcases/pull/4742) (`4ddc5cb713`, 0 files), [CUBRID/cubrid-testcases-private-ex#5471](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/5471) (`5059ebbe85`, 0 files) |
| Review date | 2026-12-04 (Asia/Seoul) |
| Coverage | [code-review-coverage.md](code-review-coverage.md) |

## What changed

- **New API.** [`log_sysop_commit_and_release`](https://github.com/CUBRID/cubrid/blob/13caf84f897153a8956efa6995de523ec6f6955f/src/transaction/log_manager.c#L4238) commits a system operation the way `log_sysop_commit` does. It calls the caller's release function exactly once:
  - with postpones, the release runs in [`log_sysop_do_postpone`](https://github.com/CUBRID/cubrid/blob/13caf84f897153a8956efa6995de523ec6f6955f/src/transaction/log_manager.c#L8676) right after `log_append_sysop_start_postpone`, guarded by `tdes->state == TRAN_UNACTIVE_TOPOPE_COMMITTED_WITH_POSTPONE`;
  - without postpones, or if the append failed, it runs at the end of `log_sysop_commit_internal`.
- **Vacuum.** [`vacuum_heap_commit_oos_sysop`](https://github.com/CUBRID/cubrid/blob/13caf84f897153a8956efa6995de523ec6f6955f/src/query/vacuum.c#L2855) commits the OOS-bearing REC_HOME and REC_RELOCATION removals through that API. `vacuum_heap_release_record_pages` unfixes the forward and home pages. After the commit the home page is fixed again with `pgbuf_fix (OLD_PAGE, WRITE, UNCONDITIONAL)`.
- **Unchanged paths.** REC_RELOCATION rows without OOS and REC_BIGONE rows keep `log_sysop_commit`.
- **Test hook.** `oos_test_set_reclaim_postpone_hook` (unit-test builds only) pauses the reclaim postpone. Two new GoogleTest cases (`OosRealVacuumReclaimHold.*`, ctest `test_oos_real_vacuum_reclaim_hold`) check that the header page, the home page, and the forward page can be latched while the reclaim is held.
- **Test compile fix.** The OOS unit test now builds again after CBRD-27761 added a `bestspace` argument to `heap_alloc_new_pages`.

No log record type, record content, or record order changes. Only the point where vacuum drops its page latches moves.

## Confirmed findings

None.

## Safety facts

| ID | Fact | Owner | Evidence | Level |
|---|---|---|---|---|
| S1 | The release runs only after `LOG_SYSOP_START_POSTPONE` has an LSA. `prior_lsa_next_record_internal` assigns the LSA and sets `TRAN_UNACTIVE_TOPOPE_COMMITTED_WITH_POSTPONE` under `prior_lsa_mutex` (`log_append.cpp:1485-1504`). Any record another transaction logs after taking the released latch therefore has a larger LSA. If the append fails, the state is unchanged and the release waits for `LOG_SYSOP_END`, as before the PR. | recovery, concurrency | `log_manager.c:8674-8681`, `log_append.cpp:1503` | 3 |
| S2 | Nothing rolls the sysop back after `LOG_SYSOP_START_POSTPONE`. `log_sysop_commit_internal` has no abort path, and `log_rollback` stops at START_POSTPONE (`log_manager.c:8427-8431`). A reclaim failure calls `oos_reclaim_fail_stop`, which flushes `sysop_start_postpone_lsa` before the fatal stop (`oos_file.cpp:4142-4147`). Restart finishes the postpones (`log_recovery_finish_sysop_postpone`, `log_recovery.c:4532-4631`). | recovery | source path | 3 |
| S3 | WAL orders another transaction's reuse after START_POSTPONE. A page flush calls `logpb_flush_log_for_wal(page LSA)` (`page_buffer.c:11777`), which drains the prior list in order (`log_page_buffer.c:4091-4094`). If START_POSTPONE is not durable at a crash, the other transaction's change is not durable either. Restart undo then writes the record back into an empty slot. | recovery | source path; TLA+ (below) | 3–4 |
| S4 | The reclaim and its restart rerun never read or latch the heap slot. `log_execute_run_postpone` fixes no page for `RVOOS_RECLAIM_POSTPONE`. Vacuum's intent names `oos_vfid` with flags `0` (`vacuum_oos.cpp:194`), so neither the heap-header lookup nor the `owner_oid` diagnostics run. | recovery, concurrency | `oos_file.cpp:4254-4361` | 2–3 |
| S5 | At the release point no unlogged page change exists. Pending bulk slots were logged before the sysop (`vacuum.c:2633`), both pages are dirty, and bestspace feedback precedes the release (`vacuum.c:2704`, `:2784`). | systems | source | 2 |
| S6 | `helper->record`, `forward_recdes`, and `mvcc_header` are COPY buffers, so nothing points into an unfixed page. | systems, concurrency | `vacuum.c:2090`, `:2171`, `:2294` | 2 |
| S7 | The re-fix cannot deadlock: the worker holds no latch between the release and the re-fix. A vacuum worker waits without a time limit (`log_tran_table.c:1710`). | concurrency | source | 2 |
| S8 | Vacuum's sysop is top-level on a system tdes: `vacuum.c` asserts `!is_under_sysop` around `vacuum_heap`. It is not replicated, because `log_append_repl_info` runs only for active worker transactions. | recovery | `vacuum.c:4000-4016`, `log_manager.c:4175` | 2 |
| S9 | A user MVCC op on the page during the window moves the page vacuum status from ONCE to UNKNOWN, which is conservative. UNKNOWN returns to ONCE only once `max_mvccid` is vacuumed, which cannot happen while this block is unfinished (`heap_file.c:32749-32775`). The status and record count are re-read under the new latch. Online compactdb cannot remove the page in the window for the same reason (`heap_file.c:6627-6633`). | concurrency, coordinator | source | 2–3 |
| S10 | DROP TABLE cannot destroy the file during the window: `vacuum_notify_all_workers_dropped_file` waits for every executing worker (`vacuum.c:6802-6837`). | concurrency, systems | source | 2 |

**HA.** Not applicable. The diff changes no append call, and the vacuum transaction's record content and order are unchanged. The only new observable effect is that another transaction's records for the same page can now fall between vacuum's START_POSTPONE and END. No consumer interprets that physical interleaving: applylogdb reads only replication, commit and abort records, and per-page LSA order is preserved.

## Checks run

| Check | Revision / config | Result | Artifact (review run dir) |
|---|---|---|---|
| Debug build and install: `just configure-build-and-install` | head, `debug_gcc`, isolated per-worktree install | exit 0, no warnings in the changed files | `reviewer-systems/evidence/ev/build1.log` |
| `ctest --no-tests=error -R '^test_oos_real_vacuum_reclaim_hold$' -V` | head | 2/2 OK | `reviewer-systems/evidence/ev/ctest_hold_verbose.log` |
| Coordinator replay of the same ctest | head | First attempt: exit 8, `boot_restart_server failed: -173`. `CUBRID_DATABASES` was not exported (environment). With the reviewer's exports: exit 0, 2/2 OK (114 ms, 333 ms) | `coordinator/ctest-reclaim-hold-replay*.txt` |
| `ctest -R 'oos.*vacuum'` | head | 11/11 pass | `reviewer-systems/evidence/ev/ctest_vacuum_all.log` |
| `--repeat until-fail:10` on reclaim_hold | head, load average 20–30 | 10/10 pass | `reviewer-systems/evidence/ev/ctest_hold_repeat10.log` |
| Full `ctest` | head | 80/83 pass. The 3 timeouts (`test_oos_concurrent_insert_1/2/3`) were environmental: `cub_master: Cannot bind local address... Address already in use`, port 1523 held by another user process. Not attributed to the PR. | `reviewer-systems/evidence/ev/ctest_full.log` |
| "Fails before the fix" | head plus the old latch hold emulated in `vacuum_heap_commit_oos_sysop` (no-op release, unfix after commit) in a disposable worktree | Case 1 fails: `header_free` false. Case 2 fails: `home_free` false. The base commit itself cannot build the new tests (new hook and signature). | `reviewer-systems/evidence/ev/ctest_hold_baseline_emulation3.log`, `baseline_emulation_test2.log` |
| Release `-O2 -DNDEBUG -Werror -DCUBRID_UNIT_TEST_ENABLED` compile of the four changed sources | head, SA_MODE and SERVER_MODE | rc 0, no warnings | `reviewer-systems/evidence/ev/rel_compile.log` |
| TLA+ `cubrid-verify-vacuum-slot-undo`, installed model | head | `OUT OF SYNC` (exit 2). The model has no START_POSTPONE release point. | `reviewer-recovery/evidence/vacuum-slot-undo-check.txt` |
| Same model extended with `after_start_postpone` (scratch copy) | base shape, release set to the PR's point for home, relocation and forward | 5/5 properties PASS, 18,890 distinct states | `reviewer-recovery/evidence/tlc-pr-shape.txt` |
| Negative control: release at `after_oos_delete` | same | `HomeSlotUndoFindsEmptySlot` and `ForwardSlotUndoFindsEmptySlot` FAIL in 11 steps (INSERT takes the slot, crash, restart undo overwrites it) | `reviewer-recovery/evidence/tlc-neg-control.txt` |
| `cubrid-tc-rules-check --repo ~/gh/cubrid-testcases/develop --pr 8964 --base origin/develop --fetch` | `origin/tc/pr-8964` `4ddc5cb713` vs merge base `8cb80a6046` | exit 0, `PASS: 0 error(s), 0 warning(s), 0 waived, 0 TC file(s) checked, 0 skipped` | `coordinator/tc-rules-check.txt` |

The TLA+ model treats a log record as durable when it is written. The window in which START_POSTPONE is appended but not yet durable is covered by S3's source argument (level 3), not by the model.

## Linked TC PRs

Both `tc/pr-8964` PRs carry no change: `git diff origin/develop...origin/tc/pr-8964` lists 0 files in `CUBRID/cubrid-testcases` and in `CUBRID/cubrid-testcases-private-ex`. The checker output is above.

The rulebooks were read before this judgment: `AGENTS.md`, `sql/AGENTS.md`, `sql/rules/*.md`, and `shell/AGENTS.md` with `shell/rules/*.md`.
- **SQL TC.** The bug is a latch held across an OOS reclaim, so an INSERT waits for vacuum. A SQL TC cannot pause vacuum inside the reclaim, and its output would be the same with or without the fix.
- **Shell TC.** The shell rulebook sends checks on elapsed time to `shell_perf`. A state-based shell TC would also need the reclaim held at a known point.
- **Unit test instead.** The engine PR's ctest uses a unit-test hook to hold the reclaim. The fail-before and pass-after evidence above shows it exercises the bug path.

There is no label, Coverage line, placement, or known-wrong-result question to judge, and no rulebook breach. As personal policy requires, both TC PRs stay open until `/cubrid-pr-merge`.

## Unverified risks

### R-1: the home-page re-fix does not tolerate a page deallocated during the release window (source-only, low impact)

- **Location:** [`vacuum.c:2867`](https://github.com/CUBRID/cubrid/blob/13caf84f897153a8956efa6995de523ec6f6955f/src/query/vacuum.c#L2867), `pgbuf_fix (..., OLD_PAGE, ...)` in `vacuum_heap_commit_oos_sysop`. Reported independently by the concurrency reviewer (C1) and the systems reviewer (SS-2).
- **Schedule.** P is a non-header page.
  1. Worker A reruns an interrupted block (`was_interrupted`) after a crash or an OOS deferral.
  2. A removes the last record r of P, which has OOS values, and releases P at START_POSTPONE.
  3. Worker B runs the newer block that holds r's delete, with status ONCE and not interrupted.
  4. While A is still in the reclaim, B finds the slot gone, sets the status to NONE, and `heap_remove_page_on_vacuum` deallocates P. B's checks for waiters and for prevent-dealloc pass, because A is not waiting on P.
  5. A's re-fix reaches the `PAGE_UNKNOWN` branch of `pgbuf_fix` (`page_buffer.c:2589-2610`).
- **Debug build:** `assert (false)` aborts the server.
- **Release build:** `ER_PB_BAD_PAGEID`. `vacuum_heap_page` reaches `assert_release (false)` and `goto end`, and `vacuum_heap` logs the error, clears it, and continues (`vacuum.c:1630-1646`). The removal and the reclaim are already final. The skipped empty-page fast path loses nothing, because emptied OOS pages stay in the file's emptied-page set and are reclaimed at the next growth (`oos_file.cpp:1290-1300`).
- **Before the PR:** A held P through the reclaim and the status check, so B ran afterwards.
- **Pre-existing pattern:** the same plain re-fix pattern already exists at four other unlatch and re-fix sites in `vacuum.c` (the yield path and three `vacuum_heap_prepare_record` paths). The new path widens the window to the whole reclaim and places it right after a removal that can empty the page.
- **Header page:** not exposed. Its status is always UNKNOWN and it is never removed (`heap_file.c:3915-3919`, `:32958-32962`). The PR's target scenario is therefore unaffected.
- **Classification:** reachability needs an interrupted rerun, a concurrent job on the same page, and a page left empty. The release impact is one logged error. Not material; non-blocking.
- **Suggested hardening:** re-fix with `pgbuf_fix_if_not_deallocated` (as the first fix in `was_interrupted` mode does, `vacuum.c:1733`), and let `vacuum_heap_page` treat `NULL` without an error as "page gone" before its status check.
- **Cheapest decisive check (optional):** a `OosRealVacuumReclaimHold` case that removes the held page from the test thread with `heap_remove_page_on_vacuum` while the reclaim is paused. It checks that `vacuum_heap_page` returns `NO_ERROR`.

## Minor findings (non-blocking)

1. **R-1 hardening.** See above.
2. **RCV-1. The API comment overstates its guarantee** ([`log_manager.c:4227-4231`](https://github.com/CUBRID/cubrid/blob/13caf84f897153a8956efa6995de523ec6f6955f/src/transaction/log_manager.c#L4227), `log_manager.h:222`).
   - The comment says "Neither an abort nor restart recovery rolls a system operation back once its LOG_SYSOP_START_POSTPONE is appended".
   - Restart does roll it back when the record is appended but not yet durable. Safety then rests on WAL ordering of every later change that is logged.
   - That argument covers page latches whose reuse is logged. It does not cover non-page resources such as locks.
   - Suggest saying so and limiting `release_func` to such latches. There is no impact on the only current caller.
3. **SS-3. Tests cover the latch only.**
   - The new tests check that the pages can be latched during the hold. They do not reuse the freed slot or space during the hold: the test heap is not reusable, and the INSERT goes to a newly allocated page.
   - They do not exercise the no-postpone release after `LOG_SYSOP_END`.
   - The slot-reuse safety rests on the TLA+ model and on S1–S3.
4. **Stale comment.** At `vacuum.c:2701-2703`, "in SA mode the commit can run a checkpoint, which flushes this latched page" no longer describes the OOS path, where the page is released before the commit ends. The required order still holds: feedback comes before the release.
5. **Heavy include.** `vacuum_oos.hpp` now includes all of `log_manager.h` only for the `LOG_SYSOP_RELEASE_FUNC` typedef. There is no include cycle.
6. **SS-1. Error after a committed sysop.** A re-fix error, for example `ER_INTERRUPTED` at shutdown, now arrives after the sysop is final. `vacuum_heap_page` handles it like the sibling re-fix sites. Optionally note in `vacuum_heap_commit_oos_sysop` that the removal is already final on that error path.

## Dropped candidates

| Reviewer | Candidate | Disposition |
|---|---|---|
| recovery | Unlogged page changes (`spage_reclaim`, compaction) bypass WAL | Disproven: `spage_insert_for_recovery` handles an empty or trailing slot, and these take no slot. |
| recovery | Nested sysop or abortable outer transaction undoes the committed sysop after release | Disproven for current callers. Vacuum is top-level. The second caller, `heap_vacuum_all_objects`, holds the page through its own watcher and the class SCH_M lock. |
| recovery | Online compactdb deallocates the home page in the window | Disproven by the coordinator: `xheap_reclaim_addresses` removes a page only if `vacuum_is_mvccid_vacuumed(max_mvccid)` (`heap_file.c:6629-6631`), which is false while this block is unfinished. |
| concurrency | Stale helper state after re-fix; heap-header page dealloc; DROP during window; deadlock on re-fix | Disproven (S6, S7, S10; header page never removed). |
| concurrency | ONCE→UNKNOWN status left by a user op in the window | Not a defect: conservative, same state as if the user op came first. |
| systems | Jump-over-initialization in C-as-C++; `STATIC_INLINE` order; hook guards; SA/SERVER compile | Disproven by debug and release `-Werror` builds. |
| systems | Emptied OOS pages leak when the fast path is skipped | Disproven: the per-file emptied-page set reclaims them at the next growth. |

## Coverage and limits

- Full table: [code-review-coverage.md](code-review-coverage.md).
- Every changed path has an owner with a terminal result.
- Shared question Q1 went to two seats, recovery (opus) and concurrency (sonnet), with identical scope. Each concluded independently that it is safe.
- **Not run:** a runtime crash test between the release and the START_POSTPONE flush (covered by the source argument and the model's abstraction); a performance measurement of the extra latch round trip per OOS row removal (no regression is claimed); the R-1 probe; the full ctest suite with port 1523 free.
- The TLA+ result comes from a scratch extension of the skill model. The installed model reports `OUT OF SYNC` for this head until the skill learns the new release point.

## Budget

- **Mode:** bounded, with no user budget. No hard cap was enforced, and the targets were prompt targets.
- **Agents:** 3 reviewers, with no retries.
  - recovery: opus, about 13 minutes of wall time.
  - concurrency: sonnet, about 10 minutes.
  - systems: sonnet, about 28 minutes including two builds.
- **Coordinator:** adjudication, one ctest replay (two attempts), the TC rules check, and publication.
- **Usage:** per-agent token counts reported by the harness were about 279k (recovery), 277k (concurrency), and 334k (systems). Coordinator usage and account-level telemetry are unknown. Every reviewer stopped within its time target.
