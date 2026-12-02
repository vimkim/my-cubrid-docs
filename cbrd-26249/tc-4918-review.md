# TC review: CUBRID/cubrid-testcases-private-ex#4918 (CBRD-26249, develop shell TC for `delvoldb`)

**Goal:** review the shell testcase that the TC-sync PR [CUBRID/cubrid-testcases-private-ex#4918](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/4918) adds for the engine change [CUBRID/cubrid#8544](https://github.com/CUBRID/cubrid/pull/8544) (new stand-alone utility `cubrid delvoldb`). Decide if it is a placeholder or a real TC. Check that it catches what #8544 changes, including the fixes for findings F1 and F3 of the engine review ([pr8544-review.md](pr8544-review.md), [pr8544-delta-review.md](pr8544-delta-review.md)).

**Main result:** this is a real TC, not a placeholder. Although the title says "Draft", the PR adds a 191-line shell TC `cbrd_26249.sh` with 25 checks on a debug build (15 on release). It also adds `delvoldb` to the `cubrid` utility list answer of `bug_bts_15912`. The TC covers every user-visible behavior of #8544: the refusals, deletion of the last TEMP-purpose and DATA volume, volid reuse, crash recovery at FI 100003/100004, restore replay, the leftover-file message (F3), and the relocated `restoredb -u` of a rolled-back deletion (F1). Every message string, FI id and the utility-list order match the engine at the current #8544 head `7d49f6924a`. Gha-ci passed both TCs at the exact pair (engine `7d49f6924a`, TC `793740d9ee`). Two non-blocking remarks: the FI-100003 steps do not prove that the fault injection stopped `delvoldb`, and the DESCRIPTION overstates how the TC behaves on a build without the change.

## Verdict and follow-up

- **Verdict:** `no-confirmed-findings`. Proposed GitHub review: `APPROVE`, with two optional inline remarks.
- **Follow-up review required:** no. A new review is needed only if the TC changes. Merge note: the `bug_bts_15912` answer change fails on `develop` until #8544 merges, so the two PRs must merge together. #8544 is now `CONFLICTING` against `develop`. If its rebase changes a `delvoldb` message or the utility list, rerun both TCs.

## Snapshot

| Item | Value |
|---|---|
| PR | [CUBRID/cubrid-testcases-private-ex#4918](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/4918), author `app/cubrid-tc-sync-bot` (TC commits by the #8544 author), `tc/pr-8544` → `develop`, not a GitHub draft, approved by `lht1199` |
| Head | `793740d9ee51cf7abb1462de35392498d30bd8bb` (merge of `develop`; the last TC content commit is `14c89976cf`) |
| Merge base / base tip | `b1c373e9315481f59751ba217ded3fb7ab0da03d` / `0c6a7c045466055d4fd4e0bc3c2024b95f32fd41` (`git merge-tree` clean) |
| Engine PR | [CUBRID/cubrid#8544](https://github.com/CUBRID/cubrid/pull/8544), head `7d49f6924ab271ea43c3d0aae604dbcf530a979e` (base `develop`, `APPROVED`, `CONFLICTING`) |
| Changed paths | `shell/_06_issues/_15_1h/bug_bts_15912/cases/cubrid.answer` (+1), `shell/_06_issues/_26_1h/cbrd_26249/cases/cbrd_26249.sh` (+191, new) |
| TC file | sha256 `aa83a0d16263f3bde84c6292cd2609bead527fd90ea64e3580b03b73cb5c3550` (copy saved in the draft dir as `cbrd_26249.sh.head`) |

## Placeholder or real TC

The TC is real. The title comes from the TC-sync bot template ("Draft: TC changes for PR …"), but the branch has three content commits (`f0d653b6e2`, `59157e2320`, `14c89976cf`) on top of the bot's init commit. The companion public PR [CUBRID/cubrid-testcases#4210](https://github.com/CUBRID/cubrid-testcases/pull/4210) has 0 changed files. It is the empty TC-sync branch and is outside this review.

## What #8544 changes and what a TC must catch

`cubrid delvoldb [-i volid] db` (stand-alone only) deletes the last permanent volume (DATA or TEMP purpose) when it has no used sectors. It refuses volume 0 and any volume that is not the last, and asks for confirmation. The deletion is logged (`RVDK_DELETE_VOLUME`): a crash before the sysop commit rolls it back, and a crash after it is completed by the next start. Restore replays the deletion. The fixes from the engine review add these behaviors: F1, a relocated `restoredb -u` of a rolled-back deletion keeps the new path in `_vinf`; F3, a volume file that cannot be removed is reported (`DELVOLDB_MSG_FILE_LEFT`). A TC must check each user-visible behavior and both fixes.

## TC content review

| Step | Checks | Fails without the behavior? |
|---|---|---|
| 1. Refusals | `refuse_not_last_volume`, `refuse_first_volume`, `answer_n_keeps_volume`: message texts (utils.msg set 54, msgs 44, 42, 35), file kept, `rc≠0` on "n" | yes, each greps the exact message |
| 2. Delete T then D | rc 0, file gone, `spacedb` count, `_vinf` has neither name, `checkdb`, `addvoldb` reuses id D | yes |
| 3. Crash (debug) | FI 100004 (`_vinf` removed too): restart finishes the delete. FI 100003: restart keeps T, deleting again works, `checkdb` | 100004 yes. For 100003 see N-1 |
| 4. Restore replay | backup, delete T and D, add D at 128M, `restoredb` to end of log: count D+1, T gone, D is 128 MiB, `checkdb` | yes. The 128M size shows the restore did not bring back the old 20M D |
| 5. File left (non-root) | `chmod a-w` dir: rc 0, deletion done, file still there, path printed with "could not be removed" (msg 37), `checkdb` | yes. Fails on the pre-F3 engine (no message) |
| 6. F1 (debug) | backup, FI 100003, restart rolls back (writes CLRs), `databases.txt` vol path → `new/`, `restoredb -u`: `new/…_vinf` names `new/dv26249_x00T`; with the old files moved away, `spacedb`/`checkdb` pass | yes on the pre-F1 engine (engine review P1 replay: `_vinf` kept the old path, `spacedb` rc=1). Also see N-1 |

The `bug_bts_15912` answer adds `delvoldb` between `deletedb` and `diagdb`. This is the same position as the "Available administrator's utilities" list in `msg/en_US.utf8/utils.msg` at `7d49f6924a` (lines 162-174).

**Engine cross-check at `7d49f6924a`:** FI ids `FI_TEST_DISK_MANAGER_VOLUME_DELETE_BEFORE_COMMIT = 100003` and `…AFTER_COMMIT = 100004` (`src/base/fault_injection.h:68-69`). Both use `fi_handler_random_exit` with `fi_exit_now = 1` (`disk_manager.c:2698`), so they always fire. The hidden `fault_injection_action_prefer_abort_to_exit` defaults to true, so the process aborts and can leave a core. This explains the TC's `rm -f core core.*`.

**Suite conventions:** `init.sh` sourced, `init test`, `finish` at the end. The TC uses a private conf through `CUBRID_CONF_FILE` and removes it, so the shared `cubrid.conf` is never edited. Each step calls `do_cleanup` (`deletedb` and `rm -rf` of the work dir). Every utility call is bounded by `timeout 300`, with no fixed sleeps and no loops. The debug-only steps are gated by `cubrid_rel | grep -q "debug build"`, an idiom used by 4 other shell TCs. Step 5 is skipped as root. The `databases.txt` edit in step 6 rewrites only the TC's own entry, and the TC removes that entry even if `deletedb` fails. The DB name `dv26249` is unique. Folder `_26_1h` matches its 28 neighbours. `bash -n` is clean.

## Confirmed findings

None.

## Non-blocking remarks

| ID | Kind | File:line | Remark |
|---|---|---|---|
| N-1 | coverage hardening | `cbrd_26249.sh:110-114`, `:170` | The FI-100003 steps do not prove that the fault injection stopped `delvoldb`. `crash()` only rules out success (`grep "has been deleted"`), and step 6 checks nothing. If `delvoldb` fails before the FI point for another reason (rejected conf, early error), `crash_100003_restart_keeps_volume` passes and the step 6 checks pass without any rollback. Step 6 then no longer tests F1. With the default `fault_injection_action_prefer_abort_to_exit=true`, a real FI stop exits with SIGABRT, and `timeout` reports 134. Suggest saving `rc=$?` after the FI run and adding `[ $rc -ge 128 ]` to the checks (or a `write_nok` like the one at line 115). |
| N-2 | nit, DESCRIPTION | `cbrd_26249.sh:11-12` | "A build without the change has no delvoldb, so every case fails there" is not exact. On such a build, the `checkdb` checks, `crash_100003_restart_keeps_volume`, `restoredb_succeeds` and all five step 6 checks still pass, because nothing was deleted or rolled back. The TC as a whole is still NOK on that build. "the delvoldb checks fail" would be accurate. |
| N-3 | note | `cbrd_26249.sh:113`, `:172` | `rm -f core core.*` removes only cores in the case dir. This works when `core_pattern` writes to the cwd, as in gha-ci (4 PASS runs). A runner that collects cores elsewhere could flag the intended abort. No change needed for gha-ci. |

Not covered, and acceptable for a regression TC: F2 (double crash during rollback with DWB off needs gdb to place the second crash), FI 100005 (`BEFORE_UNLINK`), an interactive delete without `-i`, and a used (non-empty) volume refusal (msg 34). The used-volume refusal is cheap to add (insert rows until the last DATA volume has pages) if the author wants it.

## Checks performed

| Check | Evidence | Result |
|---|---|---|
| Placeholder vs real | `diff.patch`, PR commits | real TC, 3 content commits |
| Message texts, FI ids, FI handler | `git show 7d49f6924a:msg/en_US.utf8/utils.msg`, `src/base/fault_injection.{h,c}`, `src/storage/disk_manager.c:2698-2790` | all match |
| Utility list order | `utils.msg:162-174` vs `cubrid.answer` | match |
| `init.sh` helpers | `CTP/shell/init_path/init.sh` (`write_ok`, `write_nok`, `finish`, `restore_all_conf`) | used correctly |
| Neighbour TCs | `_26_1h/*`, `_26_2h/cbrd_27151` (FI and debug gating) | conventions match |
| Shell syntax | `bash -n` on the head file | clean |
| Merge with `develop` | `git merge-tree` against `0c6a7c0454` | clean |
| CI, exact pair | `cubrid-tcc history`: run `45974073551` (engine `7d49f6924a`, TC `793740d9ee`, `linux_shell_64bit_optdebug`) | `cbrd_26249` PASS, `bug_bts_15912` PASS. The only shell failure in that run is `_26_2h/cbrd_27780` (not this TC) |
| CI, earlier heads | runs `45848256460`, `45767654652`, `45339539025` | `cbrd_26249` PASS in each |
| TC PR checks | `gh pr checks 4918` | none reported on `tc/pr-8544` (expected; TC runs through the engine PR's gha-ci) |
| Engine PR checks | `cubrid-ci status 8544` | build debug/release and `test_medium` pass. `test_shell`, `test_sql`, `test_sql_by_cci` and "Check TC PRs" fail; this TC passes in that run |

## Limitations

- CUBRID was not built or run for this review. The pre-fix behavior (no `delvoldb`, pre-F1, pre-F3) is reasoned from the code and the engine review's probe replays, not from a new run.
- Gha-ci ran a debug build only, so the 15-check release path is supported only by the delta review's local `release_gcc` run at `f0d47c1709`.
- Step 5 is skipped when the runner is root. If gha-ci runs shell TCs as root, CI never runs the F3 check. I did not check the CI runner's uid.
- #8544 is `CONFLICTING`. Its post-rebase head was not checked against this TC.

## Proposed GitHub review (not posted)

**Event:** `APPROVE`

**Body:**

```
판정: APPROVE (확인된 결함 없음)

주요 발견
- placeholder가 아닌 실제 TC입니다. `cbrd_26249.sh`가 #8544의 동작을 모두 검사합니다: 거부(마지막이 아닌 볼륨, 0번 볼륨, "n" 응답), 마지막 TEMP/DATA 볼륨 삭제와 volid 재사용, FI 100003/100004 crash 복구, restoredb 재실행, 지우지 못한 파일 경로 출력(F3), 롤백된 삭제의 `restoredb -u` 재배치(F1).
- `bug_bts_15912/cases/cubrid.answer`의 `delvoldb` 위치는 `utils.msg`의 유틸리티 목록과 같습니다.
- 선택 사항 2건을 인라인으로 남겼습니다. FI 100003 단계에서 delvoldb가 실제로 FI에서 멈췄는지 확인하는 검사가 없습니다.

검증
- `7d49f6924a` 기준으로 메시지 문자열(utils.msg set 54), FI id 100003/100004, `fi_exit_now = 1`을 대조했습니다.
- gha-ci run 45974073551(엔진 `7d49f6924a`, TC `793740d9ee`)에서 `cbrd_26249`와 `bug_bts_15912`가 모두 PASS입니다.
- `bash -n` 결과와 `develop`과의 merge-tree가 모두 clean입니다.

한계
- 이번 리뷰에서는 빌드나 실행을 하지 않았습니다.
- `bug_bts_15912` 답 변경은 #8544 머지 전의 develop에서 실패합니다. 두 PR을 함께 머지해야 합니다.
- #8544는 현재 CONFLICTING 상태입니다. rebase에서 메시지가 바뀌면 다시 확인이 필요합니다.
```

**Inline comments:**

- `shell/_06_issues/_26_1h/cbrd_26249/cases/cbrd_26249.sh:114`

  ```
  (선택) 여기서는 "has been deleted"가 없는 것만 확인합니다. 설정 오류 같은 다른 이유로 delvoldb가 FI 지점 전에 실패해도 `crash_100003_restart_keeps_volume`은 OK가 됩니다. 기본값 `fault_injection_action_prefer_abort_to_exit=true`에서 FI로 멈추면 SIGABRT로 끝나고 rc가 134입니다. 110행에서 `rc=$?`를 저장하고 `[ $rc -ge 128 ]`도 확인하면 FI가 실제로 동작했음을 보장할 수 있습니다.
  ```

- `shell/_06_issues/_26_1h/cbrd_26249/cases/cbrd_26249.sh:170`

  ```
  (선택) 6번 단계는 F1 회귀를 잡는 핵심이지만 여기서 delvoldb의 결과를 확인하지 않습니다. FI 전에 실패하면 롤백이 일어나지 않아도 이후 검사가 모두 OK가 됩니다. 114행과 같은 rc 확인(`-ge 128`, "has been deleted" 없음)을 추가하면 좋겠습니다.
  ```
