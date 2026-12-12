# Code review: CUBRID/cubrid#9107 and CUBRID/cubrid-testcases-private-ex#5662 (CBRD-28695)

Review goal: first full independent review (Batch 8 Unit 22) of the engine fix for leftover `_db_serial` index keys after a transaction drops hundreds of serials, plus a debug abort in the same commit. The review also covers its shell testcase.

**Most consequential result:** no confirmed defect in either PR. The release behavior change is one condition in `log_execute_run_postpone`. An exhaustive enumeration of postpone producers confirms that it changes only `RVBT_DELETE_OBJECT_POSTPONE`. The two assert relaxations are sound and debug-only. Two reviewers traced the crash rerun after a committed merge sysop independently, and both found it safe at source level.

## Verdict and follow-up

| Item | Engine #9107 | TC #5662 |
|---|---|---|
| Verdict | `no-confirmed-findings` | `no-confirmed-findings` |
| Confirmed findings | 0 (P0–P2: 0) | 0 (P0–P2: 0) |
| Non-blocking notes | 4 (P3, all pre-existing or coverage notes) | 8 (P3, style, hygiene, documentation) |
| Follow-up review required | **no** | **no** |
| Formal review | APPROVE | APPROVE |

Follow-up is not required for three reasons. Every material safety fact has a complete source-path argument (level 3). Both independent reviewers agree on the shared crash question. The PR author reports executed crash-injection results at the exact crash points (P1–P3, `crash-inject.sh` sha1 2da4d588dfab, attached to Jira); this review did not replay them. The remaining items are pre-existing behaviors that the author already discloses as out of scope.

## Pinned identity

