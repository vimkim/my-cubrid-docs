# Code review: CUBRID/cubrid#9103 and CUBRID/cubrid-testcases-private-ex#5657 (CBRD-28304)

- **Goal:** first full review of engine PR [CUBRID/cubrid#9103](https://github.com/CUBRID/cubrid/pull/9103) ("Create volumes added after the backup in the restored directory on restoredb -u", author hornetmj) and its shell testcase PR [CUBRID/cubrid-testcases-private-ex#5657](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/5657).
- **Engine snapshot:** base `develop` = merge-base `7ee2c5f87b558abecb5881f6192640bdbadf8ccc`, head `01722a217c5c1566ffe5d3b76c603362090a7f1d`. Comparison `git diff 7ee2c5f87b558abecb5881f6192640bdbadf8ccc 01722a217c5c1566ffe5d3b76c603362090a7f1d` (6 files, +279/-27, patch sha256 `027711076f858fb040ace03e55b080ed8a7621c1675bdaf6ca067382543f630f`).
- **TC snapshot:** base `ff95c088506b9e9a7b11d7cbbb20bf7a06e3a172` (= merge-base), head `3043eff084023c5cee5b5924ed0f1ae970dd3635` (1 file, +147).
- **Review date:** 2026-12-12 (Asia/Seoul).

## Verdict and follow-up

| Item | Result |
|---|---|
| Engine #9103 verdict | `no-confirmed-findings` |
| TC #5657 verdict | `no-confirmed-findings` |
| Confirmed findings | 0 (P0 0 / P1 0 / P2 0 / P3 0) |
| Blocking count | 0 |
| Follow-up review required | **no**. The one material risk (U-1) is a residual crash-window gap. It is not a regression against the base, and the probes could not construct its precondition. It is recorded as optional hardening. |

The fix does what it states. On the PR head debug build, `restoredb -u` puts the volume added after the backup into the restored directory B in both scenarios, with A still present and with A gone. The original A/x001 keeps its content, inode and mtime, and the restored database opens only B. The new TC passed 6/6 in gha-ci on the exact head and TC revision. All other CI failures match the baseline run on the merge-base exactly.

## What the change does and what it relies on

`logpb_restore()` calls `log_recovery_set_volume_relocation(db_fullname)` when `-u` (`newvolpath`) is given. `log_recovery()` clears the state in its `scope_exit`. `log_recovery_relocate_volume_label()` maps a logged volume path to `dir(db_fullname)/basename`. That is the rule `fileio_get_next_restore_file()` already applies to backup volumes. The mapping is applied in four places:

- the redo of `RVDK_NEWVOL`, which now also fails on a `fileio_format()` error (base ignored it);
- the header-image redo of `RVDK_FORMAT`, which renames both the volume name and the next-volume name;
- the undo of `RVDK_FORMAT`;
- the split undo and redo of `RVDK_LINK_PERM_VOLEXT` and `RVDK_CHANGE_CREATION`, where undo never fails.

| Affected behavior | Safety fact | Source | Evidence |
|---|---|---|---|
| Relocation state lifetime | It is set only on the SA-only restore path, idempotently once per backup level. It is cleared on every `log_recovery()` exit. Every error exit of `logpb_restore()` ends the utility process. Runtime rollback of an addvol sees the flag off and uses the logged label, as before. | `log_page_buffer.c:10080-10084`, `log_recovery.c:794-803`, `network_interface_cl.c:4537-4549`, `boot_sr.c:2322-2326` | Level 3 (recovery and HA reviewers, independently) |
| Same directory as the backup volumes | Same formula and same `db_fullname` string as `fileio_get_next_restore_file()`. This holds for a doubled slash, the root directory `/dbname`, relative paths and a bare name. The `PATH_MAX` boundary (4095 fits, 4096 fails with -117) is exact. | `file_io_backup.c:2894, 3944-3945`, `log_recovery.c:3502-3536` | Level 4: a program linked to the production `libcubridsa` calls the new functions (systems reviewer, `reloc_probe*.out`) |
| NEWVOL redo collision check | `fileio_find_volume_descriptor_with_label()` is an exact `strcmp`. A volume added during a fuzzy backup is mounted under the identical relocated label with the same volid, so no false `-124` occurs. A basename collision with another mounted volume stops with `ER_BO_VOLUME_EXISTS` before any file is touched. | `disk_manager.c:1273-1295`, `util_func.c:132-134` | Level 3 |
| Header var-area rewrite during FORMAT redo | The setters check the size first and `memmove` inside the image. A name that points into the header is never copied onto itself. No later redo writes raw bytes into the name area; every later writer uses struct fields or the setters. | `disk_manager.c:1510-1548, 5658`, header writers at `:585, 693, 708, 740, 946, 1091, 1172` | Level 3 |
| CLRs from restore-time undo | The LINK and CHANGE_CREATION CLRs carry the logged undo image and are redone through the undo function, gated by page LSA. The LINK undo image is the previous next-name, normally empty. The FORMAT undo is logical and logs only `RVLOG_OUTSIDE_LOGICAL_REDO_NOOP`, so no replay can delete A. | `log_recovery.c:362-407`, `log_recovery_redo.hpp:396-401`, `disk_manager.c:1409-1411` | Level 3 |
| Parallel redo and concurrency | Restore runs in SA, where redo is synchronous and parallel redo is compiled out. In `cub_server` the globals are never written, so they read as a constant `false`. NEWVOL and FORMAT are sync-redo records anyway. | `log_recovery_redo_parallel.hpp:351-356, 394-417`, `log_recovery.c:583-607`, `cubrid/CMakeLists.txt:489` | Level 3 |
| `_vinf` and the volume chain after restore | With `-u`, boot walks the header chain, not `_vinf`. LINK and FORMAT redo write B names. `_vinf` is rebuilt from the chain on the next boot (count mismatch). | `boot_sr.c:1029-1033, 1072-1131` | Level 5: probe P1, where spacedb and `_vinf` list only `vol_b/..._x001` |
| HA and log consumers | No HA, CDC, flashback, copylogdb or applylogdb code reads these `RVDK_*` records. The `RV_fun` indexes and the log format are unchanged; only the function pointers are swapped. | grep of `log_applier*.c`, `log_writer.c`, `flashback.c`, `replication.c` | Level 2; HA is not affected |
| Behavior change on ordinary crash restart | A NEWVOL `fileio_format()` failure (disk full, missing directory) now stops restart with a fatal redo error. Base continued, and the release build silently skipped that volume's page redo. Without relocation, the new LINK and CHANGE_CREATION redo errors cannot fire, because the names were size-checked before logging. | `disk_manager.c:1282-1291`, `log_recovery.c:482-500`, `disk_manager.c:906-911, 1059-1064` | Level 3. Intended and stated in the PR. Recorded as note N-1 |

## Confirmed findings

None.

## Unverified risks (non-blocking)

### U-1: the relocation is not durable; a later replay without the flag could format the old path A

- **Raised independently by:** recovery reviewer (opus, R-1, proposed P2), HA reviewer (sonnet, H-1, proposed P2/P3) and systems reviewer (S-1, P3).
- **Source argument:** after `log_recovery()` clears `is_restore_incomplete` (`log_recovery.c:1017-1044`), the end-of-recovery checkpoint can still be deferred to `log_run_deferred_restart_checkpoint()` at `boot_sr.c:2510`. If restoredb dies abnormally inside that window and the copied log header has `is_shutdown == 0`, the next normal start runs crash recovery from the old `chkpt_lsa` with relocation off. The `RVDK_NEWVOL` redo then looks up `A/<db>_x001`. The volume is mounted as B, so the lookup misses, and `fileio_format()` deletes and recreates A and rebinds the volid slot (`file_io.c:1995-2010, 5578-5601`).
- **Coordinator replay:** inconclusive. The precondition could not be constructed.
  - **P2** (log copied after a clean shutdown): restoredb was killed at `log_run_deferred_restart_checkpoint` with `deferred=1`, but the header showed `is_shutdown=1`. A normal start then ran no redo, A kept inode, mtime and md5, and the data was intact. The window is closed for this input.
  - **P3/P4** (log copied after a crash: SA addvoldb killed at `log_final`, or `cub_server` killed with `kill -9` after addvoldb -C): restoredb -u replayed no add-volume record at all (no `disk_rv_redo_dboutside_newvol` or `log_recovery_relocate_volume_label` call). A plain restore of the same log gives 1000 rows and no x001. So no NEWVOL record was in the restore's redo range, and the normal start after the killed restore never formatted A.
  - That second behavior does not involve the files this PR changes. It is listed as observation O-1 and is not attributed to this PR.
- **Attribution and impact:** not a regression. In base, every `restoredb -u` with A present already formats and overwrites A, deterministically. The PR shrinks this to a double-fault window that the probes did not reach.
- **Suggested hardening (optional):** make NEWVOL redo idempotent by volid. Skip the format when `fileio_get_volume_descriptor (vhdr->volid) != NULL_VOLDES`, whatever the label. Or do not clear `is_restore_incomplete` until a checkpoint past the restore's redo range is durable.

### U-2: theoretical basename collision in FORMAT undo (systems reviewer S-2)

- **Preconditions:** two permanent volumes with the same basename in different directories (`addvoldb -n/-F`), and an interrupted addvol that logged the FORMAT undo but not NEWVOL, during `restoredb -u`.
- **Risk:** the relocated undo could unformat the other volume's restored file. Only NEWVOL redo has the `-124` guard.
- **Status:** source only, extremely contrived, not reproduced.

## Notes (non-blocking)

- **N-1:** the stricter NEWVOL `fileio_format()` failure applies to every crash recovery, not only `-u` (R-2, H-2, S-3). That is better for a committed addvol, which base lost silently, and stricter for an addvol that was in flight at the crash. Worth one line in the PR text or release notes.
- **N-2:** the flag is cleared only by `log_recovery()`. If recovery is skipped (`force_restart_to_skip_recovery`), it stays set for the rest of the process; `restoreslave` then calls `db_restart` in the same process (H-3). Clearing it on the boot error or skip path would harden this.
- **N-3:** `disk_rv_undo_format()` keeps the error from a failed relocation (`ASSERT_ERROR_AND_SET (ret)`) while the logical-undo caller ignores the return value. This is reachable only with a relocated name of 4096 characters or more (S-4).
- **N-4:** `log_recovery_relocate_volume_label()` has no unit test. `unit_tests/log_recovery` links `cubridsa`, so it is directly testable: flag on and off, root directory, `PATH_MAX` overflow.

## TC #5657 review (`shell/_06_issues/_26_2h/cbrd_28304/cases/cbrd_28304.sh`)

**Result:** follows the shell rulebook in substance. Placement fits Jira type "Correct Error". The DESCRIPTION block, `init`/`finish`, abort with `write_nok` + cleanup + `exit 1`, `< /dev/null` on prompting commands, and an anchored spacedb check are all present. It exercises the bug path: backup → addvoldb → rows → databases.txt to `vol_b` → `restoredb -u`.

**Checks run:**

- `cubrid-tc-rules-check --branch 3043eff084023c5cee5b5924ed0f1ae970dd3635 --base ff95c088506b9e9a7b11d7cbbb20bf7a06e3a172` exits 0. The shell file is `skipped` because the checker does not implement shell rules, so the format was reviewed by reading.
- `bash -n` exits 0.

Non-blocking notes:

- **T-1:** the claimed before-fix result ("debug NOK 3 · OK 3") does not reconcile with the DESCRIPTION, which predicts 5 failing checks, or with the Jira reproduction table, which gives at least 4. Please attach the raw pre-fix `cbrd_28304-N : OK/NOK` lines. Check [1-2] compares bytes only; adding inode and mtime would make it discriminate.
- **T-2:** behaviors the TC does not run: two addvoldb calls, `-F` to a third directory, the root-directory case, the `-124` collision, and release mode. The TC PR does not state why they are left out (`test-perspectives.md`).
- **T-3:** the TC PR title still holds `Draft: TC changes for PR`. It must be replaced before the final merge (`shell/AGENTS.md`).
- **T-4:** `x001.orig` (20 MB) is not removed on the abort path (`cleanup()` does not include it).
- **T-5:** the data check is only `count(*)`. `sum(id)` or `cubrid checkdb` would also validate the rewritten volume chain.
- **T-6/T-7/T-8:**
  - commit messages without a body;
  - the `cubrid_createdb` result is not checked;
  - `cd` without `|| abort`;
  - dead `< /dev/null` before the heredoc on `csql`.

## CI evidence (gha-ci run [48518628277](https://github.com/CUBRID/cubrid/actions/runs/48518628277))

**Provenance:** the run's `headSha` dd84074ab8 is the workflow ref of an `issue_comment` trigger. The tested revisions are engine `01722a217c5c…` and TC `tc/pr-9103 @ 3043eff084…` (gate, build and plan logs).

| Suite | Result | Attribution |
|---|---|---|
| shell: new `cbrd_28304` | **PASS 6/6** (debug, 18.9 s) | The fix's purpose test |
| shell: `cbrd_28399`, `bug_bts_14288` | fail | Already failing on develop (fails in the baseline run 48580344472) / flaky tranlist race; unrelated |
| shell: shard 28 (78 TCs) | **not run** | Infra failure: GitHub App token HTTP 503. Includes `cbrd_23642` (`restoredb -d … -u`) and backup/addvoldb TCs. Coverage gap below. |
| medium: 3 TCs | fail | Identical set fails on the merge-base baseline |
| sql: 157 TCs | fail | Identical set to the baseline (0 PR-only) |
| sql_by_cci: 2006 | fail | Identical set to the baseline (0 PR-only) |
| Check TC PRs | fail | TC Merge Gate, expected while TC PRs are open |

`cubrid-tc-health pr 9103 --head 01722a217c…` reports `all_pr_unrelated: true` and 0 `likely_new`.

## Coverage and verification

Coverage table: [coverage.md](coverage.md). Every changed path has an owner. Shared question Q1 (later or interrupted replay touching A) was answered independently by recovery (opus) and HA (sonnet). Both arrived at U-1 with the same root cause.

Checks actually run:

| Check | Revision / config | Result | Artifact |
|---|---|---|---|
| `just configure-build-and-install` (`CMAKE_BUILD_PARALLEL_LEVEL=8`, preflight free 193 GiB) | head `01722a2`, `debug_gcc` | pass; no warnings in changed files | `evidence/build.txt` |
| `-O2 -DNDEBUG -Wall -Werror` compile of the 4 changed `.c` files (SA and SERVER) | head | No diagnostic in PR hunks. Pre-existing `stringop-truncation` at `disk_manager.c:6615` and `log_page_buffer.c:7320`. CI release build passed. | `evidence/werror-result.txt` |
| GNU indent 2.2.11 `-l120 -lc120` on the 6 changed files | head | no diff | systems reviewer |
| Relocation-rule probe linked to the production `libcubridsa` | head debug | identical to the backup rule in all cases | `evidence/reloc_probe.out` |
| P1 purpose scenario (SA): A kept, and A gone | head debug | restoredb rc 0; A x001 content, inode and mtime unchanged; volume 1 = B; 31000 rows in both scenarios | `evidence/probe/p1_purpose.sh`, `p1_head.out` |
| P2 U-1 window, clean-source log | head debug | `deferred=1`, `is_shutdown=1`; normal start safe, A unchanged | `evidence/probe/p2_*` |
| P3/P4 U-1 window, crashed-source log (SA and server) | head debug | inconclusive: restore replayed no add-volume record (O-1) | `evidence/probe/p3_*`, `p4_*` |
| TC rules check, `bash -n`, shellcheck | TC `3043eff` | 0 errors (shell skipped by checker) | tc-ci reviewer |
| CI attribution against the merge-base baseline | run 48518628277 against 48580344472 | no PR-attributable failure | tc-ci reviewer |

### Not run, and limits

- The new TC was not run locally through the testkit. The CI pass at the exact revisions and the SA probe P1 cover it.
- No base-build replay of the before-fix behavior (T-1).
- Release mode was checked only by the CI release build, plus the manual `-Werror` compile of the changed files.
- Shell shard 28 did not run on this head (infra). `cbrd_23642` (`restoredb -d … -u`) is the most relevant unrun TC.
- Windows path behavior (`PATH_MAX` 256) was not evaluated.
- The CMS/cubridmanager submodule was not inspected (empty checkout).
- **O-1 (out of scope, not attributed):** with an active log copied from a crashed source, `restoredb -u` replayed none of the log tail: 1000 of 31000 rows, no added volume. This is in the restore end-of-log logic, which the PR does not touch. It was not compared against base.

## Dropped and merged candidates

- **recovery (R-1, R-2):** R-1 merged into U-1. R-2 merged into N-1.
- **HA and concurrency (H-1..H-3):** H-1 merged into U-1, H-2 into N-1, H-3 into N-2.
- **systems and storage (S-1..S-4):** S-1 merged into U-1, S-2 is U-2, S-3 merged into N-1. S-4 is split: N-3, with the other items dropped as unreachable or cosmetic.
- **TC and CI (T-1..T-9):** all non-blocking TC notes. T-9 (shared `databases.txt` edit) is not a rule violation.
- **Rejected with evidence:**
  - stale state leaking into another recovery;
  - header byte-range corruption;
  - CLR replay rewriting the chain to A;
  - FORMAT-undo replay deleting A;
  - parallel-redo data race;
  - `_vinf` left at A;
  - false `-124` for a volume added during a fuzzy backup;
  - CS_MODE build break;
  - stale references to the removed `disk_rv_undoredo_*` symbols.

## Budget accounting

- **Mode:** bounded (no user absolute budget); no hard cap enforced.
- **Agents:** 4 reviewers, 0 retries:
  - recovery: opus, xhigh, about 12 min, 225k subagent tokens;
  - systems-storage: sonnet, about 14 min, 295k;
  - ha-concurrency: sonnet, about 12 min, 325k;
  - tc-ci: sonnet, about 16 min, 280k.
- **Usage:** the token counts are harness-reported per agent. Coordinator usage is unknown.
- **Coordinator time:** build, 4 runtime probes, adjudication and publication.
- **Targets:** all within their time targets.
