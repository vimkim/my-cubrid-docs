# CBRD-27874 PR #8838 CI 실패 경고 보고서

> [!WARNING]
> **제한된 경고 보고서 (`mode: warning`, `regression_conclusions_allowed: false`, `comparison_scope: none`)**
> `cubrid-ci collect` 결과 `test_sql`(Actions `SUCCESS`)에서 수집기 무결성 불일치가 발생했습니다(`COLLECT_EXIT=4`, `VERIFY_EXIT=3`). 그래서 관측 상태는 `incomplete`이고 `report_mode.py`는 `warning`을 반환했습니다. 이 스냅숏은 **회귀 판정이나 최종 근본 원인 판정을 지원하지 않습니다.** 아래 내용은 검증된 스위트(`test_shell` 등)의 관측 사실, 근거가 표시된 추론, 미확인 사항, 후속 조치입니다.

- 분석일: 2026-12-01 (Asia/Seoul)
- 요청: `cubrid-ci-watch` request 160 (`cubrid-pr-flow`)

## 1. 요약과 결론의 한계

- **유일한 테스트 실패**: `test_shell`의 `shell/_40_guava/cbrd_26111/cases/cbrd_26111.sh` 1건 (shard 33). 다른 실패나 에러는 없습니다.
- **관측**: `SA.log`에 없는 줄이 정답 파일 `sc2_both_-S.answer`에만 있습니다. 차이 9줄은 모두 `oos_trigger_threshold` 파라미터 줄입니다 (`> [S ] oos_trigger_threshold= (0)` 6줄, `> oos_trigger_threshold=` 3줄).
- **관측**: PR head `0db6b0d5f3`에는 `oos_trigger_threshold`가 없습니다 (`src/base/system_parameter.c`에서 `git grep` 결과 없음). 이 파라미터는 develop 커밋 [`a09a504592`](https://github.com/CUBRID/cubrid/commit/a09a504592) ([cubrid#8632](https://github.com/CUBRID/cubrid/pull/8632), CBRD-28062, 2026-11-30 20:18 KST)가 추가했습니다. 이 커밋은 PR의 merge base `7bfcaf7c8c`(2026-11-30 18:19 KST) 이후의 커밋이며 PR head의 조상이 아닙니다.
- **관측**: 실행된 TC 브랜치 `tc/pr-8838`(`681a2e6f2a`)은 정답 갱신 커밋 [`6ca74aa74`](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/5017) (cubrid-testcases-private-ex#5017, "Update cbrd_26111 paramdump answers for oos_trigger_threshold")를 포함합니다.
- **추론 (높은 신뢰도, 게이트상 최종 판정 아님)**: 엔진 브랜치가 오래된 base에 있고 TC 브랜치는 최신 develop 정답을 가지므로 생긴 불일치입니다. PR 변경 파일(`heap_file.c`, `locator_sr.c`, `unit_tests/oos/test_oos_server.cpp`)은 시스템 파라미터 목록과 관련이 없습니다. PR relation은 `unlikely`입니다.
- **다음 조치**: PR 브랜치에 develop(`a09a504592` 이상)을 merge 또는 rebase 하고 새 head로 `/run all`을 실행합니다. 같은 head에서 `/run rerun`을 하면 결정적으로 다시 실패하므로 재실행은 권장하지 않습니다.
- **한계**: `test_sql` 수집 실패(head와 base 모두), baseline의 `test_shell` TC 리비전 차이(`uncomparable`), Chronicle run 동기화 실패(다른 writer 활성).

## 2. CI 스냅숏

| 항목 | 값 |
| --- | --- |
| PR | [CUBRID/cubrid#8838](https://github.com/CUBRID/cubrid/pull/8838) (`OPEN`, draft, `MERGEABLE`) |
| 제목 | `[CBRD-27874] Check VOT bounds in OOS key sizing and replica OID fixup` |
| Head SHA | `0db6b0d5f3ed114230db013c2cd5b416ce5f8b56` |
| Run / Attempt | [`46451554390#1`](https://github.com/CUBRID/cubrid/actions/runs/46451554390) |
| 수집기 | `cubrid-ci 0.2.0 (fd05d75dc8ab, release)`, `COLLECT_EXIT=4`, `VERIFY_EXIT=3` |
| 수집 시각 | `2026-11-30T23:23:22Z` (KST 2026-12-01 08:23) |
| assessment | `identity: established`, `observation: incomplete`, `manifest: validated`, `requested_summaries: partial`, `result_matches_observation: true`, `requested_suites_reconciled: true`, `baseline: partial_exact` |
| 증거 디렉터리 | `~/.local/share/cubrid-ci-data/github-actions/CUBRID-cubrid/pr-8838/0db6b0d5f3ed114230db013c2cd5b416ce5f8b56` |
| observation | `observations/20261130T232308.865279620Z-2700754-0` |

| 스위트 | 수집/검증 | Actions | 샤드 | 계획 / 실행 | 통과 | 실패 | 에러 | 스킵 | TC 브랜치 / SHA |
| --- | --- | --- | ---: | ---: | ---: | ---: | ---: | ---: | --- |
| `test_medium` | `completed` / `validated` | `SUCCESS` | 1 | 975 / 975 | 975 | 0 | 0 | 0 | `tc/pr-8838` `92f5b07189` |
| `test_shell` | `completed` / `validated` | `FAILURE` | 50 | 3,735 / 3,705 | 3,704 | 1 | 0 | 30 | `tc/pr-8838` `681a2e6f2a` |
| `test_sql` | `collection_failed` / `absent` | `SUCCESS` | 10 (`retained`) | — | — | — | — | — | 검증된 요약 없음 |
| `test_sql_by_cci` | `completed` / `validated` | `SUCCESS` | 10 | 17,943 / 17,943 | 17,943 | 0 | 0 | 0 | `tc/pr-8838` `92f5b07189` |

엔진 빌드 출처: 모든 검증 샤드의 `build.sha`가 `0db6b0d5f3…`이고 run `46451554390#1`(debug)에서 생성되었습니다. `gha-ci: build (debug|release)`는 `SUCCESS`입니다.

### 별도 게이트 (회귀 실패 아님)

- `github-actions: Check TC PRs` (`FAILURE`, [run 46446835363](https://github.com/CUBRID/cubrid/actions/runs/46446835363/job/141946399918)): `TC Merge Gate FAILED — TC changes are not on TC develop yet`. Draft TC PR [cubrid-testcases#4576](https://github.com/CUBRID/cubrid-testcases/pull/4576)과 [cubrid-testcases-private-ex#5278](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/5278)은 둘 다 `changedFiles: 0`입니다. TC 최종 처리는 최종 merge handoff에서 다룹니다.

## 3. 수집 원장과 진단

| 스위트 | 샤드 상태 | 비고 |
| --- | --- | --- |
| `test_medium` | `retained` 1 | |
| `test_shell` | `retained` 50 | |
| `test_sql` | `retained` 10 | 원시 응답은 보존됨. 스위트 판정 아님 |
| `test_sql_by_cci` | `retained` 10 | |

- 바이너리 예산: 설정 536,870,912 B, 사용 0 B. 예산 제한 없음.
- 진단 (`test_sql`, `kind: integrity`): `shard 01 JUnit omits 19 testcases that summary_info reports (summary_info 3557/0/0, JUnit 3538/0/0)`. 누락된 19건은 모두 `sql/_05_plcsql/_01_testspec/_05_bug_fix/` 아래 케이스입니다 (cbrd-27500, 27556, 27584, 27633, 27634, 27742, 27927).
- 같은 진단이 merge base 수집(run `46449876509`)과 다른 PR(#8848, #8837)의 수집에서도 관측되었습니다. 이것은 PR 결함 증거가 아니라 CI 산출물 또는 수집기 검증 쪽 문제로 보입니다(추론). `summary_info` 기준으로는 실패 0건이지만 검증되지 않은 값이므로 판정에 쓰지 않습니다.

## 4. 실패 목록

| 스위트 | 테스트케이스 | 결과 | 관측 시그니처 | baseline 분류 | 범주 | PR relation | 신뢰도 |
| --- | --- | --- | --- | --- | --- | --- | --- |
| `test_shell` | `shell/_40_guava/cbrd_26111/cases/cbrd_26111.sh` (shard 33) | failure | `cbrd_26111-2 : NOK`, `diff SA.log sc2_both_-S.answer failed`; 정답에만 있는 `oos_trigger_threshold` 9줄 | `uncomparable` | 엔진 base 노후화와 TC 정답 갱신의 불일치 | `unlikely` | high (추론) |

합계: head 실패 1, `also_observed_on_base` 0, `additional_on_head` 0, `uncomparable` 1, `base_only` 0.

## 5. 원인 분석 (추론 범위 제한)

### 그룹 A: develop의 새 시스템 파라미터가 PR 엔진 base에 없음

- **관측**
  - 실패 diff(`failures/shell_40_guava_cbrd_26111_cases_cbrd_26111_sh-52df819456/diff.txt`)의 차이 줄은 모두 `oos_trigger_threshold` 줄이며 오른쪽(정답)에만 있습니다.
  - `git -C ~/gh/cubrid-testcases-private-ex/develop show 681a2e6f2a:shell/_40_guava/cbrd_26111/cases/sc2_both_-S.answer`에는 `oos_trigger_threshold` 줄이 있습니다. merge base 실행의 TC 리비전 `a80e15475b`에는 없습니다 (`grep -c` = 0).
  - `git grep oos_trigger_threshold 0db6b0d5f3 -- src/base/system_parameter.c` 결과 없음. `origin/develop`(`a28b0c55f3`)에서는 1건이며, `git log -S`는 `a09a504592` ([cubrid#8632](https://github.com/CUBRID/cubrid/pull/8632))를 보여 줍니다.
  - `git merge-base --is-ancestor a09a504592 0db6b0d5f3` → 조상 아님.
  - Chronicle: develop 커밋 `a09a504592` + TC `6ca74aa743` 조합 실행(run `46449860259`, shard 38)에서 `cbrd_26111.sh`는 `PASS`입니다.
  - 같은 모양의 실패가 PR #8848 (run `46430814766`, 엔진 `2f355d66ec`, TC `48610bea03` ⊇ `6ca74aa74`)에서도 관측되었습니다. 그 diff에는 `enable_account_policy`도 함께 빠져 있었습니다.
- **추론**: TC 정답은 새 파라미터를 기대하지만 PR 엔진은 이 파라미터를 출력하지 않습니다. PR 코드 변경과는 관련이 없습니다.
- **미확인**: develop을 반영한 새 head에서 다른 실패가 나타날지는 알 수 없습니다. `test_sql` 검증 요약이 없습니다.
- **반증 조건**: develop(`a09a504592` 포함)을 반영한 PR head에서 `cbrd_26111.sh`가 같은 `oos_trigger_threshold` 차이로 계속 실패하면 이 추론은 틀립니다.
- **다음 조치**: PR 브랜치에 develop을 merge 또는 rebase 하고 push 한 다음, 새 head에서 `/run all`을 실행합니다 (`cubrid-ci-trigger`).

## 6. Merge base 비교

| 항목 | 값 |
| --- | --- |
| Head | `0db6b0d5f3ed114230db013c2cd5b416ce5f8b56` (`CBRD-27874`) |
| Target / tip | `develop` / `7bfcaf7c8c817e663b0e110f45d3857b0c3bf0f5` (관측 시각 `2026-11-30T23:23:56Z`) |
| Merge base | `7bfcaf7c8c817e663b0e110f45d3857b0c3bf0f5` |
| Baseline run | [`46449876509#1`](https://github.com/CUBRID/cubrid/actions/runs/46449876509) |
| 수집/검증 | `BASE_EXIT=4`, `BV_EXIT=3`, `baseline: partial_exact` |

| 스위트 | baseline 상태 | 결과 | TC 리비전 |
| --- | --- | --- | --- |
| `test_medium` | `validated` | 975/975 통과 | — |
| `test_shell` | `validated` | 3,705 통과, 실패 0 | `develop` `a80e15475b` (#5017 미포함) |
| `test_sql` | `collection_failed` | 비교 불가 (같은 shard 01 JUnit 누락) | — |
| `test_sql_by_cci` | `validated` | 17,943/17,943 통과 | — |

`cbrd_26111.sh`는 baseline에서 통과했습니다. 그러나 정답 파일 `sc2_both_-S.answer`의 Git 객체가 head TC 리비전(`681a2e6f2a`)과 다릅니다. 따라서 분류는 `additional_on_head`가 아니라 `uncomparable`입니다. 또한 `report_mode.py`가 `comparison_scope: none`을 반환했으므로 이 비교는 회귀 판정을 지원하지 않습니다.

## 7. 테스트케이스 이력

- 도구: `cubrid-tcc 0.3.0`, `cubrid-tcr 0.2.1`.
- 현재 run 동기화: `cubrid-tcc sync-data --run 46451554390 --suite test_shell --revisit-limit 0` 4회 시도, 모두 `operational_error: another Chronicle writer is active`. 현재 occurrence는 색인되지 않았습니다.
- 질의: `cubrid-tcc history shell/_40_guava/cbrd_26111/cases/cbrd_26111.sh --suite test_shell --json` → `SEEN_BEFORE`, 전체 1,089 occurrence. `cubrid-tcr` 집계 기준 실패 41 / 통과 1,048 (2026-10-22 ~ 2026-11-30), 모두 `by_signature: unknown`.
- 최근 실패는 여러 PR(#8504, #8547, #8632, #8665, #8707, #8493, #8128, #8705, #8731, #8544, #8794, #8740, #8797, #8848)에 걸쳐 있습니다. 이 TC는 파라미터 목록 전체를 출력하므로 파라미터 추가 PR과 TC 정답 갱신 시점이 어긋날 때마다 실패합니다(추론). 이 이력은 flaky 증거가 아닙니다. 같은 입력에서는 결정적 실패입니다.
- 공백: `cubrid-tcr`의 `sync_hint` (`--missing --since 2026-11-17T02:00:02Z --until 2026-11-25T01:56:09Z --suite shell`)는 실행하지 않았습니다.

## 8. 알려진 이슈와 JIRA 중복 검사

- `cubrid-tcr check --ci-attempt <test_shell>`: `no_match` (규칙 없음, 시그니처·링크·노트 없음).
- `cubrid-jira-dup candidate-find --json`: 정확히 일치하는 이슈 없음. 관련 후보는 CBRD-28268 (oos_trigger_threshold 범위 검사, Open), CBRD-26111 (paramdump 출력 개선, Closed)이며 이번 실패와 같은 문제는 아닙니다.
- 새 버그 후보: 없음. 엔진 결함이 아니라 브랜치 동기화 문제입니다.

### 이번 분석의 `cubrid-tcr` 기록

- `signature add` `cbrd26111-paramdump-missing-oos-trigger-threshold` (`--text '>\t[S ] oos_trigger_threshold= (0)'`).
- `note`: develop `a09a504592` 미포함 head는 #5017 이후 이 TC에서 실패하며, 같은 head의 `/run rerun`으로는 통과할 수 없음 (ref: run `46451554390`).
- `check --record`: `no_occurrence` (Chronicle run 미동기화). 동기화 후 다시 실행해야 합니다.
- 규칙 제안: 하지 않음. 이 실패는 오래된 head에서 결정적으로 발생합니다. `known` 규칙을 만들면 같은 head 자동 재실행이 허용된 것처럼 보이지만, 재실행은 통과할 수 없습니다.

## 9. 우선순위 조치

1. PR #8838 브랜치에 develop(`a09a504592` 이상)을 merge 또는 rebase 하고 push 한 다음 새 head에서 `/run all`을 실행합니다. 같은 head의 `/run rerun 46451554390`은 하지 않습니다.
2. Chronicle writer가 해제되면 `cubrid-tcc sync-data --run 46451554390 --suite test_shell --revisit-limit 0` 후 `cubrid-tcr check --ci-attempt <test_shell> --record`를 다시 실행합니다.
3. 별도 후속 작업: `test_sql` shard 01 JUnit 19건 누락(PL/CSQL `_05_bug_fix`)은 여러 PR과 develop에서 반복됩니다. CI 산출물 또는 `cubrid-ci` 검증 쪽 원인을 따로 조사합니다.
4. TC Merge Gate는 최종 merge handoff에서 처리합니다 (TC PR 변경 0건).

## 10. 증거 파일

- head 요약: `<evidence>/providers/github-actions/runs/46451554390/attempts/1/{test_medium,test_shell,test_sql_by_cci}/summary.json`
- 실패: `<evidence>/providers/github-actions/runs/46451554390/attempts/1/test_shell/failures/shell_40_guava_cbrd_26111_cases_cbrd_26111_sh-52df819456/{message.txt,diff.txt,metadata.json}`
- head observation: `<evidence>/observations/20261130T232308.865279620Z-2700754-0/result.json`
- baseline: `~/.local/share/cubrid-ci-data/github-actions/CUBRID-cubrid/commits/7bfcaf7c8c817e663b0e110f45d3857b0c3bf0f5/providers/github-actions/runs/46449876509/attempts/1/`
- 비교용 PR #8848 실패: `~/.local/share/cubrid-ci-data/github-actions/CUBRID-cubrid/pr-8848/2f355d66ec6a00f7b84163051b5c53d4b815b4b1/providers/github-actions/runs/46430814766/attempts/1/test_shell/failures/shell_40_guava_cbrd_26111_cases_cbrd_26111_sh-52df819456/diff.txt`

`<evidence>` = `~/.local/share/cubrid-ci-data/github-actions/CUBRID-cubrid/pr-8838/0db6b0d5f3ed114230db013c2cd5b416ce5f8b56`