| | Engine | TC |
|---|---|---|
| Repository | CUBRID/cubrid | CUBRID/cubrid-testcases-private-ex |
| PR | [#9107](https://github.com/CUBRID/cubrid/pull/9107), author `hornetmj` | [#5662](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/5662), `tc/pr-9107` (bot PR, commits by `hornetmj`) |
| Base (develop) | `76748341be88e7b585e39c0c1b7b50c9f3f20f8e` | `455686a718283d1b05748d493cc3aaf534e4a8ee` (merge base) |
| Head | `c8ace6340e46e4a1de561d2c6f7ca3cfc6b55d8e` | `aeb7b7f25e0bc06811103054643d4636f8d430ed` |
| Comparison | `git diff 76748341be88e7b585e39c0c1b7b50c9f3f20f8e c8ace6340e46e4a1de561d2c6f7ca3cfc6b55d8e` | `git diff 455686a718283d1b05748d493cc3aaf534e4a8ee aeb7b7f25e0bc06811103054643d4636f8d430ed` |
| Patch sha256 | `eec4c2ea587d4d1773d76b13ec9c01311b808467dc5de30ecc027a94dedb9781` | `894f03ef23f94e508678591f9ce4a3b63814d36a4c377e3f269dff071a13a433` |
| Files | `src/transaction/AGENTS.md` (+1/-1), `src/transaction/log_manager.c` (+12/-3), `src/transaction/log_recovery.c` (+4/-1) | `shell/_06_issues/_26_2h/cbrd_28695/cases/cbrd_28695.sh` (+128, new) |

Snapshot time: 2026-12-12. Neither diff contains a rename, binary file, or submodule change.

## What changed

1. **`log_execute_run_postpone`** ([log_manager.c:9059](https://github.com/CUBRID/cubrid/blob/c8ace6340e46e4a1de561d2c6f7ca3cfc6b55d8e/src/transaction/log_manager.c#L9059))
   - Before: the function fixed the logged page whenever the VPID was non-null, and skipped the postpone if that page had been deallocated.
   - After: the page is not fixed (`rcv.pgptr = NULL`) when `RCV_IS_LOGICAL_LOG` or `RCV_IS_LOGICAL_RUN_POSTPONE_MANUAL` holds.
   - Effect: `RVBT_DELETE_OBJECT_POSTPONE` now runs even after another merge deallocated the leaf it logged for the TDE decision. Before, it was skipped and the marked key stayed in the index. This is root cause ①.
2. **`log_sysop_commit_internal` assert** ([log_manager.c:4185](https://github.com/CUBRID/cubrid/blob/c8ace6340e46e4a1de561d2c6f7ca3cfc6b55d8e/src/transaction/log_manager.c#L4185)): in `TRAN_UNACTIVE_COMMITTED_WITH_POSTPONE`, a `LOG_SYSOP_END_COMMIT` is now allowed when `topops.last == 0`. That is the outermost sysop, for example the b-tree merge inside the manual postpone. This is root cause ② in debug builds.
3. **`log_rv_analysis_sysop_end` assert** ([log_recovery.c:1760](https://github.com/CUBRID/cubrid/blob/c8ace6340e46e4a1de561d2c6f7ca3cfc6b55d8e/src/transaction/log_recovery.c#L1760)): the same kind of commit is allowed in analysis when `lastparent_lsa >= tran_start_postpone_lsa`.
4. **`src/transaction/AGENTS.md`** documents both contracts: a manual postpone does not fix its page, and it must give the same result when rerun.

Items 2 and 3 are plain `assert` and compile out in release. Release builds have committed merge sysops during the transaction postpone since 2016. **The only release behavior change is item 1.**

## Safety facts and effects outside the diff

| # | Safety fact | Owner | Pinned evidence | Level |
|---|---|---|---|---|
| S1 | Among all postponed recovery indexes, only `RVBT_DELETE_OBJECT_POSTPONE` carries a page and sits in either macro. All other producers log a null VPID (`log_append.cpp:1096-1126`) or are physical and outside both macros (`RVHF_MARK_REUSABLE_SLOT`, `RVDK_UNRESERVE_SECTORS`), so their behavior is unchanged. Old logs of the null-VPID indexes were also written with null VPIDs (history check). | systems (sonnet); recovery (opus) agreed | 16 `log_append_postpone` call sites enumerated; table in the systems report; `recovery.h:272-331` | 3 |
| S2 | `btree_rv_remove_marked_for_delete` reads only `rcv->data`, `rcv->length` and `rcv->reference_lsa`. It never reads `rcv->pgptr` or `rcv->offset`, and descends from the root itself. Nothing after the dispatch dereferences `rcv.pgptr`; the unfix is guarded. | systems; recovery; coordinator spot check | [btree.c:24405-24426](https://github.com/CUBRID/cubrid/blob/c8ace6340e46e4a1de561d2c6f7ca3cfc6b55d8e/src/storage/btree.c#L24405), `log_manager.c:9097-9136` | 3 |
| S3 | TDE stays correct. The postpone record's TDE is still decided from the logged leaf at log time (`log_manager.c:3109`, unchanged). The run-postpone record's TDE comes from the leaf the descent actually fixed (`btree.c:37677`, `41987`; `log_append_run_postpone` at `log_manager.c:3221`; `pgbuf_get_tde_algorithm` reads that page's flag). The stale logged leaf was never used for it. | systems | as cited | 3 |
| S4 | Latch order improves. The old path held the leaf in WRITE and then requested the root, which risks a deadlatch against a concurrent split or merge. The new path enters with no latch held and uses the standard top-down delete and merge protocol. Merges commit while their nodes are still latched. | recovery | `btree.c:37165-37195`, `37428-37475` | 3 |
| S5 | `topops.last == 0` exactly identifies the outermost sysop: `last++` is at `log_sysop_start` (3944), `last--` is in `log_sysop_end_unstack` (4044) after the assert, and the postpone starts at `last < 0` (8651). A nested commit, or any commit inside a sysop postpone (`TOPOPE`, second conjunct), still asserts. | recovery; systems agreed | `log_manager.c:3944, 4044, 4185-4188, 8651` | 3 |
| S6 | The analysis assert cannot misfire. `tran_start_postpone_lsa` is set under the prior mutex before the CWP state, and checkpoints save and restore it (`log_page_buffer.c:7319`, `log_recovery.c:2075`). `LSA_GE(x, NULL)` is true. The predicate matches the existing `LSA_LE` check at `log_recovery.c:1841`. | recovery; systems | as cited | 3 |
| S7 | **Shared Q1, crash after a merge sysop commit and before the run-postpone record:** recovery reruns the postpone with the same result, and no assert or branch misfires. Details below the table. | recovery (opus) **and** systems (sonnet), independent | `log_recovery.c:1272, 1737, 1838-1850, 4806-4811, 6606-6840`; `log_manager.c:8419-8423, 3067, 8909-8917`; `btree.c:41986-41988` | 3 (author-reported execution P1–P3, not replayed) |
| S8 | HA is unaffected: no log record or format change, and no change to replication producers. The merge sysop end during postpone already existed in release. | systems | `log_manager.c:4194-4199`; `log_applier.c:7985-7997` | 2–3 |
| S9 | The CUBRID CI shell suite runs only optdebug; `optdebug` keeps asserts. | tc reviewer | `CMakeLists.txt:248` | 2 |

How S7 holds:
- Key removal and RP(k) are one durable unit, so the rerun never finds the key already removed.
- Analysis ends in CWP with `posp_nxlsa` at the previous postpone.
- `log_recovery_abort_interrupted_sysop` and `log_rollback` jump over the committed END to its `lastparent`, so the merge is not undone.
- `find_first_postpone` yields Pk again.
- The merge END is analyzed in `TOPOPE`, because the merge always postpones its page deallocation (`file_manager.c:6364-6367`), so the existing branch handles it.

## Notes (all non-blocking)

### Engine #9107 (P3; none introduced by the PR as a defect)

| ID | Note | Attribution | Reviewers |
|---|---|---|---|
| N1 | The relaxed analysis assert in `log_rv_analysis_sysop_end` is effectively vacuous for the PR's own merge path. The merge's END is always analyzed in `TOPOPE`, because the merge carries a dealloc postpone. The clause is reached only by an END COMMIT in CWP state without a sysop postpone, such as the overflow-OID swap or the checkpoint window in N2. The hunk is defensive and correct. Its claim has no test coverage, and the TC never evaluates it. Option: say this in a comment or the PR body. | coverage note | recovery RC-1, systems P3-1 (duplicates) |
| N2 | A debug restart can assert at `log_recovery.c:1858` (`topops.last == -1`) when a checkpoint lands between a sysop's state restore after its postpones and its END. The END_CHKPT restore sets `topops.last = 0` without `TOPOPE`. The same window exists for any sysop with postpones in an active transaction; the PR only makes the CWP variant reachable in debug. Release ends consistent. | pre-existing (separate issue) | recovery RC-2 |
| N3 | With "leaf deallocated → skip" gone, pre-existing spurious postpone reruns now reach `btree_key_delete_remove_object`'s not-found path (`assert_release`, `ER_BTREE_UNKNOWN_KEY`). Those reruns come from a stale `posp_nxlsa` after a checkpoint during the postpone, or from finish-postpone running before loser undo of a half-done split. Debug restart then aborts; release only logs an error and the data is unchanged. `log_run_postpone_op` discards the return code. Base already failed the same way whenever the leaf still existed. The author reports this as P4 in the PR remarks and leaves it out of scope. | pre-existing, exposure widened | recovery RC-3, systems P3-3 |
| N4 | checkdb repair (`locator_repair_btree_by_delete`, `locator_sr.c:12137+`) runs the serial mark-delete postpone inside a sysop postpone. A merge there is still caught only by the debug assert's `TOPOPE` conjunct. In release, analysis could end the sysop-postpone phase early. Scope is repair of `_db_serial` only. The author discloses it. | pre-existing | recovery RC-4, systems P3-2 |

Also noted (pre-existing, disclosed by the author, not deep-checked): if a merge sysop aborts while postpones run from the postpone cache, the cache reset at the end of `log_rollback` can skip the remaining postpones.

### TC #5662 (P3)

| ID | Note |
|---|---|
| T1 | The `cubrid_createdb` return code is not checked (line 68). A failure surfaces later as "server start failed", so nothing passes vacuously. |
| T2 | A command substitution is used directly inside `[ ]` at lines 60 and 105. The rulebook prefers a variable. Both uses are safe as written. |
| T3 | File hygiene. `rm -f *.log *.sql` is broad. `create.sql` and `drop.sql` are appended with `>>` without first being removed, so a run killed before cleanup could leave stale files that make the next local run fail. CI pods are ephemeral. |
| T4 | The effect of `auto_restart_server=no` is not asserted directly. A master restart would still surface as a non-zero rc from `server start`. |
| T5 | The `grep -i assert` on the server `.err` file in the NOK message probably prints nothing, because a glibc assert writes to stderr. Only the message text is affected. |
| T6 | Style: the nested quoting in the leaves awk at line 90 could reuse the `index_stat` helper. |
| T7 | The PR body does not list the scenarios the TC leaves out: another transaction's merge freeing the leaf, SA mode (not applicable), and a below-threshold control. The rulebook's test perspectives ask for this. |
| T8 | Merge-time process item: the PR title is still the bot default ("Draft: TC changes for PR …"). `shell/AGENTS.md` asks for a rename before merge. |

TC correctness checks that passed:
- SHOW INDEX CAPACITY columns 4 and 8 are `Num_distinct_key` and `Num_leaf_page` (`show_meta.c:480-490`, `btree.c:28552-28600`).
- `pgrep -xf "cub_server $db"` matches the server's argv form.
- `wait_until 60 eval …` follows the CTP semantics.
- `check_num` cannot pass on an empty value.
- `finish` restores `cubrid.conf` and stops leftover `cub*` processes. The coordinator checked this in CTP `init.sh:1744-1759`.
- No answer file is needed; 242 of 253 `_26_2h` TC directories have none.
- Detection matrix: the TC fails on an unfixed debug build (commit assert, server down, 400 rows left) and on an unfixed release build (129 keys, checkdb -1180, recreate 271/400).

## Coverage and verification

Coverage table: [coverage](#coverage). Reviewer seats (Claude Code in-process subagents; the coordinator saved each final report verbatim):

| Seat | Model / effort | Scope | Status |
|---|---|---|---|
| Recovery + concurrency | opus / xhigh | sysop assert, analysis assert, crash states (a)/(b)/(c1)/(c2), latch order, Q1 | complete at source level (level 3); execution blocked by the no-build constraint |
| Systems + storage + HA | sonnet / xhigh | `log_execute_run_postpone` producer table, TDE, restart path, C/C++, HA, performance, Q1 | complete (level 3) |
| TC | sonnet / xhigh | rulebook (`AGENTS.md`, `shell/AGENTS.md`, `shell/rules/*`), semantics, CTP functions, CI evidence | complete |

The shared challenge Q1 went to opus (recovery) and sonnet (systems). They investigated independently and reached the same conclusion with overlapping but independently derived source chains.

<a id="coverage"></a>
| Path / invariant | Owner | Result |
|---|---|---|
| `log_execute_run_postpone` page-fix decision, all postpone indexes, `rcv->pgptr` consumers, TDE | systems (recovery cross-check) | safe: S1–S3 |
| `log_sysop_commit_internal` assert | recovery | sound: S5 |
| `log_rv_analysis_sysop_end` assert | recovery | sound, defensive: S6, N1 |
| Crash rerun idempotency (Q1) | recovery and systems | safe: S7 |
| Latch ordering and concurrent merges | recovery | improved: S4 |
| HA / log format | systems | not affected: S8 |
| `src/transaction/AGENTS.md` text | coordinator | matches the code |
| TC `cbrd_28695.sh` | tc reviewer, coordinator spot check | conforms, detects both failure modes |

Checks actually run (no local compile or build, per the session constraint that protects server memory):

| Check | Command / source | Result |
|---|---|---|
| Revision pins | `git rev-parse HEAD` in both worktrees; `gh pr view` for 9107 and 5662 | engine and TC heads match the snapshot; both PRs OPEN |
| TC format checker | `cubrid-tc-rules-check --repo . --branch aeb7b7f25e0bc06811103054643d4636f8d430ed --base 455686a718283d1b05748d493cc3aaf534e4a8ee` | PASS, rc 0; shell rules are not implemented (skipped), so the rulebook was checked by hand; 1 unrelated warning (sql rulebook missing in base) |
| New TC in CI | `cubrid-tcc history shell/_06_issues/_26_2h/cbrd_28695/cases/cbrd_28695.sh` | PASS, run 48611964908, engine c8ace6340e46, TC aeb7b7f25e0b, `linux_shell_64bit_optdebug` shard 05 (75/75), 13.3 s |
| CI failure attribution | `cubrid-tc-health pr 9107 --head c8ace6340e46e4a1de561d2c6f7ca3cfc6b55d8e` | 6 failing TCs: 3 `untriaged_repeated` across 83–122 other PRs, 3 `flaky`, 0 `likely_new`; force-merge eligible. Build (debug/release), cppcheck, code-style, pr-style and license pass. `Check TC PRs` fails as the expected TC gate. |
| Coordinator source spot checks | `btree.c:24405-24427`, `37630-37652`; `log_manager.c:3060-3075`, `9044-9120`; `file_manager.c:6360-6368`; CTP `init.sh` `finish` | consistent with the reviewer reports |

Not run:
- Local debug or release builds, crash injection, and focused TC runs (session constraint).
- The author's executed evidence was not replayed: the `repro.sh` pairs, crash injection P1–P3, the concurrent path, and the related serial TCs. All are reported in the PR body and attached to Jira.
- Merge-root (tree height ≥ 3) and overflow-OID swap paths. The author lists these as unmeasured too; both are covered by the same `topops.last == 0` source argument.
- An HA apply of the workload and a TDE-encrypted index configuration. Both are covered by source argument only (S3, S8).

## Unverified risks and dropped candidates

- No material unverified risk blocks merge. The decisive execution check for Q1 already exists as the author's crash injection P1–P3. Optional replay: on a debug build at `c8ace6340e46`, set a gdb breakpoint after `log_sysop_commit` in `btree_merge_node_and_advance` within `log_execute_run_postpone`, flush the log, send SIGKILL, restart, and verify 0 keys, checkdb rc 0 and recreating 400.
- Dropped or merged candidates:
  - Recovery: 4 notes kept (N1–N4) and 9 hypotheses rejected (H1–H9).
  - Systems: 3 notes kept and folded into N1, N3 and N4. Rejected: another indexed page in either macro, TDE use of the stale leaf, a `volid` clause difference, an analysis misfire on null LSA, the abort undoing a committed merge, and postpone scan re-running in-sysop postpones.
  - TC: 8 notes kept (T1–T8) and 8 hypotheses rejected.
- Pre-existing defects (N2, N3, N4 and the postpone-cache reset) are kept separate. Each fits a separate CBRD issue, as the author proposes.

## Budget accounting

- Mode: bounded, with no absolute budget from the user. No hard cap was enforced; per-seat scope and targets were prompt-level only.
- Agents: 3 reviewers with no retries or continuations, plus coordinator verification.
- Measured subagent tokens (harness report): recovery 284,279; systems 317,312; TC 218,224. Coordinator usage was not measured.
- Every seat stayed inside its assigned scope.

## Reviewed snapshot marker

`CUBRID/cubrid#9107 base=76748341be88e7b585e39c0c1b7b50c9f3f20f8e head=c8ace6340e46e4a1de561d2c6f7ca3cfc6b55d8e`; `CUBRID/cubrid-testcases-private-ex#5662 base=455686a718283d1b05748d493cc3aaf534e4a8ee head=aeb7b7f25e0bc06811103054643d4636f8d430ed`.
