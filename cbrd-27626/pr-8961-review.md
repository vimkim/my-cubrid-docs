# Code review: CUBRID/cubrid#8961 and CUBRID/cubrid-testcases-private-ex#5468

Review goal: first full review of engine PR [CUBRID/cubrid#8961](https://github.com/CUBRID/cubrid/pull/8961) ([CBRD-27626](http://jira.cubrid.org/browse/CBRD-27626), also fixes [CBRD-27625](http://jira.cubrid.org/browse/CBRD-27625)) and its TC PR [CUBRID/cubrid-testcases-private-ex#5468](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/5468). The public TC PR (cubrid-testcases#4739) is a draft with 0 changed files and is out of scope.

**Most consequential result:** we found no confirmed defect introduced by either PR. Four independent reviewers traced the durability of the permanent volume with temporary purposes (written "②" below, as in the PR). Its header link, its create path and its undo all fsync the volume before a checkpoint can pass their log records. The new checkpoint barrier on the extension lock is deadlock-free. The two new shell TCs pass at the TC head on a debug build of the engine head. What remains are P3 notes and pre-existing issues to file separately, including one assert crash in a debug build that we reproduced. It is not caused by this PR.

## Snapshot

| Item | Engine #8961 | TC #5468 |
| --- | --- | --- |
| Base (merge base) | `45d07efdc822c120aa92317aee76dd18e059a409` (develop; same as PR baseRefOid) | `29b785d6efb1e98adac44336148a9fccb67598fb` |
| Head | `7eeb0302f42b0d2f43a1415b9f7482581939133e` | `67accd8f76ad7c4b6f2e9c079d78a7a150bb6e1c` |
| Comparison | `git diff 45d07efdc822c120aa92317aee76dd18e059a409 7eeb0302f42b0d2f43a1415b9f7482581939133e` (6 files, +337/-31) | `git diff 29b785d6efb1e98adac44336148a9fccb67598fb 67accd8f76ad7c4b6f2e9c079d78a7a150bb6e1c` (2 new files, +322) |
| Patch sha256 | `ee2645f95f65f0ef7377e7005dc8fb1f7ef333fc79a6fe020a5c2ddd3999c1e2` | `dda1723924575bea1f48c7324fba690a9115d1fe1720a811ed3c9f3959ca5583` |
| Snapshot time | 2026-12-12 00:30 KST | same |

Changed engine paths: `src/storage/disk_manager.c`, `src/storage/disk_manager.h`, `src/storage/file_io.c`, `src/storage/page_buffer.c`, `src/storage/page_buffer.h`, `src/transaction/log_page_buffer.c`. TC paths: `shell/_40_guava/cbrd_27625/cases/cbrd_27625.sh`, `shell/_40_guava/cbrd_27626/cases/cbrd_27626.sh`.

## Verdict and follow-up

- **Engine #8961: `no-confirmed-findings`.** Confirmed defects attributed to the PR: 0 (P0 0, P1 0, P2 0, P3 0). Non-blocking notes N1–N5 follow.
- **TC #5468: `no-confirmed-findings`.** No defect in the oracles. Non-blocking notes T1–T6 follow. T1 (the default draft title) must be fixed before the TC PR merges, but it is PR metadata, not code.
- **Follow-up review required: no.** No material unverified risk blocks merge. The remaining unverified items are a double-fault durability gap the author acknowledged (N1) and latency notes (N2, N3). None has a feasible failure without an I/O error combined with an OS or power crash, or without a long volume extension.

## What changed and the safety facts outside the diff

The PR stops fsyncing temporary volumes (①) and ② volumes while the server runs. It also writes ② pages without the double write buffer (DWB) when a ② volume is created. One exception remains: the header page of a ② volume is fsynced directly after a logged change to it, namely its next-volume link and the undo of that link. The checks that skip ② are all gated by `pgbuf_is_temporary_purpose_volume` (`LOG_ISRESTARTED() && disk_Cache->vols[volid].purpose == DB_TEMPORARY_DATA_PURPOSE`).

| # | Safety fact | Source (head) | Evidence |
| --- | --- | --- | --- |
| S1 | While the server runs, the only logged page change on a ② page is the link `RVDK_LINK_PERM_VOLEXT` and its CLR. `LOG_ISUNSAFE_TO_SKIP_RCVINDEX` forces only that index. Format, init-map and sector reserve or unreserve records for temporary purposes are skipped, and a ② volume is never expanded. | `log_manager.c:161-190, 4596-4675`; `disk_manager.c:575, 707, 739, 2402` | Level 3 (recovery, storage and concurrency reviewers agreed independently) |
| S2 | Restart rebuilds ② contents: `disk_volume_boot` calls `disk_stab_init` for temporary purposes. A restart reads only the ② header. The header's `chkpt_lsa` is read only by media recovery. | `disk_manager.c:2638-2647`; `log_recovery.c:824-831` | Level 3 |
| S3 | `disk_set_link` order is log append, WAL force, `pgbuf_flush_and_wait` (writes the current header even when a background flush of an older version is in progress), unfix, then `disk_sync_if_temporary_purpose` (fsync), all before the system operation commits. | `disk_manager.c:1094-1165` | Level 3 |
| S4 | Every logged link writer holds `disk_Cache->mutex_extend` from before its log append until after its fsync, including the CLR and `pgbuf_rv_flush_page` inside `log_sysop_abort`. Callers are `disk_add_volume_extension` and `disk_reserve_from_cache` → `disk_extend`. The other `disk_set_link` callers (renamedb, copydb, restore) are unlogged SA paths. | `disk_manager.c:2506-2585, 4785-4829` | Level 3 |
| S5 | Checkpoint barrier sufficiency: a link or CLR record whose LSA is below `newchkpt_lsa` was appended under the lock. The checkpoint takes the lock after `newchkpt_lsa`, so it waits until the fsync completes. Later writers replay from the redo LSA. | `log_page_buffer.c:7473, 7508-7516` | Level 3 |
| S6 | Barrier deadlock freedom: at the barrier the checkpoint thread holds no `LOG_CS` (left at 7481), no `chkpt_lsa_lock`, no page latch and no critical section. A lock holder waits only on the log flusher, DWB, page flusher and victims, and none of them waits on the checkpoint. Base already took the same mutex from the same thread later in `logpb_checkpoint` (`xboot_find_last_permanent` at 7761). The barrier is `SERVER_MODE` only, so it cannot self-deadlock in SA. | `log_page_buffer.c:7419-7525, 7761`; `boot_sr.c:351-391` | Level 3 (both Q2 reviewers) |
| S7 | Restart recovery and shutdown still sync ②. The gate is false during recovery: `log_recovery.c:1009-1015` runs the checkpoint, `pgbuf_flush_all` and `fileio_synchronize_all` before `rcv_phase` becomes `LOG_RESTARTED` (`log_manager.c:1600`). `log_final` resets `rcv_phase` (`log_manager.c:1922`) before its `pgbuf_flush_all`, `fileio_synchronize_all` and checkpoint, so SA utilities (renamedb, emergency_patchlog) and server shutdown sync ②. | as cited | Level 3; coordinator rechecked `log_final` order |
| S8 | `pgbuf_flush_and_wait` releases the BCB mutex on every return, cannot lose a wakeup (it queues under the BCB mutex, and the waker clears FLUSHING and wakes under it), and terminates: the caller holds a WRITE latch, so the page cannot be dirtied again. All three callers hold WRITE. | `page_buffer.c:4125-4157, 7880-7919, 11985` | Level 3 |
| S9 | Error paths: `fileio_synchronize` and `dwb_synchronize` always set `ER_IO_SYNC` on failure, so `ASSERT_ERROR_AND_SET` is correct. `disk_format` unfixes the header once (`pgbuf_unfix_and_init`) before `goto exit`. `disk_set_link`'s `error:` label is unreachable after the unfix. A failed add is undone by `log_sysop_abort` under the lock. | `disk_manager.c:795-835, 1080-1175`; `file_io.c:4242` | Level 3 |
| S10 | Compile variants: every new `pgbuf_`/`disk_`/`dwb_` reference in `file_io.c` is inside `#if !defined (CS_MODE)`. The coordinator's debug build linked `cubrid`, `cubridsa`, `cubridcs` and `cubridcs_mc` with no warning in the changed files. | `file_io.c` | Level 4 (debug build) |
| S11 | HA is not affected: no log record is added or changed, `log_applier.c` has no RVDK or RVPGBUF handling, and the change only affects local fsync and DWB use. | diff scope | Level 2 |

Shared question Q1 asked whether any logged change on a ② page can be passed by a checkpoint without an fsync. The recovery reviewer (opus) and the storage reviewer (sonnet) answered it independently, and both found none except the failure path in N1. Shared question Q2 asked whether the barrier is sufficient and deadlock-free. The concurrency reviewer (sonnet) and the recovery reviewer (opus) answered it independently and agreed it is both.

## Confirmed findings

None attributed to either PR.

## Non-blocking notes (P3 or informational)

### Engine #8961

- **N1 (P3, acknowledged by the author in the PR Remarks; unverified): a failed restore of the link is never retried.** `pgbuf_rv_flush_page` (`page_buffer.c:16011-16020`) puts a failure of `pgbuf_flush_and_wait` or of the fsync on the error stack and drops it. Checkpoints no longer sync ② (`log_page_buffer.c:7785`, `file_io.c:4404`). So after a failed `addvoldb` whose restore write or fsync fails with EIO, an OS or power crash before the next ② header fsync (the next link change, or shutdown) can leave the ② header linking to the removed volume. Restart then depends on `_vinf`. This needs two faults. With DWB on, base never fsynced ② at all, so the PR is strictly better there. Suggested direction: mark the volume "needs sync" so that the next checkpoint includes it, or escalate the error (`logpb_fatal_error`). Reviewers: recovery R1, concurrency C-4, storage C3.
- **N2 (P3): the checkpoint barrier is unconditional.** `disk_lock_extend(); disk_unlock_extend();` at `log_page_buffer.c:7513-7514` makes every server checkpoint wait for any in-progress volume add or auto-extension, including data volumes and ① volumes, which never write a ② link. Base already waited on the same mutex later in the checkpoint (7761). The wait now happens before the log header `chkpt_lsa` update, so a long throttled `addvoldb` delays the redo point and archive cleanup. This is latency, not a deadlock. Suggested direction: take the barrier only while a ② link sync is in flight. The PR description also cites `logpb_backup` as precedent. That barrier only serializes a volume-chain read; the closer precedent is the checkpoint's own `xboot_find_last_permanent`.
- **N3 (P3): the link fsync is a full `fsync` of the ② file inside the extension lock.** The author measured 1.64 s after a large sort (fsynclat table). It is once per ② and data-volume addition, and concurrent extenders wait for it. `fdatasync` would suffice because the file size does not change, or the header could be written with `RWF_DSYNC`.
- **N4 (P3): plain cross-thread access to `disk_Cache->vols[].purpose`.** `disk_is_temporary_purpose_volume` reads the field without locks or atomics while `disk_add_volume` writes it. This is benign on x86 (TSO), and every stale value leads to the safe outcome (sync and DWB used). It is a formal data race under the C++ memory model, like the existing `disk_Cache` fields.
- **N5 (style):**
  - clang-tidy `bugprone-branch-clone` at `file_io.c:2627`: two `success = ER_FAILED` branches in `fileio_reset_volume` could be one condition.
  - `disk_format` cyclomatic complexity grew from 34 to 42 (lizard).
  - The `disk_add_volume` comment "whose undo reads the purpose" is loose: the runtime format undo writes the purpose, and only restart-time case 3 reads it.

### TC #5468

- **T1 (P3, required before the TC PR merges; metadata only):** the title is still the bot default `[CBRD-27626] Draft: TC changes for PR CUBRID/cubrid#8961`, and the body's first line has no JIRA link. `shell/AGENTS.md` ("The PR") requires replacing the default title before merge, because the squash merge keeps it. Fixing it needs no push or CI rerun.
- **T2 (P3):** `cbrd_27625.sh` still stops its background `statdump` with `xkill_pid` (`kill -9` on the CTP wrapper only). The real `cubrid` process and `cub_admin statdump -i 1` therefore keep writing to `statdump.log`, and the script waits with `sleep 3` instead of `wait_until`. Commit `67accd8f76` fixed the same problem in `cbrd_27626.sh` with `timeout -s INT` and `kill -INT`. Port `stat_start` and `stat_stop` to the sibling TC as the rulebook asks.
- **T3 (P3):** the `cbrd_27625.sh` check-2 verdict uses `grep -qw 30000 sort.log`, which also matches the INSERT's `30000 rows affected.` line, so a wrong SELECT count without the word "error" still passes. Match the result line exactly, for example `grep -qE '^[[:space:]]*30000[[:space:]]*$'`.
- **T4 (P3):** the TCs neither pin nor verify their DWB premise. `cbrd_27625` check 1 and `cbrd_27626` check 3 need DWB on (default 2M). In an environment that sets `double_write_buffer_size=0`, the base would also pass them. Set the parameter and verify it with `paramdump`, as check 1 of `cbrd_27626` already does for DWB=0.
- **T5 (P3):** the TCs do not cover the online-backup skip, the undo sync (`pgbuf_rv_flush_page`), ① dismount without fsync, the purpose clear after a failed add, or SA mode (`addvoldb -S -p temp`). The PR body does not say so. The test-perspectives rule asks to state omitted scenarios in the TC PR.
- **T6 (P3):** the check-2 DESCRIPTION reads "22 against 8 after the fix", but 22 and 8 are the base B and A values; the head measured 6 and 6. The `cbrd_27626` thresholds also have no inline comment explaining what each tolerance absorbs.

## Pre-existing issues found while tracing (not attributed to the PR)

- **E1 (reproduced on a debug build): `renamedb` on a database that has a ② volume aborts on an assert.** Commands (debug_gcc build of head `7eeb0302f42b`, SA utilities):
  ```
  cubrid createdb --db-volume-size=20M --log-volume-size=20M o2db en_US.utf8      # rc 0
  cubrid addvoldb -S -p temp --db-volume-size=20M o2db                             # rc 0
  cubrid renamedb o2db o2db2
  cubrid: ../src/transaction/log_manager.c:4622: bool log_can_skip_undo_logging(...): Assertion `false' failed.   # rc 254
  ```
  Expected: the rename succeeds. Actual: it aborts in the middle, leaving `o2db2` volume 0 and log files next to `o2db_x001`, and `databases.txt` without the new name. `disk_set_creation` logs `RVDK_CHANGE_CREATION` (`log_page_buffer.c:11670`) on the ② header, whose page LSA is temporary, and `log_can_skip_undo_logging` asserts on a temporary-LSA page. The PR changes neither `log_manager.c` nor `disk_set_creation`, and the ② header LSA handling is unchanged, so source attributes this to base. We did not run it on a base build. The PR's renamedb test (C11) ran only on release, where the assert is compiled out. Suggest a separate issue.
- **E2 (source only):** `pgbuf_is_temporary_volume` → `xdisk_get_purpose` → `disk_get_volpurpose` still asserts `disk_is_valid_volid`. That is the same window that commit 9 (`87de5ae581`) closed for the new callers, here for the existing callers `pgbuf_flush_checkpoint` and `pgbuf_bcb_flush_with_wal` during a concurrent failed volume add (debug builds).
- **E3 (source only, low reachability):** in SA mode, a checkpoint that falls due at `log_sysop_end_final` inside `addvoldb -S` runs `xboot_find_last_permanent` → `disk_lock_extend` while the same thread holds the non-recursive `mutex_extend`. This exists in base, and the PR correctly keeps its new barrier `SERVER_MODE`-only.
- **E4 (source only):** `disk_set_checkpoint` still uses `pgbuf_flush`, so a concurrent background flush can leave an older `chkpt_lsa` in any volume header that a backup copies. The effect is conservative.
- Also pre-existing and already noted by the author or by CBRD-28849: SA-mode `dwb_synchronize` does not fsync volumes; ② header pages are written without DWB, so the header can tear; `logpb_checkpoint` and `logpb_backup_for_volume` pass `vdes` as a volid to `fileio_get_volume_label`.

## Coverage and verification

Coverage table: [pr-8961-review-coverage.md](pr-8961-review-coverage.md). Every changed path has an owner, and both shared questions got two independent answers.

Checks run by the coordinator:

| Check | Command or source | Result |
| --- | --- | --- |
| Debug build of the head | `CMAKE_BUILD_PARALLEL_LEVEL=8 just configure-build-and-install` (preset debug_gcc) at `7eeb0302f42b` | Passed (exit 0). No warning in the changed files. |
| Static check | `cubrid-static-check 45d07efdc822 7eeb0302f42b` | cppcheck clean. One clang-tidy branch-clone (N5). One large complexity increase (`disk_format` +8 CCN). |
| New TC cbrd_27625 at TC head `67accd8f76` | native cubrid-testkit shell, contained (`TESTKIT_NATIVE=shell TESTKIT_CONTAIN=1`), debug build of the head | 2/2 OK; verifier passed. `Num_DWB_flush_block` delta 3 (< 32). |
| New TC cbrd_27626 at TC head `67accd8f76` | same | 3/3 OK; verifier passed. check1 writes 17,815, sync_all 4 (≤ 18); check2 A=6, B=6; check3 B=A=423 (141 per round). |
| E1 replay | SA `createdb`, `addvoldb -S -p temp`, `renamedb` on the head debug build | Assert at `log_manager.c:4622`, rc 254 (pre-existing by source). |
| TC rules check | `cubrid-tc-rules-check --branch 67accd8f76… --base 29b785d6ef…` | PASS. Shell rules are not implemented, so both files were skipped and reviewed by hand. |
| CI at the engine head | `cubrid-ci status 8961`, `cubrid-tc-health pr 8961 --head 7eeb0302f42b` | Builds (release, debug), test_sql, test_medium and lint checks passed. test_shell and test_sql_by_cci failed: 3 TCs, all PR-unrelated (2 strict flaky, 1 untriaged repeated failure seen in 77 other PRs), 0 suspected new. The new TCs were not among the failures. Check TC PRs fails as the TC Merge Gate (expected until merge). |

Not run:
- The TCs on a base build. The base NOK is cited from the author and from reviewer xmilex-git's independent container runs: cbrd_27626 3 NOK at `45d07efdc822`; cbrd_27625 NOK with about 130 flushes.
- A release build.
- Power-loss emulation.
- The N1 EIO injection and the N2/N3 latency probes.

## Unverified risks and dropped candidates

- N1 stays an unverified, non-material risk. It needs EIO on the restore write or fsync, then an OS or power crash before the next ② header sync. The author acknowledges it. Cheapest check: strace `-e inject=fsync:error=EIO` on the ② fd after the CLR during a failed `addvoldb`, then observe that no further ② fsync happens while `chkpt_lsa` advances.
- Dropped or merged candidates:
  - Storage C1 and concurrency C-1 merged into N2. Storage claimed base had no checkpoint wait on extenders; that is incorrect, because base waited at 7761.
  - Storage C2 became N3.
  - Recovery R1, concurrency C-4 and storage C3 merged into N1.
  - Concurrency C-2 became N4. Concurrency C-3 became E2. Recovery O1 became E3, O2 became E1 (reproduced), and O3 became E4.
  - TC: TC-1 → T1 (re-graded from the reviewer's P2 to P3 metadata, because it is a PR-title fix enforced at merge time, not a test defect); TC-2 → T5 (re-graded P2 → P3, documentation of scope); TC-3 and TC-4 → T2; TC-5 → T3 (the view-merge part of TC-5 was not verified and is dropped); TC-6 → T4; TC-9 → T6. TC-7, TC-8, TC-10, TC-11 and TC-12 were dropped as style or informational.
- Rejected hypotheses (all reviewers): barrier deadlock through `LOG_CS`, latches or checkpoint flags; ② header left only in DWB without an fsync; double unfix or leaked fix in `disk_format` or `disk_set_link`; a link left pointing at a removed volume after a runtime failure; a CS_MODE link error; unsynced ② pages after restart recovery or at shutdown; restoredb affected; backup missing ② contents; an infinite loop in `pgbuf_flush_and_wait` in SA; a hot-path cost in `fileio_write_or_add_to_dwb` (its only callers are format, expand, copy and reset).

## Budget accounting

- Mode: bounded. No hard cap was enforced; per-reviewer targets were set in the prompts.
- Four Claude Code subagents at xhigh effort. Reported subagent token totals:

| Reviewer | Model | Tokens | Duration |
| --- | --- | --- | --- |
| recovery | opus | 362,767 | 21.7 min |
| concurrency | sonnet | 83,299 | 18.5 min |
| storage | sonnet | 75,992 | 18.4 min |
| tc | opus | 278,485 | 17.4 min |

- No retries and no continuation agents.
- Coordinator usage is unmeasured. The coordinator spent its time on the build (about 15 min wall time), the static check, two contained TC runs (19 s and 68 s), the E1 replay, CI evidence and adjudication.
- Targets: each reviewer was asked for about 30–45 minutes, and all finished within that.
