# Code review: CUBRID/cubrid#9025 and CUBRID/cubrid-testcases-private-ex#5549 (CBRD-28529)

This was the first full review of the engine PR and its testcase PR. The question was whether a victim-flush round can safely continue past a candidate whose flush failed. The change makes it do so instead of ending the round, and the TC is meant to show the difference.

**Result:** no confirmed defects in either PR.

- **The engine change is safe.** The coordinator ran both the PR's TC and a stronger probe on a debug build of the head. In the probe, two pages failed in every round. Each round still flushed the later candidates, and nothing tripped a mutex-leak check or assertion. The data was intact after a restart (`checkdb` rc 0).
- **The TC is valid.** It passes on CI at exactly the reviewed pair of engine and TC heads, and it passed locally 3/3.
- **Notes:** a few non-blocking P3 notes remain, below. They include one rulebook item for the TC PR: it must be renamed before it merges.

## Snapshot

| | Engine PR | TC PR |
|---|---|---|
| PR | [CUBRID/cubrid#9025](https://github.com/CUBRID/cubrid/pull/9025), author hornetmj | [CUBRID/cubrid-testcases-private-ex#5549](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/5549), opened by cubrid-tc-sync-bot, content by hornetmj |
| Base branch | `develop` (tip `6ec6ac955c53ef60bc93dac01907b5c3b8285a99` at review time) | `develop` |
| Merge base | `8196f6307f517de303b98007921653500100b7e8` | `9ea3b09103faa70ddf3d0a414698e5a4e561095e` |
| Head | `b80e9c67fb0eade11bf74245fe4ea49740c06c31` | `b98b5e859405ab17d49265b7d6e397ec310a3627` |
| Comparison | `git diff 8196f6307f51… b80e9c67fb0e…` | `git diff 9ea3b09103fa… b98b5e859405…` |
| Size | `src/storage/page_buffer.c` +23/−9 | `shell/_06_issues/_26_2h/cbrd_28529/cases/cbrd_28529.sh` +209 (new) |
| Patch sha256 | `4ab6854b…01cc` | `9ed5afee…ec76e` |

- **Reviewed:** 2026-12-12 KST.
- **Head recheck:** both heads were rechecked just before publication and had not moved.

## Verdict

| PR | Verdict | Confirmed findings | Follow-up review required |
|---|---|---|---|
| #9025 (engine) | `no-confirmed-findings` | none (P3 notes E-N1, E-N2) | **no**: all assigned coverage is complete, and the material safety facts were run against the head build |
| #5549 (TC) | `no-confirmed-findings` | none (P3 notes T-N1 to T-N5) | **no**: T-N1 is a PR-title step required before merge, not a script defect |

## What changed and why it is safe

### The change
Before the change, `pgbuf_flush_victim_candidates` jumped with `goto end` when any candidate's flush (`pgbuf_flush_page_and_neighbors_fb` or `pgbuf_bcb_flush_with_wal`) failed. The rest of the round was dropped.

A page whose write keeps failing goes back to dirty. With `data_buffer_sequential_victim_flush=yes` (the default), candidates are sorted by VPID, so a failing page with a low VPID ended every round at the same point. No victim was freed, and threads waiting for a BCB failed after 300 s.

The head changes the loop:
- It keeps the first error and counts the failed candidates.
- It adds the pages the neighbor flush did write, even on error ([page_buffer.c:4583-4605](https://github.com/CUBRID/cubrid/blob/b80e9c67fb0eade11bf74245fe4ea49740c06c31/src/storage/page_buffer.c#L4583-L4605)).
- It continues with the next candidate.
- It returns the first error ([L4670](https://github.com/CUBRID/cubrid/blob/b80e9c67fb0eade11bf74245fe4ea49740c06c31/src/storage/page_buffer.c#L4670)).

The rest of the flush code already handles errors this way: the neighbor-batch flush (`save_first_error`), `pgbuf_flush_all_helper` and `pgbuf_flush_seq_list` skip a failed page and go on. This loop was the only place that dropped a whole round.

### Safety facts

| # | Safety fact | Source (head) | Owner(s) | Evidence |
|---|---|---|---|---|
| SF1 | After a failed flush, no BCB mutex stays held when the loop moves on. Each error return of `pgbuf_bcb_flush_with_wal` reports its lock state through `is_bcb_locked`, and the caller unlocks (4579-4582). `pgbuf_flush_page_and_neighbors_fb` returns only after unlocking. | `pgbuf_bcb_flush_with_wal` 11685, 11727-11771, 11836-11849; neighbor path 12774, 12859-12944, 12968-12973, 13017 | both engine reviewers (shared Q1) | L3 from source, and **L4** from the debug-build probe: 117 rounds with 2 failed candidates each, no `PGBUF_BCB_CHECK_MUTEX_LEAKS` (4416) failure or other abort |
| SF2 | A failed write returns the BCB to its state before the flush: dirty again, FLUSHING cleared, `oldest_unflush_lsa` restored, flush waiters woken. It is then an ordinary dirty candidate. | 11836-11849, `pgbuf_bcb_mark_was_not_flushed` | both | L3, and **L4**: with injection stopped, both pages were written at shutdown; after restart the updated rows read back `'y'` and `checkdb` returned 0 |
| SF3 | The neighbor scratch state (`pgbuf_Flush_helper`) is reset on each call, so a failed call leaves nothing stale for the next candidate. | 12766-12768 | both | L3 |
| SF4 | WAL holds for a page tried again in the same round: `pgbuf_bcb_flush_with_wal` forces the log up to the page's restored `oldest_unflush_lsa` before every write. | 11773-11777; neighbor batch ~12983 | both | L3 |
| SF5 | `total_flushed_count` is correct. `flushed_pages` starts at 0 in each iteration (4529). The neighbor path reports only pages it did write (`written_pages`). A single-page failure counts 0. Nothing is counted twice. | 4529, 4583, 4586, 12990-13014 | both | L3, and L4 for the round logs (e.g. "flush 32 pages … num_failed_candidates = 2") |
| SF6 | The `end:` repeat path and its `assert (LSA_LT …)` cannot be newly reached: `count_need_wal == victim_count` means no flush was attempted, so no error happened in that pass. | 4632-4646 | both | L3 |
| SF7 | Returning the first error instead of the latest one changes nothing: both callers ignore the return value. | `pgbuf_wakeup_page_flush_daemon` 12614; page-flush daemon task 18256 | concurrency/recovery | L3 (complete caller list) |
| SF8 | No new interleaving for threads waiting for a victim. A BCB is handed on (`flushed_bcbs->produce`) only after a successful flush, and `is_flushing_victims` is cleared on every exit (4650). | 11854, 4650 | concurrency/recovery | L3 |
| SF9 | A BCB left FLUSHING by the TDE or DWB-slot failure paths (CBRD-27262, before this change) is not tried again in the round. The candidate check, the neighbor collection and `pgbuf_flush_neighbor_safe` all skip FLUSHING BCBs. | 4538, 12857, 13082 | both | L3 |
| SF10 | HA: not applicable. The change only alters which pages the flush thread tries to write and how it counts them. It writes no log records, leaves LSAs and replication structures alone, and the same code runs on master and slave. | – | concurrency/recovery | L3 |

**Other checks:**
- **Formatting:** GNU indent 2.2.11 (`-l120 -lc120`) leaves the head file unchanged, and `git diff --check` is clean.
- **Compiler warnings:** the debug build (`debug_gcc`) shows no new warning in `page_buffer.c`.
- **Static analysis:** `cubrid-static-check` reports 0 new findings from cppcheck, clang-tidy and CPD. Complexity of `pgbuf_flush_victim_candidates` goes from 46 to 48 (CCN), below the flag threshold.

## Non-blocking notes

### Engine (#9025)
- **E-N1 (P3, failure-mode cost).** When every write to a volume fails, a round now goes through all candidates instead of stopping at the first. Failed pages go back to dirty and can come up again as neighbors of later candidates. The failed-write count per round (and the `ER_IO_WRITE` lines, plus `syslog(LOG_ALERT)` on ENOSPC with DWB off) can therefore reach about V×N: V candidates, N = `data_buffer_neighbor_flush_pages`. The PR's Remarks say it scales with "the number of candidates", which understates it by up to N.
  - The daemon's busy loop (no sleep while threads wait for victims) is the same as before the change.
  - This applies only to failure modes: DWB off, temporary volumes, SA mode, or DWB slot errors. In the default configuration, persistent-volume write errors surface in `dwb_flush_block`, which this PR does not touch.
  - Optional bound, the author's choice: set `*stop = true` when `total_flushed_count == 0 && num_failed_candidates > 0`.
  - Source argument (L3), not measured.
- **E-N2 (P3, comment accuracy).** The new comment says the neighbor flush "reports the pages it wrote even when one of them failed". That holds for the batch path only. The single-page error return of `pgbuf_flush_page_and_neighbors_fb` ([12968-12973](https://github.com/CUBRID/cubrid/blob/b80e9c67fb0eade11bf74245fe4ea49740c06c31/src/storage/page_buffer.c#L12968-L12973)) never writes `*flushed_pages`. The value is 0 only because the caller sets it to 0 (4529), which the patch now relies on.
  - Fix: set `*flushed_pages = 0;` on entry, or reword the comment.

### TC (#5549)
- **T-N1 (P3, rulebook step before merge).** The PR keeps the sync bot's default title `[CBRD-28529] Draft: TC changes for PR CUBRID/cubrid#9025`, and line 1 of its body is not the Jira link.
  - `shell/AGENTS.md` ("The PR" section) requires both, and requires replacing the default title **before the TC PR merges**, because the squash commit takes the PR title.
  - Example title: `[CBRD-28529] Add a shell TC for a victim flush round that goes on past a page whose write keeps failing`.
  - This is a merge-time step, not a script defect, so it does not block approval.
- **T-N2 (P3, robustness).** The setup check needs `injected >= 2`. Observed counts with the fix were 2-145 (author), 116 (local debug, this review), and passing CI.
  - A run with a single injection would fail closed (false NOK, never a false OK).
  - If release-build runs ever show 1, consider `>= 1` together with the `werr` check.
- **T-N3 (P3, environment).** The TC needs gdb, ptrace and an unstripped `libcubrid.so`. It aborts NOK if gdb cannot run.
  - It runs on the CI pod; it passed there, and the merged `cbrd_28375` has the same dependency.
  - QA VM daily has not been confirmed.
- **T-N4 (P3, diagnosability).** The TC reads only `Header_page_id`, but the breakpoint assumes volume 0. Parsing `Volume_id` from `SHOW HEAP HEADER` and aborting unless it is 0 would make a misplaced heap fail with a clear reason.
- **T-N5 (P3, environment).** The write-error grep matches the en_US message text, so under another message locale it fails closed.

## Pre-existing risks found while tracing (not caused by this PR)

These are not attributed to #9025, and the PR does not need to fix them. A later duplicate search (2026-12-12) found that P-1 and P-2 are already tracked, so no new issue was filed.

- **P-1 (recovery): a failed victim write can let the checkpoint redo LSA pass an unflushed change. Already tracked as [CBRD-28527](https://jira.cubrid.org/browse/CBRD-28527)** (Analysis), which reproduces it with gdb on guava and 11.4.7: after a restart, the committed value is lost.
  - While a victim write is in flight, the BCB's dirty flag is cleared (11730) and `oldest_unflush_lsa` is NULL (11768).
  - Checkpoint collection skips non-dirty BCBs (4746-4752), so the page does not lower `smallest_lsa`.
  - If the write then fails, an older `oldest_unflush_lsa` is restored (11840), which may be below the new checkpoint's redo LSA.
  - **Effects:** a crash before the next successful flush could skip redo for that change. A debug build would hit `assert (false)` at 4767 on the next checkpoint.
  - **Relation to #9025:** the same window exists on the base. This PR only means more failing candidates reach a write in each round. Related: [CBRD-28526](https://jira.cubrid.org/browse/CBRD-28526) (checkpoint counts a failed waited-for flush as success).
  - **Coordinator probe (2026-12-12, inconclusive):** in a debug-build probe on head `b80e9c67fb`, the victim flush did not write the target page before the checkpoint. The first held write came from the checkpoint's own flush, which is the CBRD-28526 path rather than the P-1 window. The value after restart was `'y'`. CBRD-28527's reproduction stands as the evidence.
- **P-2 (WAL, L3).** If a page that was clean when its flush began is modified by a concurrent writer during the write, and the write then fails, the restore at 11840 writes NULL over that writer's `oldest_unflush_lsa`. `data_buffer_neighbor_flush_nondirty=no` (the default) narrows this case. The race is the same as [CBRD-28528](https://jira.cubrid.org/browse/CBRD-28528): the unlocked first-LSA set in `pgbuf_set_lsa` against the failure restore. That issue's goal, keeping the earlier LSA in the BCB, also covers this NULL-restore variant.
- **P-3 (CBRD-27262).** TDE encryption or DWB-slot failures leave the BCB FLUSHING and not dirty (11740-11757). The PR's Remarks say this already: the change reaches the same set of stuck BCBs sooner.
- **P-4 (cosmetic).** Three `UINT64` counters are printed with `%d` in the end-of-round debug log. This is undefined behavior but harmless on LP64.

## Coverage and verification

The coverage table is in [pr-9025-review-coverage.md](pr-9025-review-coverage.md).

### Checks run

| Check | Revision / config | Result |
|---|---|---|
| Local build: `CMAKE_BUILD_PARALLEL_LEVEL=8 just configure-build-and-install` (preset `debug_gcc`) | engine `b80e9c67fb0e`; 251 GiB RAM, 200 GiB available before start | rc 0 |
| `cubrid-static-check 8196f6307f51 b80e9c67fb0e` | head compile DB | 0 new findings; CCN 46→48 |
| CI evidence (`cubrid-tcc history cbrd_28529`) | run [48037634145](https://github.com/CUBRID/cubrid/actions/runs/48037634145), engine `b80e9c67fb0e` + TC `b98b5e859405`, optdebug | `cbrd_28529` **PASS** |
| CI suites for head (`cubrid-ci status 9025`) | run 48037634145 | build debug/release, test_medium, test_sql, code-style, cppcheck: pass. test_shell: 4 failures. test_sql_by_cci: fails, attributed by the author to develop `fbe655f64` (cubrid-cci update), not to this PR (not re-verified here). Check TC PRs: the TC merge gate. |
| `cubrid-tc-health pr 9025` | – | all 4 shell failures unrelated to the PR: `bug_bts_14565`, `apis_1125` and `cbrd_27287` are strict flaky; `cbrd_27239_roundtrip` is an untriaged failure repeated across 77 PRs |
| Focused native run of `cbrd_28529` (`cubrid-test-shell-run`, contained testkit) | engine head debug build, TC head | **OK 3/3** (setup, load, server). `testkit-focused verify` passes. 116 injections, 232 write-error lines, loads 13 s and 27 s, rc 0 |
| Probe (coordinator variant of the TC): two failing pages (t at 5313, t2 at 5441, more than 16 pages apart), `log_pgbuf_victim_flush=yes`, then restart, read-back and `checkdb` | engine head debug build | **OK 4/4.** Each of 117 rounds had `num_failed_candidates = 2` and still flushed later candidates (e.g. "flush 32 pages … victim_count = 22 … num_failed_candidates = 2"). No assertion or mutex-leak abort. Both updated rows durable after restart, `big` = 600000, `checkdb` rc 0 |
| `cubrid-tc-rules-check --branch b98b5e8594… --base 9ea3b09103…` | TC head | PASS. Shell rules are not implemented, so the case was skipped: format only |

### Not run, and limits

- **Base (without-fix) NOK.** Not reproduced locally; that would need a second build. The author reports base `d921abce9` NOK (optdebug 2/2, release 1/1). The TC reviewer confirmed from source that the injected page fails on the victim path and that its neighbor batch has nothing else to write.
- **Release build.** Not run locally. CI ran optdebug, and the author reports release runs OK 2/2.
- **TDE-failure path.** Not exercised. It is pre-existing CBRD-27262.
- **HA, SA mode, whole-volume failure magnitude (E-N1).** Not run.
- **P-1 and P-2.** Remain source-only.

## Budget

- **Mode:** bounded. No hard cap was enforced, and the user set no absolute budget.
- **Reviewers:** 3, as Claude Code general-purpose subagents:
  - concurrency/recovery (opus), about 22 min
  - systems/storage (sonnet), about 22 min
  - TC (opus), about 22 min
- **Shared question Q1** went to both engine reviewers, who answered it independently. Both said yes at L3. The coordinator's probe then raised it to L4.
- **Coordinator time:** build (about 3.5 min at `-j8`), two focused runs (about 1 min each), static check, CI evidence.
- **Usage:** per-agent token use is shown only by the harness (about 115k, 202k and 149k subagent tokens). Account-level usage is unknown. No retries or extra agents were used.
