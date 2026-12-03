# TC re-review: CUBRID/cubrid-testcases-private-ex#4921 (CBRD-26232) at head 0276b1d60075

**Question:** this is the delta review that [tc-4921-review.md](tc-4921-review.md) (head `e0a0155463f1`, 2026-12-02) asked for. Are its findings resolved? What do the commits since then change? Does the TC still detect the fix of the engine PR [CUBRID/cubrid#8547](https://github.com/CUBRID/cubrid/pull/8547) at head `67730156731f`?

**Readers:** the TC PR author and the CBRD-26232 reviewers.

**Main result:** the content of the TC is correct, and the review found no defect in it.

- N-1 (debug-build skip) is fixed.
- N-2 (cachestat blocked by EPERM) is fixed, and I replayed the fix.
- The new server restart before the index build makes the positive control and the ratio check more precise.

The branch still cannot merge into develop, for a new reason. Develop TC commit `54c519247` (CBRD-27240, #5352, merged 2026-12-03 16:50 KST) added `max_prepared_transactions` to the same five `cbrd_26111` answers, at the same place as `temp_writeback_size`. Its engine PR [CUBRID/cubrid#8886](https://github.com/CUBRID/cubrid/pull/8886) is approved but **not merged**. It appends `PRM_ID_MAX_PREPARED_TRANSACTIONS` at the same end of `prm_Def` as #8547, and the two engine PRs conflict in `system_parameter.c/.h`. The correct order of the two answer lines depends on which engine PR merges first.

## Verdict and follow-up

- **Verdict:** `changes-required`. The only blocking item is F-1 (merge conflict and the order of the parameter lines). The PR title must also be renamed before merge (R-1). Everything else is resolved or optional.
- **Proposed GitHub event:** `REQUEST_CHANGES`. This keeps the hold from the previous review until the conflict is resolved in the right order. Not posted.
- **Follow-up review required:** yes, a light delta review after the branch merges develop. It covers the order of the answer lines, plus CI evidence for `cbrd_26111` and `bug_bts_5423` on the merged engine.

## Snapshot (2026-12-03 17:00 KST)

| Item | Value |
|---|---|
| TC PR | [#4921](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/4921), `develop` ← `tc/pr-8547`, head `0276b1d6007508e7071381eaa37c28c614f0e0d5`, title `[CBRD-26232] Draft: TC changes for PR CUBRID/cubrid#8547`, review decision `CHANGES_REQUESTED` (previous review) |
| Previous review head | `e0a0155463f10840a9556e9c74c1b7073c1fd8c9` |
| Delta | `dfb52e921` (server restart before the index build), `db7ba2bc3` (debug skip, EPERM / all-files-failed → not judged), `0276b1d60` (merge of develop `82c87f50d`, which resolved the earlier F-1 conflict) |
| Merge base with develop | `82c87f50d76e1ab4cefc6ac0402179c16f90f029` |
| develop tip | `54c519247c4778193c7247eaa1f2c223e4d76272`. `git merge-tree` shows content conflicts in 5 files |
| Engine PR | #8547 head `67730156731f1ea2bc693faf99c6eeab03d26e7a`, merge base with engine develop `f08c159c3173` (2026-12-02), `MERGEABLE`. It has no new commit of its own since `2c94f8a92648`, only a merge of develop |
| Engine develop | `5fd4f3a5a033` has no `max_prepared_transactions` |
| Engine PR of the develop TC change | #8886 (CBRD-27240) head `f2cb0f01cf2a`, `OPEN`, `APPROVED`. Its tail of `prm_Def` is `oos_trigger_threshold` → `max_prepared_transactions` |
| TC diff (PR content) | `git diff 82c87f50d76e1ab4cefc6ac0402179c16f90f029 0276b1d6007508e7071381eaa37c28c614f0e0d5`: 7 files, +267/-0 (the same paths as the previous review; `cbrd_26232.sh` now has 260 lines) |
| Delta diff | `git diff e0a0155463f1 0276b1d60075`. Changes to the PR's own paths: `cbrd_26232.sh` +33/-6, plus develop content in the `cbrd_26111` answers (`enable_account_policy`, `oos_trigger_threshold`, normalized `index_sort_method`) and in `cbrd_26111.sh` (CBRD-27381 `index_sort_method` sed) |

## Status of the previous findings

| ID | Previous finding | Status at `0276b1d60075` | Evidence |
|---|---|---|---|
| F-1 | Conflict of 5 `cbrd_26111` answers with develop (`enable_account_policy`, `oos_trigger_threshold`) | **Resolved, and replaced by a new conflict (see F-1 below).** The merge of `82c87f50d` put `temp_writeback_size` after `oos_trigger_threshold` in all five answers (both sections of `sc5_both`). This matches `prm_Def` at engine head `67730156` (`mvcc_reevaluate_at_force` → hidden `index_build_parallel_leaf` → `enable_account_policy` → `oos_trigger_threshold` → `temp_writeback_size`). gha-ci run [46916089859](https://github.com/CUBRID/cubrid/actions/runs/46916089859) (engine `67730156731f`, TC `0276b1d60075`) had no NOK for `cbrd_26111` or `bug_bts_5423` | `system_parameter.c` lines 5805-5861 at `67730156`; `cubrid-tcc failures --pr 8547` |
| N-1 | No debug-build skip | **Resolved.** Lines 65-71 use `parse_build_version` + `IGNORE_TEST_PERFORMANCE` → `write_ok; finish; exit`, the same as neighbour `shell_perf/_40_guava/cbrd_25447` | source |
| N-2 | EPERM from seccomp gives a misleading "cached 0MB" NOK | **Resolved.** The helper returns 3 on `ENOSYS`/`EPERM`. When at least one file was opened but none was measured, it also returns 3. The script then writes `temp_dirty_not_measured` with the reason | Replay below |
| N-3 | Catches the defect about half the time; suggested an in-test control run with `temp_writeback_size=0` | **Partly addressed.** No in-test control was added. The restart removes the load's temporary pages from the denominator, and the author's 12-02 runs give pre-fix release 63/63 MB (NOK, twice) and fixed release 22 and 11 MB of 63 MB (OK). Not reproduced here. The margin on the fixed side is 22 vs a limit of 31 MB. Still optional | description lines 55-57 |
| N-4 | The 48 MB positive control was measured before develop's index-build changes | **Addressed by the author's data.** The 12-02 runs (after the engine merged develop on 12-02) report 63 MB cached in every run. 63 MB is still 15 MB above the 48 MB floor. Not reproduced here | description line 55 |
| N-5 | Comment for the hard-coded syscall 451 | Open, nit. Line 136 still reads `syscall (451, …)` with no name. The block comment above the helper says "cachestat", which is enough | source |

## Confirmed findings

| ID | Severity | Location | Trigger | Consequence | Action |
|---|---|---|---|---|---|
| F-1 | P2 (merge blocker) | `shell/_40_guava/cbrd_26111/cases/sc2_both_-C.answer:292`, and the same line in `sc2_both_-S:292`, `sc2_exclude_ha:262`, `sc5:238`, `sc5_both:238,477` | Develop TC commit `54c519247` (CBRD-27240) appends `max_prepared_transactions` after `oos_trigger_threshold`, at the same place where this PR appends `temp_writeback_size` | `git merge-tree 0276b1d60 54c519247` gives 5 content conflicts, so the PR cannot merge. The right order of the two lines is not fixed yet. Engine #8886 and #8547 both append to the end of `prm_Def`, and `git merge-tree` of the two engine heads conflicts in `system_parameter.c` and `.h`. Whichever engine PR merges second puts its parameter last. Keeping the wrong line first gives a paramdump answer that fails on the merged engine | Wait until #8886 merges (its TC is already on develop, and it is approved). Then merge develop into the engine branch of #8547, with `temp_writeback_size` after `max_prepared_transactions` in `prm_Def`. Then merge develop into `tc/pr-8547` and order the lines `oos_trigger_threshold` → `max_prepared_transactions` → `temp_writeback_size` in all five answers, in both sections of `sc5_both`. Check the result with the engine CI of #8547. If #8547 merges first, the order is reversed and the #8886 side must adapt. `bug_bts_5423` greps only `size` lines, so it merges cleanly and needs no change |

Replay of F-1: `git merge-tree --write-tree 0276b1d6007508e7071381eaa37c28c614f0e0d5 54c519247c4778193c7247eaa1f2c223e4d76272` lists the 5 answers. The `sc5_both` hunk is `HEAD: temp_writeback_size=` vs `origin/develop: max_prepared_transactions=`, after `oos_trigger_threshold=`, in both sections. Engine `git merge-tree refs/review/pr8547 refs/review/pr8886` conflicts in `src/base/system_parameter.c` and `src/base/system_parameter.h`.

A side note on develop, not attributed to this PR: TC #5352 merged before its engine PR #8886. Until #8886 merges, engine develop does not print `max_prepared_transactions`, so `cbrd_26111` on develop does not match engine develop.

## Rulebook items before merge

| ID | Kind | Location | Remark |
|---|---|---|---|
| R-1 | Required by `shell/AGENTS.md` ("The PR") | PR title | The title is still the default `[CBRD-26232] Draft: TC changes for PR CUBRID/cubrid#8547`. The squash merge keeps it as the develop commit title. Rename it before merge, for example `[CBRD-26232] Add a shell_perf TC for temporary-page dirty cache and add temp_writeback_size to the paramdump answers`. |
| R-2 | `shell/AGENTS.md` ("When you change an answer file …") | PR body | The body is still the bot default. Add one line: the answer files gain one `temp_writeback_size` line, because #8547 adds a visible server parameter with a default of 256 pages (4.0M at 16K pages). |

## Delta review of `cbrd_26232.sh`

1. **Restart before the index build (lines 203-208).** `cubrid server stop` and `start` between the load and `create index` remove the temporary volumes that the `insert … select` cross product wrote. Their page cache goes with the unlinked files. So `max_cache_mb` and `max_dirty_writeback_mb` now come only from the index build. Before this change, clean cached pages from the load could pass the positive control by themselves, and they enlarged the denominator of the ratio. That could make a pre-fix run pass, which matches the author's 11-21 OK runs on the pre-fix engine. A failed start goes to `abort_test`. A failed stop is not checked, but the next `start` then fails ("already running") and gives a NOK, so no silent pass is possible.
2. **Debug skip (lines 65-71).** It runs before any database or parameter change, so `finish` has nothing to restore. On a debug build the result is one bare OK line, as in `cbrd_25447`.
3. **EPERM / all-files-failed (helper lines 114-153, script line 225).** `opened` and `measured` are counted over the whole run.
   - If no file was ever opened, the helper returns 0 with `max_cache_mb=0`, so the positive control fails. That is correct: the index build wrote no temporary volume.
   - If at least one file was opened and none was measured, the result is "not judged", with the first line of the helper output in the result message.
4. **Unchanged parts rechecked.**
   - The sampler is bounded by the stop file plus `wait`.
   - `abort_test` runs the cleanup and `finish`.
   - checkdb runs after the server stops.
   - The core count is compared before and after.
   - There are no fixed sleeps, no `hostname`, and the database name is unique.
   - The rules of `shell/rules/writing-rules.md` formally cover only `shell/`. This case is in `shell_perf/`, and `cubrid-tc-rules-check` skips all 7 paths as "rules not implemented for this suite".

## Does the TC detect the fix of #8547?

- **Engine side unchanged:**
  - #8547 has no new commit of its own since the previously reviewed head `2c94f8a9`. `git merge-base --is-ancestor 36b8a549a6 2c94f8a9` holds, and `67730156` adds only a merge of develop.
  - `PRM_ID_TEMP_WRITEBACK_SIZE` still has `PRM_FOR_SERVER | PRM_USER_CHANGE | PRM_SIZE_UNIT | PRM_DIFFER_UNIT | PRM_RELOADABLE` and a default of 256 pages, so the `[S ] temp_writeback_size= (4.0M)` lines are correct.
- **Paramdump answers:** gha-ci run 46916089859 ran engine `67730156` with TC `0276b1d60075`. Neither `cbrd_26111` nor `bug_bts_5423` failed. The only shell failure, `shell/_06_issues/_26_2h/cbrd_27139/cases/cbrd_27139.sh`, has 115 earlier failure snapshots on 90 other engine commits (`cubrid-tcc history`), so this review does not attribute it to the PR.
- **`cbrd_26232`:**
  - The author reports a clean split after the restart: pre-fix release NOK 2 of 2 (63 of 63 MB), fixed release OK 2 of 2 (22 and 11 MB).
  - The pre-fix data are consistent with the mechanism. With no writeback request, dirty+writeback equals cached until the kernel's own writeback starts.
  - `shell_perf` is not in gha-ci, so no CI evidence exists for this case. I did not build or run the engine (see Limitations).

## Checks performed

1. **Helper replay, real kernel:**
   - I extracted the helper from `0276b1d60:…/cbrd_26232.sh` and compiled it with `gcc -O2 -Wall`, with no warnings, on kernel `5.14.0-570.30.1.el9_6.x86_64`.
   - Writing a 64 MB file under a matching prefix while the helper sampled gave `max_dirty_writeback_mb=64 max_cache_mb=64`, rc 0.
   - With no matching file it gave `max_dirty_writeback_mb=0 max_cache_mb=0`, rc 0, so the positive control turns NOK.
2. **Helper replay, injected errors:** I used an `LD_PRELOAD` shim that makes `syscall(451, …)` fail with a chosen errno.

   | errno | Helper output | rc |
   |---|---|---|
   | 1 (EPERM) | `cachestat unavailable (errno 1)` | 3 |
   | 38 (ENOSYS) | `cachestat unavailable (errno 38)` | 3 |
   | 22 (EINVAL), every file | `cachestat failed for every file` | 3 |

   So N-2 is fixed as described.
3. **Merge state:** `git merge-tree` against TC develop `54c519247` (5 conflicts, listed in F-1). Engine #8547 against engine develop: clean. Engine #8547 against #8886: conflict in `system_parameter.c/.h`.
4. **Format checker:** `cubrid-tc-rules-check --branch HEAD --base origin/develop` returns PASS. It checked 0 TC files and skipped 7, because no rules are implemented for answers or `shell_perf`.

## Limitations

- I did not build or run CUBRID. The detection numbers for `cbrd_26232` (12-02: pre-fix 63/63 NOK, fixed 22/11 OK) are the author's, and I did not reproduce them. The review shares one model slot with other review Spaces, so a release build of both engines was out of budget.
- The final order of `temp_writeback_size` against `max_prepared_transactions` cannot be checked until #8886 or #8547 merges first.
- The seccomp case was replayed with an `LD_PRELOAD` shim, not a real seccomp profile.
- Where `shell_perf` runs (bare metal or container, a shared or quiet host) is still unknown. This affects the false-NOK margin on the fixed side (22 MB vs a 31 MB limit).

Evidence log: `evidence-rereview-0276b1d.txt` in the local review draft folder for this PR head (not in Git).

## Proposed GitHub review (not posted)

**Event:** `REQUEST_CHANGES`. The content is correct, but merging develop now gives 5 conflicts. The order of the answer lines must follow the engine #8886/#8547 merge order, so this keeps the hold from the previous review.

**Body:**

```
재리뷰(head 0276b1d60075) 판정: 수정 필요. TC 내용 자체에는 결함이 없고, 직전 지적은 develop 충돌 1건을 빼고 모두 해소됐습니다.

해소 확인
- 직전 F-1(enable_account_policy, oos_trigger_threshold 충돌): develop 82c87f50d 병합으로 해소. temp_writeback_size가 oos_trigger_threshold 뒤에 있고, 엔진 head 67730156의 prm_Def 순서와 같습니다. gha-ci 46916089859(엔진 67730156, TC 0276b1d6)에서 cbrd_26111·bug_bts_5423 NOK 없음.
- debug 빌드 skip(parse_build_version / IGNORE_TEST_PERFORMANCE): 반영됨.
- cachestat EPERM 및 모든 파일 실패 시 "판정 안 함": 반영됨. 도우미를 RHEL 9.6 커널에서 컴파일한 뒤 LD_PRELOAD로 errno 1/22/38을 주입해 셋 다 rc=3인 것을 확인했습니다.
- index 생성 전 서버 재시작: load가 쓴 임시 볼륨을 없애 양성 대조와 비율 판정의 분모를 index 생성분으로만 한정합니다. 작성자 12-02 측정(수정 전 63/63 NOK, 수정 후 22·11 OK)과 메커니즘이 맞습니다.

남은 항목
- [P2] develop에 CBRD-27240 TC(#5352, 54c519247)가 같은 위치(oos_trigger_threshold 뒤)에 max_prepared_transactions를 추가해 cbrd_26111 answer 5개가 다시 충돌합니다. 그런데 그 엔진 PR CUBRID/cubrid#8886은 아직 머지 전이고, #8547과 prm_Def 끝(system_parameter.c/.h)에서 서로 충돌합니다. #8886이 먼저 머지되면 #8547이 develop을 병합하면서 temp_writeback_size를 max_prepared_transactions 뒤에 두고, tc/pr-8547도 develop을 병합해 5개 answer(sc5_both는 두 섹션)를 oos_trigger_threshold → max_prepared_transactions → temp_writeback_size 순서로 맞춰 주세요. 순서는 #8547 엔진 CI로 확인 부탁드립니다. bug_bts_5423는 grep size라 영향 없습니다.
- 머지 전 PR 제목을 rulebook대로 바꿔 주세요(기본 제목 "Draft: TC changes for PR"이 squash 커밋 제목으로 남습니다). 본문에 answer 변경 이유 한 줄(temp_writeback_size 서버 파라미터 추가, 기본 256 pages = 4.0M)도 함께 부탁드립니다.

선택
- 수정 후 서버 22MB 대 한계 31MB로 여유가 크지 않습니다. 같은 빌드에서 temp_writeback_size=0 대조를 먼저 재는 방식은 여전히 선택 사항입니다.

한계: CUBRID를 빌드·실행하지 않았습니다. cbrd_26232의 수정 전/후 판별 수치는 작성자 측정값입니다.
```

**Inline comments (head `0276b1d6007508e7071381eaa37c28c614f0e0d5`):**

1. `shell/_40_guava/cbrd_26111/cases/sc5_both.answer:238`

   ```
   develop 54c519247(CBRD-27240)이 이 자리에 max_prepared_transactions를 추가해 충돌합니다(sc2_both_-C/-S:292, sc2_exclude_ha:262, sc5:238, 이 파일 477도 같음). 엔진 #8886이 먼저 머지되면 그 뒤에 temp_writeback_size가 오도록 맞춰 주세요. #8547이 먼저 머지되면 순서가 반대입니다.
   ```
