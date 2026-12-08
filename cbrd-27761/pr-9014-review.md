# Code review: CUBRID/cubrid#9014 — keep the approximate record count of a heap across restarts

- PR: [CUBRID/cubrid#9014](https://github.com/CUBRID/cubrid/pull/9014) by YeunjunLee, `develop` ← `CBRD-27761-estimates`, ticket [CBRD-27761](http://jira.cubrid.org/browse/CBRD-27761)
- Reviewed snapshot: head `91bc5da78fae25740bacde94646979ba0649299d`, merge base `7c76e826b616c900b7ac2534dd9ded6f774c0ad1` (develop tip at review time `fbe655f64acfc41e3eab17456bb800b86f8398d9`)
- Comparison: `git diff 7c76e826b616c900b7ac2534dd9ded6f774c0ad1 91bc5da78fae25740bacde94646979ba0649299d` (6 files, +98/−7; patch sha256 `ef909524747076f6844cc74a244d4bdfa2c4aac144de7135e529aedc82887d08`)
- Review date: 2026-12-08 (KST). Reviewer: vimkim's review workflow (`cubrid-code-review`, coordinator plus 2 specialist agents).
- Paired TC PRs: [cubrid-testcases#4800](https://github.com/CUBRID/cubrid-testcases/pull/4800) and [cubrid-testcases-private-ex#5536](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/5536), bot drafts with 0 changed files. Nothing to review there.

## Goal and result

The goal was a first review of the PR, checking that the new checkpoint and shutdown write-back of the record estimates (`heap_bsmap_write_estimates ()`, step c of `heap_bestspace_checkpoint ()`) is safe for latching, recovery, WAL, and HA, and that it does what the PR says.

**Verdict: `no-confirmed-findings`. Follow-up review required: no.**

The write-back is sound. It reuses step b's latch protocol and drop/reuse guards. Its unlogged header write does not break WAL or recovery, and the value reaches the disk at the next checkpoint flush or at `log_final ()`. HA log shipping is unaffected. The unit-test fix builds.

Two independent reviewers and Greptile found the same gap in the design (R1, below). The baseline that tells step c "the header already has these values" is not updated by the other two writers of the header estimates. So in a narrow case step c skips a needed write, and an understated count survives a clean restart. Its only effect is on hint quality. It heals itself and was not reproduced at runtime, so it is reported as a non-blocking improvement, not a confirmed defect. A one-line fix is suggested.

## Confirmed findings

None. No candidate was replayed against a running database. See the unverified items below.

## Non-blocking improvements (source-confirmed, not executed)

### R1 (P3-equivalent): the written baseline goes stale after an exact count or compactdb, so step c can skip a needed write

- **Location.**
  - The baseline: `m_written_recs_num` / `m_written_recs_sumlen` ([bestspace.cpp:1443](https://github.com/CUBRID/cubrid/blob/91bc5da78fae25740bacde94646979ba0649299d/src/storage/bestspace.cpp#L1443), [1840–1853](https://github.com/CUBRID/cubrid/blob/91bc5da78fae25740bacde94646979ba0649299d/src/storage/bestspace.cpp#L1840-L1853)). It is compared at [heap_file.c:22449](https://github.com/CUBRID/cubrid/blob/91bc5da78fae25740bacde94646979ba0649299d/src/storage/heap_file.c#L22449) and [22464](https://github.com/CUBRID/cubrid/blob/91bc5da78fae25740bacde94646979ba0649299d/src/storage/heap_file.c#L22464).
  - The writers that do not update it:
    - `heap_get_num_objects ()`, which calls `set_estimates ()` after the unlogged exact count ([heap_file.c:10380](https://github.com/CUBRID/cubrid/blob/91bc5da78fae25740bacde94646979ba0649299d/src/storage/heap_file.c#L10380)).
    - The compactdb page reclaim (`RVHF_STATS`, [heap_file.c:6667](https://github.com/CUBRID/cubrid/blob/91bc5da78fae25740bacde94646979ba0649299d/src/storage/heap_file.c#L6667)).
- **Invariant.** The header comment ([bestspace.hpp:445–446](https://github.com/CUBRID/cubrid/blob/91bc5da78fae25740bacde94646979ba0649299d/src/storage/bestspace.hpp#L445-L446)) says the baseline holds "those last given to the heap header". Both writers give the header new values and leave the baseline unchanged. The comment at heap_file.c:22463 also names `heap_get_num_objects ()` as the reason for the re-check under the latch. The re-check compares against that stale baseline.
- **Sequence** (all in one server lifetime):
  1. Step c writes E = (15, S15). The baseline becomes (15, S15).
  2. 5 rows are deleted. Estimates never decrease on a delete; the only `fetch_sub` is inside `set_estimates ()`.
  3. An exact count (`cci_get_class_num_objs ()` without approximation, which reaches `xheap_get_class_num_objects_pages ()` → `heap_get_num_objects ()`) sets header = E = (10, S10). The baseline stays (15, S15).
  4. Rows are inserted whose count and lengths bring E back exactly to (15, S15).
  5. No checkpoint runs in between. Step c sees E == baseline and skips, at the next checkpoint and at shutdown.
  6. After a clean restart, the load reads 10 while the heap holds 15.
- **Reachability.**
  - Greptile's literal "same-length rows" case needs the sums of lengths to coincide.
  - In MVCC heaps, vacuum strips the insert MVCCID from the surviving rows ([vacuum.c:2449–2465](https://github.com/CUBRID/cubrid/blob/91bc5da78fae25740bacde94646979ba0649299d/src/query/vacuum.c#L2449-L2465)). The exact count sums the stored lengths, but the insert-path estimate adds lengths that include the MVCC header. Re-inserting identical rows then rarely brings `recs_sumlen` back exactly.
  - In MVCC-disabled heaps (`db_serial`, root, collation, `ha_apply_info`; [mvcc.c:631–656](https://github.com/CUBRID/cubrid/blob/91bc5da78fae25740bacde94646979ba0649299d/src/transaction/mvcc.c#L631-L656)), deletes are physical and lengths are stable. Dropping and re-creating serials with same-length names reaches it deterministically.
  - Any checkpoint between steps 3 and 4 heals it.
- **Impact.** Only the approximate count is affected (`cci_get_class_num_objs ()` with approximation, `information_schema.tables.table_rows`), and it heals at the next insert followed by a checkpoint or shutdown. There is no data, durability, or recovery effect. It is not a regression against develop, but it is a hole in the PR's stated guarantee that the header has the estimates at shutdown.
- **Attribution.** Introduced by this PR: the baseline is new.
- **Suggested fix.**
  - Call `bestspace->set_written_estimates (heap_hdr->num_recs, heap_hdr->recs_sumlen)` right after `set_estimates ()` in `heap_get_num_objects ()`. The header write latch is held there, which matches step c's re-check.
  - For compactdb, a rollback restores the old header through `RVHF_STATS` undo while the in-memory estimates keep the compacted values. So invalidate the baseline there instead of setting it (a sentinel that forces the next step c to write), or leave compactdb alone, because its shutdown already rewrites.
  - An equivalent alternative: have every header writer that calls `set_estimates ()` maintain the baseline.
- **Evidence.**
  - Level 3: a complete source path argument, independently reached by the Systems/Concurrency reviewer (SC-1), the Recovery/Storage reviewer (F1), and Greptile's inline comment on bestspace.cpp:1845.
  - Not executed. The cheapest decisive check runs on a server with a long `checkpoint_interval`:
    1. Create 15 serials with same-length names and take a checkpoint.
    2. Drop 5 of them.
    3. Run an exact `cci_get_class_num_objs ('db_serial', 0)`.
    4. Re-create the 5 serials.
    5. Do a clean restart.
    6. Compare `SHOW HEAP HEADER` `Num_recs` with `count(*)`.

### R2 (P3-equivalent): if step a or `pin_all` fails, step c is skipped for every heap, including at shutdown

- **Location.** [heap_file.c:22573–22585](https://github.com/CUBRID/cubrid/blob/91bc5da78fae25740bacde94646979ba0649299d/src/storage/heap_file.c#L22573-L22585). `pin_all ()` runs only when `heap_bsmap_apply_pending ()` (step a) succeeded, and step c iterates over `pins`. The comment "c: a hint, so even after an error in b" covers b but not a.
- **Effect.**
  - At a checkpoint, c is retried at the next checkpoint. That is harmless.
  - At shutdown (`xboot_shutdown_server ()`) there is no next pass. If step a fails there, for example on a busy or quiesced file, the estimates changed since the last successful checkpoint are lost, and the restart loads the older header value.
  - The same holds when step c's `wait=false` file-header probe finds a busy file header at shutdown. The PR text ("the write waits for the next checkpoint") does not hold for the shutdown pass.
- **Impact.** The hint is less fresh after a rare shutdown condition.
- **Suggested fix.** Pin for step c regardless of step a's result. Optionally, let the shutdown pass wait for a busy file header.
- **Evidence.** Level 2 to 3, source only (Recovery/Storage reviewer F2, checked by the coordinator).

## Safety facts and effects outside the diff

| Behavior | Fact that makes it safe | Evidence |
|---|---|---|
| Step c writes into the right heap header | `is_dropped`, then `begin_work`, then the header fix, then a file-header probe that must name this page under the latch. These are the same guards as step b. `begin_work` refuses dropped or retired nodes, and `destroy`/reuse wait for in-progress work ([heap_file.c:21341](https://github.com/CUBRID/cubrid/blob/91bc5da78fae25740bacde94646979ba0649299d/src/storage/heap_file.c#L21341)) | Level 3, both reviewers |
| No new latch cycle | Step c holds only the heap header page and no LOG_CS (LOG_CS is exited before the flush at log_page_buffer.c:7481 and re-entered at 7515). It follows step b's order. Shutdown stops vacuum and the bestspace daemon first | Level 3 |
| The value written is not torn by a concurrent `set_estimates ()` | Both `set_estimates ()` callers hold the header write latch. Step c re-reads, writes, and sets the baseline under that latch | Level 2 to 3 |
| Error state and cleanup | `er_stack_push`/`pop` bracket every path after `begin_work`. The unfix is guarded by `pgptr != NULL`. `end_work` always runs. Step b's error is kept by the outer `er_stack_pop_and_keep_error` | Level 2 |
| WAL and recovery | `log_skip_logging ()` is a no-op ([log_manager.c:3563](https://github.com/CUBRID/cubrid/blob/91bc5da78fae25740bacde94646979ba0649299d/src/transaction/log_manager.c#L3563)). The page LSA is unchanged, and an unlogged flush is allowed (page_buffer.c:11768). `RVHF_STATS` redo or undo can only put back an earlier value of the same hint. No bestspace is loaded during recovery (assert at heap_file.c:22548), so the baseline comes from the post-recovery header | Level 3 |
| Durability of the written hint | `pgbuf_flush_checkpoint ()` flushes dirty BCBs whose `oldest_unflush_lsa` is NULL ([page_buffer.c:4737–4740](https://github.com/CUBRID/cubrid/blob/91bc5da78fae25740bacde94646979ba0649299d/src/storage/page_buffer.c#L4737-L4740)), so the next checkpoint writes it. A clean shutdown runs step c before `log_final ()` → `pgbuf_flush_all ()`. A header page whose first logged change falls after the next checkpoint's start can wait one more checkpoint, which is irrelevant for a hint | Level 3, coordinator and both reviewers |
| HA | `applylogdb` replays only logical replication items and data-record indexes. Nothing in `log_applier.c` reads `RVHF_STATS`, and step c writes no log record. Each replica keeps its own estimates through its own checkpoints | Level 2 to 3 |
| Backup | An incremental backup selects pages by LSA (file_io_backup.c:1828, 2327), so a header page with only unlogged changes can restore with an older hint. That is harmless, and `heap_get_num_objects ()` already behaves this way | Level 2 |
| No uint64 wrap | Estimates only grow outside `set_estimates ()`, which subtracts exactly what it just read from each shard | Level 3 |
| Unit-test fix | `nullptr` as the 6th argument of `heap_alloc_new_pages ()` means "no bestspace" (`map = NULL`, so no `set_resident` or `ensure_capacity`; [heap_file.c:34652](https://github.com/CUBRID/cubrid/blob/91bc5da78fae25740bacde94646979ba0649299d/src/storage/heap_file.c#L34652)). Both test files compile and link in a full debug build | Level 4 (build) |

## Coverage and verification

Coverage table: [coverage.md](pr-9014-review-coverage.md) (published next to this report).

Checks run by the coordinator, all at head `91bc5da78f` in `/home/vimkim/gh/cb/CBRD-27761`:

| Check | Command | Result |
|---|---|---|
| Full debug build with OOS unit tests (`debug_gcc` preset: `UNIT_TEST_OOS=ON`, GCC, `-O0`) | `just configure && just build` (CMake preset build) | **Passed**, exit 0, 1801/1801 targets, including `bin/test_oos_vacuum_server` and `bin/test_oos_real_vacuum_server` |
| OOS vacuum ctest entries | `ctest --no-tests=error -R '^test_oos_(vacuum_server\|real_vacuum_)'` | **Not run (prerequisite)**: the `oos_setup_db` fixture stopped on `CUBRID_DATABASES must be set`, because the review worktree has no runtime environment. This is not a PR defect. The PR author reports 40/40 of these tests passing |
| Static analysis | `cubrid-static-check 7c76e826b6 91bc5da78f` | **Passed**: 0 new cppcheck, clang-tidy (bugprone), or CPD findings. `heap_bestspace_checkpoint` complexity CCN 10 → 11. New `heap_bsmap_write_estimates` CCN 9 |
| Syntax-only compiles (Systems reviewer) | the four changed C/C++ files | Passed, exit 0 |

Not run: any runtime reproduction of R1 or R2, the PR author's restart and kill -9 table, and the createdb `_db_user` = 4 result. The coordinator accepted these from the PR description as author evidence and did not reproduce them.

Shared challenge: "does the written baseline always equal the heap header?" Both reviewers answered it independently: opus (Systems/Concurrency) and sonnet (Recovery/Storage/HA). Both answered no and named the same two writers, `heap_get_num_objects ()` and compactdb. Opus added the MVCC versus MVCC-disabled reachability analysis. Sonnet added the compactdb-rollback variant and the invalidate-rather-than-set fix.

## Other observations (not defects of this PR)

- **Unconditional header latch in step c (Recovery/Storage F3).**
  - `heap_bsmap_fix_header ()` fixes the heap header with an unconditional write latch. A long `heap_get_num_objects ()` scan holds that latch, so the checkpoint can wait behind it, up to `page_latch_timeout_in_msecs` (debug builds `assert (0)` on that timeout, page_buffer.c:8108).
  - Step b already does the same for heaps with a dirty map, and an exact count dirties the map through its feedback. So the new exposure is marginal.
  - Optional hardening: a conditional latch for step c at checkpoints.
- **Drift by design.** Estimates never decrease on delete, so persisting them carries an over-count across restarts until the next exact count. This matches the behavior before #8251.
- **CCI testcase answers.**
  - The two failing CCI TCs live in the QA repository `CUBRID/cubrid-testcases-private` (`interface/CCI/shell/_20_cci/_12_issue/bug_bts_7734`, `_13_enhancement/cci_get/cci_get_class_num_objs`), not in the gha-ci TC repositories.
  - Their answers expect 3 `_db_user` rows (`num_objs2 = 3`). Develop has 4 since #8815, so the answers need an update outside this PR's TC PRs.

## Unverified risks and dropped candidates

- R1 and R2 above: source-confirmed and not executed. Each has an owner (the PR author) and a decisive check.
- Dropped or cleared:
  - Systems/Concurrency: 7 hypotheses cleared, 0 dropped as duplicates:
    - writing into a destroyed or reused heap
    - a new deadlock
    - a transient value persisted
    - uint64 wrap
    - leaks
    - `RVHF_STATS` restart divergence
    - a torn field
  - Recovery/Storage: 6 cleared:
    - page tear
    - redo-point hold-back
    - WAL/DWB/checksum ordering
    - deadlock against the daemon or shutdown
    - underflow
    - log format
  - F4 (the PR text is slightly optimistic about "next checkpoint") was folded into the durability row as informational.
- Deduplication: SC-1 (opus), F1 (sonnet), and Greptile's P1 inline comment share one root cause and are reported as R1. Greptile rated it P1. This review rates it P3-equivalent, because it affects only a self-healing hint.

## Budget accounting

- Mode: bounded. The user gave no absolute budget. Commander noted the ai3 5-hour window was at about 30% at kickoff. No hard cap was enforced.
- Agents: 2 in-process subagents, no retries.
  - Systems/Concurrency (opus): about 136k subagent tokens, 38 tool calls, 6.8 minutes.
  - Recovery/Storage/HA (sonnet): about 252k subagent tokens, 78 tool calls, 11.2 minutes.
- Coordinator usage was not measured. Targets were about 25 minutes per reviewer: both finished within the time target. The token targets are unverifiable, because the harness reports totals but enforces no cap.
- The planned envelope of 2 reviewers plus coordinator verification was not exceeded.

## Follow-up

Follow-up review required: **no**. R1 and R2 are optional improvements. If the author changes the code, a short delta review of the new head is enough. Before merge, the author or a reviewer may run the R1 check described above.
