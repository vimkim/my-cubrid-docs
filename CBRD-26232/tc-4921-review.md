# TC review: CUBRID/cubrid-testcases-private-ex#4921 (CBRD-26232, temporary-page writeback)

**Goal:** review the private shell TC changes for the engine PR [CUBRID/cubrid#8547](https://github.com/CUBRID/cubrid/pull/8547). That PR adds `temp_writeback_size` and a `pgbuf-temp-writeback` daemon that calls `sync_file_range(WRITE)` on a temporary volume after every 256 temporary pages written. Decide if the TC is real or a placeholder. Then check that it detects the dirty-cache build-up, that the answers match, and how much timing affects the result.

**Main result:** this is a real TC, not a placeholder. It has two parts:

- **Paramdump answers.** One line for the new parameter is added to six answer files of `bug_bts_5423` and `cbrd_26111`. The lines match the engine PR head: the parameter is `PRM_FOR_SERVER` only and the default is 4.0M with 16 KiB pages.
- **New `shell_perf` case `cbrd_26232`.** While a 1M-row index is built, it samples dirty and writeback pages of the temporary volume files with `cachestat(2)` and requires dirty+writeback to stay at or below half of the cached pages.

The script is well built: positive control, bounded sampler, checkdb, core check, cleanup, and `finish` (which restores `cubrid.conf`). It catches the defect only part of the time: the author reports that the pre-fix release build failed in 2 of 4 runs. The author documents this, and it is why the case is in `shell_perf` and not in the gha-ci shell suite.

One problem blocks merge. GitHub reports the PR as `CONFLICTING`, and `git merge-tree` shows conflicts in five `cbrd_26111` answers. Since this branch last merged develop, develop has added `enable_account_policy` and `oos_trigger_threshold` at the same place in the answers. The engine PR also conflicts with develop. The answers must be redone after the engine PR settles where the new parameter goes.

## Verdict and follow-up

- **Verdict:** `changes-required`. The branch cannot merge until it is rebased, and the answer lines must follow the engine PR's final parameter position. The TC content has no defect.
- **GitHub review:** `COMMENT`. The required change is a mechanical rebase that depends on the engine PR resolving its own conflict, and GitHub already blocks the merge, so a blocking review adds little. The lead can raise it to `REQUEST_CHANGES` if the bot branch must be explicitly held.
- **Follow-up review required:** yes, a light delta review after the rebase: the position of the answer lines, plus a new local release run of `cbrd_26232` on the rebased engine (see N-4).

## Snapshot

| Item | Value |
|---|---|
| PR | [CUBRID/cubrid-testcases-private-ex#4921](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/4921), author `app/cubrid-tc-sync-bot` (content by the engine PR author), base `develop` ← `tc/pr-8547` |
| Head | `e0a0155463f10840a9556e9c74c1b7073c1fd8c9` |
| Merge base | `b8bb8829fa8f0d718979fed59094c33326984fc3` |
| Base tip at review | `0c6a7c045466055d4fd4e0bc3c2024b95f32fd41`. The merge has conflicts in 5 files (see F-1), and GitHub reports `mergeable: CONFLICTING` |
| Comparison | `git diff b8bb8829fa8f0d718979fed59094c33326984fc3 e0a0155463f10840a9556e9c74c1b7073c1fd8c9` (sha256 `ccd5a444…96ad77bf2f`) |
| TC content commits | `41186c2dbf47` (answers), `151e7a303c50` (`cbrd_26232.sh`). Later commits only merge develop, and `cbrd_26232.sh` is unchanged since `151e7a303` |
| Engine PR | [CUBRID/cubrid#8547](https://github.com/CUBRID/cubrid/pull/8547), base `develop`, head `2c94f8a92648d1fe250ac65d1eae09b1370df207` (last merged develop at `f58282341388fd26fa83ee649969e580eb78aa40` on 2026-11-26; develop is now 105 commits further on). GitHub reports it as `CONFLICTING` |
| Changed paths | `shell/_06_issues/_11_2h/bug_bts_5423/cases/bug_bts_5423.answer` (+1); `shell/_40_guava/cbrd_26111/cases/{sc2_both_-C,sc2_both_-S,sc2_exclude_ha,sc5}.answer` (+1 each), `sc5_both.answer` (+2); `shell_perf/_40_guava/cbrd_26232/cases/cbrd_26232.sh` (+233, new) |
| Prior engine review | [code-review.md](code-review.md) (head `02bebe817909`, F1 request-flag race; the PR body says commit `b68bcdac3` now reads the flag only atomically) |

## Confirmed findings

| ID | Severity | Location | Trigger | Consequence | Action |
|---|---|---|---|---|---|
| F-1 | P2 | `shell/_40_guava/cbrd_26111/cases/sc2_both_-C.answer:289`, and the same new line in `sc2_both_-S`, `sc2_exclude_ha`, `sc5`, `sc5_both` | After the 11-26 merge, develop changed these answers in `f85552b96` (`enable_account_policy`, #5167), `6ca74aa74` (`oos_trigger_threshold`, #5017) and `1822a3baf` (#5310). The first two append after `mvcc_reevaluate_at_force`, the same place where this PR appends `temp_writeback_size`. | The PR cannot merge (`git merge-tree` shows 5 content conflicts; GitHub reports `CONFLICTING`). The engine PR head `2c94f8a9` also lacks those two parameters and conflicts at the end of the `prm_Def` table. Where `temp_writeback_size` ends up in paramdump depends on how the engine conflict is resolved. If appended at the end, as the `cub_pl` ordinal comment requires, it goes after `oos_trigger_threshold`. A rebase that keeps the line after `mvcc_reevaluate_at_force` would give a wrong expected result. | First resolve the engine PR against develop. Then merge develop into `tc/pr-8547` and put the `temp_writeback_size` line where the engine's paramdump now prints it, in all five `cbrd_26111` answers, both sections of `sc5_both`. Check this against a real `cubrid paramdump` from the rebased build. `bug_bts_5423` greps only `size` lines, and the new develop parameters have no `size` in their names, so its added line stays last and needs no change. |

Evidence: `evidence-merge-and-cachestat.txt` in the PR draft dir.

## Non-blocking remarks

| ID | Kind | Location | Remark |
|---|---|---|---|
| N-1 | convention | `cbrd_26232.sh:55` | Neighbouring `shell_perf` cases, for example `_40_guava/cbrd_25447`, call `parse_build_version` and `write_ok; finish; exit` when `IGNORE_TEST_PERFORMANCE=TRUE` (debug build). The TC's own description says a debug run takes over 4 minutes and passes even on the pre-fix engine. A debug run therefore proves nothing and only uses time. Add the same guard. |
| N-2 | environment | `cbrd_26232.sh:122` | Only `ENOSYS` is treated as "cachestat missing". Docker's default seccomp profile, or another filter, can reject an unknown syscall with `EPERM` instead. The helper then skips every file (`continue`), returns 0 with `max_cache_mb=0`, and the positive control fails with a misleading "temporary volumes cached 0MB". Treat `EPERM` the same way, or return a distinct exit code when no file could be measured, so the result says "not measured". It is unknown whether `shell_perf` runs inside containers. |
| N-3 | discrimination / flake | `cbrd_26232.sh:209` | The check takes the maximum dirty+writeback over the run and compares it with half the maximum cached size. Author data: pre-fix release 69 and 57 MB (NOK), 27 and 12 MB (OK); fixed release 4, 21, 5 and 8 MB, against a limit of about 33 MB. So the case catches the defect about half the time on a shared host. Engine PR evidence also shows the fixed server reaching 44 MB (2M rows) while the disk was busy with another session, so a false NOK on a busy perf host is possible, though not observed. Suggestion: on the same build, first build the index with `SET SYSTEM PARAMETERS 'temp_writeback_size=0'` as an in-test control. If that run also stays under half, record "not judged: kernel writeback cleaned the pages". Otherwise judge the default run. This turns a 50% detector into an honest one at the cost of one more index build, a few seconds on release. |
| N-4 | stale measurement | `cbrd_26232.sh:58-59` | The 48 MB positive-control margin (65-69 MB measured) comes from 11-21 runs. Develop has since changed index-build sorting: `de498f9b8` (CBRD-28055, overflow file in sort sectors) and CBRD-28021 (#8551, parallel leaf put; hidden parameter `index_build_parallel_leaf`). After the rebase, rerun once on release and confirm the temporary volumes still cache comfortably more than 48 MB. |
| N-5 | nit | `cbrd_26232.sh:111-126` | The syscall number `451` is hard-coded. This is correct on x86-64 and aarch64, because syscall numbers have been unified since 5.1. A short comment naming `cachestat` would help readers. |

## Checks performed

1. **Placeholder or real:** real. The diff has 7 files and +240 lines with complete content, not just a `.gitkeep` or TODO.
2. **What the engine change needs:** the engine PR adds a visible, server-only parameter, so every TC that dumps the full parameter list must gain one line. This PR updates `bug_bts_5423` (grep `size`) and `cbrd_26111` (sc2 and sc5 variants). On develop, `sc1`, `sc2_check_error`, `sc2_ha_only` and `sc4` do not list the full parameter set; this matches the author's choice, and the 11-26 gha-ci run did not report them as NOK. The behavioural part (dirty cache bounded) is covered by `cbrd_26232`.
3. **Answer correctness:** `prm_Def` at engine head `2c94f8a9` is `mvcc_reevaluate_at_force` → `index_build_parallel_leaf` (`PRM_HIDDEN`, not dumped) → `temp_writeback_size` (`PRM_FOR_SERVER | PRM_USER_CHANGE | PRM_SIZE_UNIT | PRM_DIFFER_UNIT | PRM_RELOADABLE`, default 256 pages). So the line appears only in the `[S ]` sections of sc2 and in both server-loaded lists of `sc5_both`, which matches the diff. The value `4.0M (4.0M)` matches 256 × 16 KiB and matches the earlier review's CSQL check (default 4 MiB at 16 KiB pages).
4. **Does `cbrd_26232` exercise the fix:**
   - `data_buffer_size=32M` forces the temporary pages through `pgbuf_bcb_flush_with_wal`, the new hook.
   - The sampler matches `${dbname}_t*`, which covers `db26232_t32766` and not the `_lg*`, `_dwb` or permanent volumes.
   - Dirty pages build up monotonically without the fix, so 100 ms sampling cannot miss the peak.
   - The verdict uses `write_ok`/`write_nok` on numeric conditions. It is not an always-OK check, and an empty `dw` gives NOK.
5. **Conventions:**
   - `init.sh` is sourced and `init test` is called.
   - `change_db_parameter` is used, and `finish` → `restore_all_conf` restores `cubrid.conf`.
   - The database is created in its own subdirectory with `cubrid_createdb`.
   - The server is stopped before `checkdb -S`.
   - `do_cleanup` deletes the database, the logs and the compiled helper, and `abort_test` cleans up on every early exit.
   - The case is placed in `shell_perf/_40_guava/` with neighbours such as `cbrd_25447` and `cbrd_25717_split_scaling`.
   - Only the debug-build guard is missing (N-1).
6. **Timing and flakiness:**
   - The sampler is bounded by the stop file plus `wait`.
   - No fixed sleeps.
   - The database name `db26232` is unique.
   - No port use beyond the default server.
   - The main risk is kernel writeback timing, covered in N-3.
7. **Helper verified on this host:** the helper source extracted from the head compiled with `gcc -O2` and ran on kernel `5.14.0-570.30.1.el9_6`. On a freshly written 64 MB file it printed `max_dirty_writeback_mb=64 max_cache_mb=64` with exit 0. So `cachestat` (451) is available in the RHEL 9.6 kernel, as the TC claims. This is not a CUBRID run.
8. **CI:**
   - The TC PR has no checks.
   - Engine PR, latest gha-ci run [45797830316](https://github.com/CUBRID/cubrid/actions/runs/45797830316), 2026-11-26, commit `435b0b70` (not the current head `2c94f8a9`): release and debug builds, sql, medium and sql_by_cci passed. Shell failed in shard 37 with one NOK, `shell/_40_guava/cbrd_25637/cbrd_25637_recovery`, which this review does not attribute to the PR.
   - The paramdump TCs were not among the NOKs.
   - `cbrd_26232` is in `shell_perf`, which gha-ci does not run, by design.
   - The "Check TC PRs" gate fails because the TC PRs are still open.
9. **Branch target:** `develop` on both the TC PR and the engine PR.

## Limitations

- No CUBRID build or run. The detection rates (pre-fix NOK 2 of 4, fixed OK 4 of 4 on release; debug passes on both engines) are the author's claims from the description and the engine PR body. I did not reproduce them.
- I did not check the final position of `temp_writeback_size` after the engine resolves its conflict with develop. F-1 cannot be fully checked until then.
- It is unknown where and how `shell_perf` runs (bare metal or container, shared or dedicated, release or debug). N-1 to N-3 depend on that.
- The companion public TC PR [CUBRID/cubrid-testcases#4214](https://github.com/CUBRID/cubrid-testcases/pull/4214) is out of scope here.

## Proposed GitHub review (not posted)

**Event:** `COMMENT`

**Body:**

```
판정: TC 내용은 정상이지만, develop과 충돌이 있어 이대로는 머지할 수 없습니다. placeholder가 아니라 실제 TC입니다.

주요 발견
- [P2] cbrd_26111 answer 5개(sc2_both_-C, sc2_both_-S, sc2_exclude_ha, sc5, sc5_both)가 develop과 충돌합니다. 11-26 develop 병합 뒤 develop에 enable_account_policy(#5167), oos_trigger_threshold(#5017)가 같은 위치(mvcc_reevaluate_at_force 뒤)에 추가됐습니다. 엔진 PR #8547도 develop과 충돌 중이라, 엔진에서 temp_writeback_size의 prm_Def 위치(끝에 붙이면 oos_trigger_threshold 뒤)를 정한 뒤 실제 paramdump 순서에 맞춰 이 줄을 다시 넣어 주세요. bug_bts_5423는 `grep size`라 그대로 두어도 됩니다.
- cbrd_26232: debug 빌드에서는 4분 넘게 돌고 수정 전에도 통과한다고 설명에 있으니, 이웃 shell_perf TC(cbrd_25447 등)처럼 parse_build_version / IGNORE_TEST_PERFORMANCE로 건너뛰면 좋겠습니다.
- cbrd_26232: 공유 장비에서 수정 전 서버도 4회 중 2회 통과합니다. 같은 빌드에서 temp_writeback_size=0으로 한 번 먼저 재서, 그때도 절반 아래면 "판정 안 함"으로 남기는 대조를 두면 판정이 의미를 가집니다(선택).

검증
- 엔진 head 2c94f8a9의 prm_Def 기준으로 새 줄의 위치·[S ] 섹션·값 4.0M (4.0M)을 확인했습니다(index_build_parallel_leaf는 PRM_HIDDEN이라 덤프에 없음).
- TC 안의 cachestat 도우미를 RHEL 9.6 커널(5.14.0-570)에서 컴파일·실행해, 64MB 파일에서 dirty+writeback 64MB를 읽는 것을 확인했습니다.
- 정리(do_cleanup, finish로 cubrid.conf 복원), 양성 대조, checkdb, core 검사, 샘플러 종료 조건을 확인했습니다.

한계
- CUBRID를 빌드·실행하지 않았습니다. 수정 전 NOK/수정 후 OK 결과는 작성자 측정값입니다.
- develop 이후 인덱스 생성 정렬이 바뀌었으므로(CBRD-28055, CBRD-28021) rebase 뒤 release에서 한 번 다시 돌려 임시 볼륨 캐시가 48MB 기준을 넉넉히 넘는지 확인이 필요합니다.
```

**Inline comments:**

1. `shell/_40_guava/cbrd_26111/cases/sc2_both_-C.answer:289`

   ```
   develop에 enable_account_policy, oos_trigger_threshold가 이 위치에 추가되어 충돌합니다(sc2_both_-S, sc2_exclude_ha, sc5, sc5_both도 같음). 엔진 #8547이 develop과의 충돌을 풀어 temp_writeback_size 위치를 정한 뒤, 실제 paramdump 순서(끝에 붙이면 oos_trigger_threshold 뒤)에 맞춰 다시 넣어 주세요.
   ```

2. `shell_perf/_40_guava/cbrd_26232/cases/cbrd_26232.sh:55`

   ```
   이웃 shell_perf TC(cbrd_25447)처럼 여기서 parse_build_version 후 IGNORE_TEST_PERFORMANCE=TRUE(debug)면 write_ok; finish; exit 하면 좋겠습니다. 설명대로 debug에서는 4분 넘게 걸리고 수정 전 서버도 통과해서 판정 의미가 없습니다.
   ```

3. `shell_perf/_40_guava/cbrd_26232/cases/cbrd_26232.sh:122`

   ```
   seccomp(예: Docker 기본 프로파일)가 모르는 시스템 호출을 ENOSYS가 아니라 EPERM으로 막으면 모든 파일을 continue로 건너뛰고 max_cache_mb=0으로 끝나, 양성 대조가 "cached 0MB"로 NOK가 됩니다. EPERM도 3을 돌려주거나, 잰 파일이 하나도 없으면 별도 코드로 "측정 안 함"을 남기면 좋겠습니다.
   ```
