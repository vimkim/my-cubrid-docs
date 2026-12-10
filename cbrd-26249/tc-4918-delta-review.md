# TC delta review — CUBRID/cubrid-testcases-private-ex#4918 at `04e2e546309f`

- **Review date (`Asia/Seoul`):** 2026-12-11
- **Earlier report:** [tc-4918-review.md](tc-4918-review.md), at head `793740d9ee`, GitHub `APPROVE`. Engine review at this snapshot: [pr8544-delta2-review.md](pr8544-delta2-review.md).
- **Goal:** decide whether the testcase changes since `793740d9ee` still test CUBRID/cubrid#8544 correctly and reliably.
- **Verdict:** **`no-confirmed-findings`**. `Follow-up review required: no`. GitHub review: `APPROVE`.

**Main result.** Three content commits extend `cbrd_26249.sh` from 25 to 49 checks on a debug build. They close every gap the earlier review listed:
- FI 100005;
- the prompts without `-i`;
- the refusal of a volume with used pages;
- proof that the fault injection, not an earlier failure, stopped `delvoldb`.

They also add new checks for engine behaviour that changed after the approval:
- an id that is not found or not a number;
- the masked password;
- the level 0 backup required after a deletion, including after a crash at FI 100004;
- `restoredb -u` after a committed deletion;
- a restore that finishes a deletion;
- the over-long reply line.

Every message string and FI id matches the engine at `244559bbd7`. The case passed 49/49 locally and passed in CI at the exact engine and TC pair.

## Snapshot

| Field | Value |
|---|---|
| Repository | `CUBRID/cubrid-testcases-private-ex`, PR [#4918](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/4918) (bot `cubrid-tc-sync-bot`, `tc/pr-8544` → `develop`) |
| Base = merge base | `c0aed2ec3e07a266e0d6f135b196043f3731bc9c` |
| Head | `04e2e546309fe3be21b66947e7cfaf5fa526504f` (merge of `develop`) |
| PR diff | 2 files, `+313`: `shell/_06_issues/_26_1h/cbrd_26249/cases/cbrd_26249.sh` (new), `shell/_06_issues/_15_1h/bug_bts_15912/cases/cubrid.answer` (+`delvoldb`) |
| Delta since `793740d9ee` | `85411d61e0` (prove that FI stopped `delvoldb`), `fadb81eebf` (FI 100005, level 0 backup, prompts), `784cb5c490` (refused ids, backup level after a crash, restore without the deleted volume, volume with used pages); `bug_bts_15912` unchanged |
| Engine pair | CUBRID/cubrid#8544 head `244559bbd7bd356be3f59ec6816c0f6625d6d34a` |

## What changed and how it was checked

| Section | New or changed checks | Checked against |
|---|---|---|
| 1. Refusals | Exit code ≠ 0 for each refusal; new `refuse_volume_not_found` (999), `refuse_id_not_a_number` (`abc`) | `utils.msg` 41, 43, 44; `util_sa.c` refusal path |
| 2. Delete | `_vinf` must be non-empty; rows inserted until the last volume has more than 100 used pages, then `refuse_volume_with_used_pages`; `utility_log_hides_password` after `alter user dba password` | `utils.msg` 45; `util_log_write_command` masking. The engine review also checked masking on the real utility log. |
| 3. Crash | `rc >= 128`, with no "has been deleted", required before any crash check (closes the earlier remark 1); 100004 adds `crash_100004_backup_level1_refused`; new `crash 100005 kept`; release builds log `skip:` | FI ids 100003/100004/100005 (`fault_injection.h:68-70`); `logpb_reset_backup_lsa` during recovery |
| 6. `restoredb -u` | Split into `rolledback` (debug) and a new `committed` case: the deletion removes the file in the new directory, not the logged path. `databases.txt` is saved outside `${W}` and restored by an `EXIT` trap. | `disk_delete_volume_finish` deletes the mounted file name. `init.sh` sets no traps, so the trap cannot override the harness. |
| 7. Backup level | Level 1 refused after a deletion; level 0 then level 1 in a new directory pass; `restoredb` from the first level 0 finishes the deletion | `ER_LOG_BACKUP_LEVEL_NOGAPS` path; `disk_rv_complete_delete_volume` at the end of the restore |
| 8. Prompts | Wrong ids reported then `q`; EOF cancels; an 80-character padded id followed by `y` is not an answer (reply buffer `char reply[81]`, so `fgets` stops at 80); `x` asks again, then `YES` deletes; with nothing deletable, the message and exit 0 | `util_sa.c` `delvoldb_read_reply` and confirmation loop. The engine review executed the same edge cases. |

The DESCRIPTION no longer overstates pre-fix behaviour (earlier remark 2). It now says that a build without the change fails every case with "utility-name is invalid".

## Checks run

| Check | Result |
|---|---|
| `bash -n cbrd_26249.sh` at `04e2e546309f` | clean |
| Focused native run: `cubrid-testkit` shell family, contained, one slot, `scenario_disk=on`; engine debug build of `244559bbd7`; TC worktree at `04e2e546309f` | `testkit-focused.py verify`: total 1, success 1, fail 0. **49/49 checks OK.** Section 5 logged `skip:` because the container runs as uid 0. |
| CI, exact pair (`cubrid-tcc history`) | run [48502266499](https://github.com/CUBRID/cubrid/actions/runs/48502266499) (engine `244559bbd7`, TC `04e2e546309f`, `linux_shell_64bit_optdebug`): `cbrd_26249` PASS; `bug_bts_15912` not among the failures |
| PR state | OPEN, `MERGEABLE` against `develop` |

## Observations (non-blocking)

- Section 5 (leftover-file message) needs a non-root user. It runs in CI but not in a root container. That is documented with `skip:`.
- Section 2's used-pages loop inserts up to about 8 × 13 MB. It stops early once the last volume has more than 100 used pages, and the local debug run stayed well within the 1200 s timeout.
- Like the earlier version, the TC does not cover a double crash inside undo or the SA-mode DWB fsync gap (`F4` in the engine review). Neither is practical in a regression TC.

## Follow-up

None for this TC PR. Keep it open until the engine merge handoff (`/cubrid-pr-merge`), as the testcase lifecycle requires.
