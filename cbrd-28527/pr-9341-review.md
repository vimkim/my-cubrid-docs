# Code review: CUBRID/cubrid#9341 and CUBRID/cubrid-testcases-private-ex#5957 (CBRD-28527)

This was a full review of the engine fix and its paired shell TC. There were two questions. Does a finished checkpoint now start redo early enough for a page that another thread is flushing? Does the TC prove that reliably?

**Result**

- **Engine #9341: no confirmed defect.** The fix works. With the fix, the committed value survived every run that reached the crash. With only the fix disabled, the value was lost every time.
- **TC #5957: changes required (T-1, P2).** When the TC reaches its crash it separates fixed from unfixed correctly. But step 1 fails at random on a correct engine: 2 of 6 local runs under CI-like conditions, and the PR's own CI run. Two extra server parameters fixed this in our runs.
- **Merge order matters.** The bot merges the TC PR when the engine PR merges. Fix T-1 before merging #9341, or the random failure lands on `develop`.

## Snapshot

| | Engine PR | TC PR |
|---|---|---|
| PR | [CUBRID/cubrid#9341](https://github.com/CUBRID/cubrid/pull/9341), author InChiJun | [CUBRID/cubrid-testcases-private-ex#5957](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/5957), opened by cubrid-tc-sync-bot, content by InChiJun |
| Base = merge base | `08e7bc476669967d0b52b5831caf1f7d0c435cce` | `dcad81519472b1910539a5e8e763d9d0e6933b70` |
| Head | `d301a2d061057fd493f5b4e2f4f8ac2ec3a4ad97` | `61e554f4bf3b694035dd6a105ac426ecf4e93d57` |
| Size | 3 files, +116/−2 | 1 new file, +276 |
| Patch sha256 | `b32b48451c77dc45ab8053596e346fd0e3fea406a018a29411caff8f35b0e99f` | `f950ca982aa9e17930444a94af31ef6fc1be65686f6112e4dd3fb12b69d1752b` |

Reviewed 2026-12-22 KST. The comparison is `git diff <base> <head>` for each PR.

## Verdict

| PR | Verdict | Confirmed findings | Follow-up review required |
|---|---|---|---|
| #9341 (engine) | `no-confirmed-findings` | none (notes E-N1 to E-N4) | **no** |
| #5957 (TC) | `changes-required` | T-1 (P2), T-2 (P3), T-3 (P3) | **yes**: re-review after T-1 is fixed |

## Engine #9341

### The change

A flush clears the page's dirty flag and takes `oldest_unflush_lsa` out of the BCB before it writes. A checkpoint that visited the BCB at that moment saw a clean page and skipped it. If the write never landed, redo started after the page's oldest change and the committed change was lost.

The head keeps a copy in a new BCB field, `flushing_lsa`. `pgbuf_chkpt_fold_flushing_lsa` lowers the checkpoint's redo LSA to that value while the BCB is FLUSHING. It is called in three places: the [collection loop](https://github.com/CUBRID/cubrid/blob/d301a2d061057fd493f5b4e2f4f8ac2ec3a4ad97/src/storage/page_buffer.c#L4873), the [start of each page in `pgbuf_flush_seq_list`](https://github.com/CUBRID/cubrid/blob/d301a2d061057fd493f5b4e2f4f8ac2ec3a4ad97/src/storage/page_buffer.c#L5162-L5166), and [after that page's flush](https://github.com/CUBRID/cubrid/blob/d301a2d061057fd493f5b4e2f4f8ac2ec3a4ad97/src/storage/page_buffer.c#L5213-L5224).

### Safety facts

Evidence levels: 2 = source location, 3 = complete path argument, 5 = reproduced in a running database.

| # | Safety fact | Source (`page_buffer.c` unless named) | Level |
|---|---|---|---|
| SF1 | FLUSHING, the cleared dirty flag and `flushing_lsa` all change under one BCB mutex hold, so no reader sees FLUSHING with a stale value. A failure before the copy clears FLUSHING in the same hold. | [11930-11977](https://github.com/CUBRID/cubrid/blob/d301a2d061057fd493f5b4e2f4f8ac2ec3a4ad97/src/storage/page_buffer.c#L11930-L11977) | 3 |
| SF2 | A checkpoint that meets the page during the write starts redo no later than its oldest change (first fold). | 4873 | **5** |
| SF3 | The same holds when the flush starts after the page was collected (second fold). | 5162-5166 | **5** |
| SF4 | The same holds when a new flush starts while the checkpoint waited for an earlier one (third fold). The relock before it is correct on every path: no double lock, no leak. | 5213-5224 | 3, plus the author's gdb run on an older base |
| SF5 | The DWB-disabled retry keeps the oldest non-NULL LSA, in both the local variable and `flushing_lsa`. | 11967-11975, 12008-12016 | 3 |
| SF6 | A FLUSHING BCB cannot be victimized or given another page. Post-flush keeps FLUSHING until it processes the BCB, so the fold is only conservative there. | 262-272, 17045-17093 | 3 |
| SF7 | The redo LSA never exceeds the checkpoint LSA, because later values are filtered out. | 4779-4780; `log_page_buffer.c` 7602 | 3 |
| SF8 | Log archives needed by the lower redo LSA are kept: retention uses the smaller of `flushed_lsa_lower_bound` and the redo LSA. | `log_page_buffer.c` 7876 | 3 |
| SF9 | SA mode: a flush finishes before control returns, so the fold does nothing. HA: no log record or replication format changes. | – | 3 |

### Shared question

Can any schedule at head still miss an unwritten change, in both the dirty check and the new fold? Two reviewers answered independently.

- **Through the flushing window this PR targets: no.** Both reviewers agree.
- **Through older holes: yes.** They are listed under [pre-existing risks](#pre-existing-risks-not-caused-by-this-pr). Two are already tracked and declared out of scope by the author.

### Non-blocking notes

- **E-N1 (P3, cost not measured).** A *successful* write that is still in progress also lowers the redo LSA to that page's oldest change, which can be about one checkpoint interval old. Under a heavy write load this may happen often. Restart redo and archive retention can then grow by up to about one interval. It does not accumulate, and it is the price of not knowing the write's outcome. The PR says the start moves "a bit" earlier, which may understate it.
- **E-N2 (P3, hardening).** If an older hole already left a page with a change before the previous redo LSA, the fold can move redo back before it without raising `ER_LOG_CHECKPOINT_SKIP_INVALID_PAGE`. The existing check looks only at dirty pages. If that log archive is already gone, restart fails instead of silently losing the change. Reporting that error in the fold would make it visible. Source argument only.
- **E-N3 (P3, comment).** The comments on fault injection 100200 ([`fault_injection.h`](https://github.com/CUBRID/cubrid/blob/d301a2d061057fd493f5b4e2f4f8ac2ec3a4ad97/src/base/fault_injection.h#L74-L76) and `pgbuf_fi_hold_page_flush`) do not say that it works only with the double write buffer off. With the default configuration it never fires.
- **E-N4 (nit).** After the new relock, the `if (!locked_bcb)` block at [5234-5238](https://github.com/CUBRID/cubrid/blob/d301a2d061057fd493f5b4e2f4f8ac2ec3a4ad97/src/storage/page_buffer.c#L5234-L5238) can never run.

## TC #5957

### T-1 (P2, confirmed): step 1 fails at random on a correct engine

- **Where:** [`cbrd_28527.sh` 209-221](https://github.com/CUBRID/cubrid-testcases-private-ex/blob/61e554f4bf3b694035dd6a105ac426ecf4e93d57/shell/_40_guava/cbrd_28527/cases/cbrd_28527.sh#L209-L221), and the server parameters at 164-169.
- **What happens:** the TC scans `big` and expects the page flush thread to write the page of `t`. In some runs that never happens within 180 s. The TC then ends with `1. the page flush thread did not stop in the write of a heap page in 180 s`, before it tests anything.
- **Expected and actual:** on the fixed engine, all four checks should be OK in every run. Under CI-like conditions, 2 of 6 runs were NOK at check 1.
- **Impact:** after the merge, unrelated PRs get random shell failures. An engine that regresses can also stop at step 1, so check 4 never shows the regression.

This confirms [hornetmj's comment](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/5957#discussion_r4995544847). It also adds one result: **scanning longer is not enough.**

| TC version | Engine | Storage | Reached the hold | Check 4 |
|---|---|---|---|---|
| Unmodified | head | disk | 9 of 9 | OK 9 of 9 |
| Unmodified | head | RAM, 8 CPUs | **4 of 6** | OK 4 of 4 |
| Unmodified | head, CI run [50686061647](https://github.com/CUBRID/cubrid/actions/runs/50686061647) | CI pod | **0 of 1** | – |
| Scan repeated without a limit | head | disk | 1 of 1 | OK 1 of 1 |
| Scan repeated without a limit | head | RAM, 8 CPUs | **8 of 10** | OK 8 of 8 |
| **Two LRU parameters added** | head | RAM, 8 CPUs | **14 of 14** | OK 14 of 14 |

In the two unmodified runs that failed, the 10 scans ended within about 7 s and the TC then waited with nothing running. In the two unlimited-scan runs that failed, about 1,400 scans ran in 180 s and the page was still not written.

**Likely cause:** the buffer pool has several LRU lists, and the flush thread takes pages only from lists with a flush target. The page of `t` can sit in a list that the scan does not push. The issue's own reproduction script `t-chkpt-b.sh` avoids this by using one shared list, and its comment gives this reason. The runs fit this explanation, but we did not trace the lists directly.

**Suggested fix, tested:** add these next to `data_buffer_size=32M`.

```bash
change_db_parameter "num_private_chains=0"
change_db_parameter "num_LRU_chains=1"
```

With them, the TC with the fix disabled in the engine still failed at check 4, as it should (2 of 2). Please confirm with several CI runs as well.

### T-2 (P3): the TC is in the wrong directory

CBRD-28527 is a *Correct Error* issue. The [writing rules](https://github.com/CUBRID/cubrid-testcases-private-ex/blob/61e554f4bf3b694035dd6a105ac426ecf4e93d57/shell/rules/writing-rules.md) put such a TC under `_06_issues/_<yy>_<1|2>h/` even when the issue names a version. The path should be `shell/_06_issues/_26_2h/cbrd_28527/cases/cbrd_28527.sh`, not `shell/_40_guava/…`.

### T-3 (P3): two rule violations in the script

`cubrid-tc-rules-check` reports two errors:
- Line 38: `WINDOWS_NOT_SUPPORTED` must not be in a new TC. hornetmj also raised this.
- Line 58: `pkill` is not allowed. This `pkill -P` only stops the TC's own children, so it is safe, but the rule asks for `xkill_pid` on a saved PID.

It also warns about the fixed `sleep` loops, which should use `wait_until`.

### Testcase change checks

| Check | Result |
|---|---|
| Detects the original failure | Yes, when it gets past step 1. Unmodified TC on the engine without the fix: check 4 NOK, 3 of 3 (`holds [x], expected [y]`) |
| Covers all fold locations | Only the collection loop. The second fold was tested by our probe, the third only by the author's gdb run |
| Answer files changed | None |
| Moved out of `_25_unstable` | Not applicable |

## Pre-existing risks (not caused by this PR)

- **[CBRD-28526](https://jira.cubrid.org/browse/CBRD-28526), tracked.** The checkpoint counts a failed flush that it waited for as success. Both reviewers note that the new block at 5221-5224 already holds the mutex. Also folding a dirty page's `oldest_unflush_lsa` there would be a small fix for that issue.
- **[CBRD-28528](https://jira.cubrid.org/browse/CBRD-28528), tracked.** Restoring the LSA after a failed write can race with `pgbuf_set_lsa`.
- **PRE-1, not found in a short JIRA search, source argument only.** A writer appends its log record, then sets the page LSA in a separate step ([`log_manager.c` 2783-2794](https://github.com/CUBRID/cubrid/blob/d301a2d061057fd493f5b4e2f4f8ac2ec3a4ad97/src/transaction/log_manager.c#L2783-L2794)). If a checkpoint starts and scans the page between the two steps, it sees a clean page and starts redo after the change. The writer must stay stalled for that whole time. To check it, stop a writer between those lines with gdb, run a checkpoint, continue, and kill the server.
- **PRE-2, source argument only.** The failed-flush branch at 5240-5245 has no `flush_upto_lsa` limit, unlike the new fold.

## Checks run

All runs used contained cubrid-testkit with a `debug_gcc` build. The host was shared and busy (load 95-175 on 80 cores).

| Check | Result |
|---|---|
| Build of the head, `just configure-build-and-install` | rc 0 |
| Build without the fix: head with only `pgbuf_chkpt_fold_flushing_lsa` disabled, fault injection kept | rc 0 |
| Unmodified TC without the fix, on disk | Value lost 3 of 3. The unlimited-scan version: 2 of 2 |
| Second-fold probe: the checkpoint stops after collecting the page, the flush starts, then the checkpoint continues | With the fix: value kept. Without: value lost. The log shows 1 collected page and no redo LSA yet when the flush began. 1 run each |
| `cubrid-static-check` | 0 new findings |
| CI at the exact pair, run 50686061647 | Release and debug builds, sql, medium, sql_by_cci pass. Shell fails on `cbrd_28527` (T-1) and `with_dml_2`, which `cubrid-tc-health` lists as flaky across 10 PRs |
| `cubrid-tc-rules-check` on #5957 | 2 errors, 8 warnings (T-3) |

**Inconclusive attempts:** 12 early runs stopped before the TC started because of our setup (no initialized runtime, or an attempt directory the container could not see). They are not counted above.

**Not run:** the third fold, a real write failure (our runs killed the server during the write), a release build locally, the cost in E-N1, HA, and PRE-1 and PRE-2.

## Handoff for the TC re-review

1. Pin the new #5957 head and compare it with `61e554f4bf3b694035dd6a105ac426ecf4e93d57`.
2. T-1 is closed when the TC passes at least 8 runs with RAM-backed cases and 8 CPUs on the fixed engine, passes on CI, and still fails check 4 on an engine without the fix.
3. Check T-2 (path) and T-3 (rule check).
4. #9341 needs another review only if its head changes.

To resume: "Use cubrid-code-review to re-review CUBRID/cubrid-testcases-private-ex#5957 for T-1, T-2 and T-3 from this report."

## Budget

Bounded mode, with no hard cap enforced. Two reviewers ran as subagents: recovery and concurrency (opus, about 5 min, 264k tokens) and systems and storage (sonnet, about 5 min, 182k tokens). The coordinator reviewed the TC and ran every build and test. There was no independent second review of the TC. Total account usage is unknown.
