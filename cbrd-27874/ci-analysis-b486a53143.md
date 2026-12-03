# CBRD-27874 PR #8838 CI 실패 경고 보고서 (head `b486a53143`)

> [!WARNING]
> **제한된 경고 보고서 (`mode: warning`, `regression_conclusions_allowed: false`, `comparison_scope: none`)**
> `cubrid-ci collect`가 `test_sql`(Actions `SUCCESS`)에서 수집기 무결성 불일치를 보고했습니다(`COLLECT_EXIT=4`, `VERIFY_EXIT=3`). 그래서 head 관측 상태는 `incomplete`입니다. merge base(`fc874e82ad`)의 develop CI run은 수집 시점에 아직 실행 중이었으므로 baseline은 `unavailable`입니다. 이 스냅숏은 **회귀 판정이나 최종 근본 원인 판정을 지원하지 않습니다.** 아래 내용은 검증된 스위트(`test_shell` 등)의 관측 사실, 근거를 표시한 추론, 미확인 사항, 후속 조치입니다.

- 분석일: 2026-12-03 01:47 KST (Asia/Seoul)
- 요청: `cubrid-ci-watch` request 178 (`cubrid-pr-flow`)
- 이전 스냅숏: [ci-analysis.md](ci-analysis.md) (head `0db6b0d5f3`, run `46451554390#1`, req 160). 이 보고서는 rebase된 새 head를 다루며 이전 보고서를 대체하지 않습니다.

## 1. 요약과 결론의 한계

- **테스트 실패**: `test_shell` 2건. 다른 검증된 스위트(`test_medium`, `test_sql_by_cci`)에는 실패와 에러가 없습니다.
  1. `shell/_06_issues/_26_2h/cbrd_27139/cases/cbrd_27139.sh` (shard 40): gdb가 `Function "qo_plan_cmp" not defined`를 출력하고 CASE 줄을 하나도 출력하지 않습니다.
  2. `shell/_40_guava/cbrd_28270/cases/cbrd_28270.sh` (shard 15): S2 전제조건 NOK. 5라운드 모두 busy 세션이 고르게 붙었습니다(`10 10 10 10`).
- **관측**: PR 변경 파일은 `src/storage/heap_file.c`, `src/transaction/locator_sr.c`, `unit_tests/oos/test_oos_server.cpp` 3개뿐입니다. 이 파일들은 옵티마이저(`qo_plan_cmp`)나 연결 배치(CBRD-28270)와 관련이 없습니다.
- **관측**: 두 TC 모두 2026-12-02에 다른 develop 기반 PR에서도 같은 모양으로 실패했습니다. `cbrd_27139`은 54 FAIL / 0 PASS(약 30개 PR)이고, `cbrd_28270`은 #8740 merge 이후 3 FAIL / 0 PASS입니다(이전 통과 4회는 모두 PR #8740 자체의 merge 전 head).
- **추론 (게이트상 최종 판정 아님)**: 두 실패 모두 이 PR과 관련성이 낮습니다(`unlikely`). `cbrd_27139`은 TC/CI 환경 결함, `cbrd_28270`은 develop `fc874e82`(#8740) 이후의 TC 전제조건 결함 또는 develop 동작 문제로 보입니다.
- **알려진 이슈 규칙**: `cubrid-tcr check` 결과 두 건 모두 `no_match`입니다. 이 실패를 설명하는 `known` 규칙이나 검증된 flaky 이력은 없습니다.
- **재실행**: 자동 재실행 조건을 충족하지 않습니다. `cbrd_27139`은 모든 실행에서 결정적으로 실패하므로 `/run rerun 46888788379`로는 녹색이 될 수 없습니다.
- **다음 조치**: `cbrd_27139` TC 결함과 `cbrd_28270` 전제조건 실패를 각각 JIRA 이슈로 등록할지 사용자가 판단합니다(아래 9절). 이슈가 생기면 `cubrid-tcr rule add`(제안만 함)를 승인할 수 있습니다. develop run `46915165735`가 끝나면 baseline을 다시 수집합니다.

## 2. CI 스냅숏

| 항목 | 값 |
| --- | --- |
| PR | [CUBRID/cubrid#8838](https://github.com/CUBRID/cubrid/pull/8838) (`OPEN`, draft, `MERGEABLE`, `REVIEW_REQUIRED`) |
| 제목 | `[CBRD-27874] Check VOT bounds in OOS key sizing and replica OID fixup` |
| Head SHA | `b486a531436ff6e6edcd4ff77561d288d10ad1e4` (branch `CBRD-27874`) |
| Run / Attempt | [`46888788379#1`](https://github.com/CUBRID/cubrid/actions/runs/46888788379) |
| 수집기 | `cubrid-ci 0.2.0 (fd05d75dc8ab, release)`, `COLLECT_EXIT=4`, `VERIFY_EXIT=3` |
| 수집 시각 | `2026-12-02T16:42:37Z` (KST 2026-12-03 01:42) |
| assessment | `identity: established`, `observation: incomplete`, `manifest: validated`, `requested_summaries: partial`, `result_matches_observation: true`, `requested_suites_reconciled: true`, `baseline: unavailable` |
| report_mode | `warning`, `regression_conclusions_allowed: false`, `comparison_scope: none` |
| 증거 디렉터리 | `~/.local/share/cubrid-ci-data/github-actions/CUBRID-cubrid/pr-8838/b486a531436ff6e6edcd4ff77561d288d10ad1e4` |
| observation | `observations/20261202T164228.556889943Z-3898954-0` |

`gha-ci: test_sql_by_cci` 상태가 head에 보고되었으므로 이 스위트도 수집했습니다.

| 스위트 | 수집/검증 | Actions | 샤드 | 계획 / 실행 | 통과 | 실패 | 에러 | 스킵 | TC 브랜치 / SHA |
| --- | --- | --- | ---: | ---: | ---: | ---: | ---: | ---: | --- |
| `test_medium` | `completed` / `validated` | `SUCCESS` | 1 | 975 / 975 | 975 | 0 | 0 | 0 | `33223a6164` |
| `test_shell` | `completed` / `validated` | `FAILURE` | 50 | 3,767 / 3,737 | 3,735 | 2 | 0 | 30 | `tc/pr-8838` `4ea3f8e814` |
| `test_sql` | `collection_failed` / `absent` | `SUCCESS` | 10 (`retained`) | — | — | — | — | — | 검증된 요약 없음 |
| `test_sql_by_cci` | `completed` / `validated` | `SUCCESS` | 10 | 18,009 / 18,009 | 18,009 | 0 | 0 | 0 | `33223a6164` |

`test_shell` 합계 검산: 통과 3,735 + 실패 2 = 실행 3,737, 실행 3,737 + 스킵 30 = 계획 3,767.

엔진 빌드 출처: `test_shell`의 50개 샤드 모두 `build.sha = b486a531…`이고 run `46888788379#1`(debug)에서 생성되었습니다. `gha-ci: build (debug|release)`는 `SUCCESS`입니다.

### 별도 게이트 (회귀 실패 아님)

- `github-actions: Check TC PRs` (`FAILURE`, [run 46888725305](https://github.com/CUBRID/cubrid/actions/runs/46888725305/job/143486703980)): `TC Merge Gate FAILED — TC changes are not on TC develop yet`. Draft TC PR [cubrid-testcases#4576](https://github.com/CUBRID/cubrid-testcases/pull/4576)과 [cubrid-testcases-private-ex#5278](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/5278)은 둘 다 `changedFiles: 0`입니다. TC 최종 처리는 최종 merge handoff에서 다룹니다.

## 3. 수집 원장과 진단

| 스위트 | 샤드 상태 | 비고 |
| --- | --- | --- |
| `test_medium` | `retained` 1 | |
| `test_shell` | `retained` 50 | |
| `test_sql` | `retained` 10 | 원시 응답은 보존됨. 스위트 판정이 아님 |
| `test_sql_by_cci` | `retained` 10 | |

- 바이너리 예산: 설정 536,870,912 B, 사용 0 B. 예산 제한 없음.
- 진단 (`test_sql`, `kind: integrity`, `identity_or_integrity`): `result identity mismatch: shard 01 JUnit omits 19 testcases that summary_info reports (summary_info 3562/0/0, JUnit 3543/0/0 passed/failed/skipped)`. 누락된 19건은 모두 `sql/_05_plcsql/_01_testspec/_05_bug_fix/` 아래 케이스입니다(cbrd-27500, 27556, 27584, 27633, 27634, 27742, 27927).
- 같은 진단이 이전 head(req 160)와 merge base, 그리고 PR #8895, #8848, #8837 등 다른 PR의 수집에서도 반복되었습니다([cbrd-28012/ci-analysis-pr8895.md](../cbrd-28012/ci-analysis-pr8895.md)). PR 결함 증거가 아니라 CI 산출물 또는 수집기 검증 쪽 문제로 보입니다(추론). `summary_info` 기준으로 shard 01 실패는 0건이지만 검증되지 않은 값이므로 판정에 쓰지 않습니다. 무결성 오류는 우회하지 않았습니다.

## 4. 실패 목록

| 스위트 | 테스트케이스 | 결과 | 관측 시그니처 | baseline 분류 | 범주 | PR relation | 신뢰도 |
| --- | --- | --- | --- | --- | --- | --- | --- |
| `test_shell` | `shell/_06_issues/_26_2h/cbrd_27139/cases/cbrd_27139.sh` (shard 40) | failure | `cbrd_27139-1..` `NOK client-server case N: no CASE line in the gdb output`, `Function "qo_plan_cmp" not defined. Breakpoint 1 (qo_plan_cmp) pending.`, `PROBE ERROR Couldn't write extended state status: Bad address.` | `uncomparable` (baseline 없음) | TC/CI 환경 결함 | `unlikely` | high (추론) |
| `test_shell` | `shell/_40_guava/cbrd_28270/cases/cbrd_28270.sh` (shard 15) | failure | `cbrd_28270-10 : NOK S2: in none of 5 rounds did the busy sessions attach uneven: (10 10 10 10) x5`. S1의 1~9번은 OK | `uncomparable` (baseline 없음) | develop `fc874e82` 이후 TC 전제조건 미충족 | `unlikely` | medium (추론) |

합계: head 실패 2, `also_observed_on_base` 0, `additional_on_head` 0, `uncomparable` 2, `base_only` 해당 없음(baseline 없음).

## 5. 원인 분석 (추론 범위 제한)

### 그룹 A: `cbrd_27139` — gdb가 CI 빌드에서 `qo_plan_cmp`를 찾지 못함

- **관측**
  - 실패 메시지(`failures/shell_06_issues_26_2h_cbrd_27139_cases_cbrd_27139_sh-a09e056b7e/message.txt`): 모든 client-server case에서 gdb가 `Function "qo_plan_cmp" not defined.`와 `Breakpoint 1 (qo_plan_cmp) pending.`을 출력합니다. 이어서 `PROBE ERROR Couldn't write extended state status: Bad address.`가 3번 나오고, 질의는 정상 종료됩니다(`count(*) 5000`, `[Inferior 1 ... exited normally]`). CASE 줄은 하나도 없습니다.
  - TC 소스(`git -C ~/gh/cubrid-testcases-private-ex/develop show 4ea3f8e814:shell/_06_issues/_26_2h/cbrd_27139/cases/cbrd_27139.sh`): gdb python `Breakpoint` 클래스로 `qo_plan_cmp`에 중단점을 걸고 `qo_plan_cmp ((QO_PLAN *) a, (QO_PLAN *) b)`를 직접 호출합니다. TC는 cubrid-testcases-private-ex `3850df5d3`(#5205, 2026-12-02)에서 추가되었습니다.
  - 엔진 소스: `qo_plan_cmp`는 `src/optimizer/query_planner.c:434`에서 `static`으로 선언되고 `:9124`에서 정의됩니다(head `b486a53143`과 merge base `fc874e82ad` 모두 같은 위치). PR은 이 파일을 바꾸지 않습니다.
  - Chronicle: 54 FAIL / 0 PASS. 첫 실패는 2026-12-02T05:05Z이고, PR #8883, #8761, #8783, #8866, #8780, #8878, #8886, #8493, #8836, #8539, #8873, #8888, #8892, #8893, #8890, #8549, #8889, #8895, #8815, #8868 등 여러 엔진·TC 리비전에서 실패했습니다.
- **추론**: CI debug 빌드에서 gdb가 static 함수 `qo_plan_cmp`의 심볼을 해석하지 못합니다(인라인, 심볼 미노출, 또는 CS 모드에서 로드되는 라이브러리 문제). 컨테이너 안의 gdb ptrace 문제(`Bad address`)가 함께 있을 수 있습니다. 엔진 변경과 무관한 TC/CI 환경 결함입니다.
- **미확인**: 심볼을 찾지 못하는 정확한 원인(인라인, strip, gdb 버전, 컨테이너 권한). 로컬 debug 빌드에서 이 TC가 통과하는지.
- **반증 조건**: 같은 CI 환경에서 develop 커밋(PR 변경 없음)으로 이 TC가 통과하면 이 추론은 틀립니다. 현재까지 그런 실행은 없습니다.
- **다음 조치**: TC 결함 JIRA 이슈를 등록하고(사용자 판단), TC가 gdb 심볼 해석에 의존하지 않도록 고치거나 CI 환경을 맞춥니다. 이슈가 생기면 9절의 규칙 제안을 승인할 수 있습니다.

### 그룹 B: `cbrd_28270` — S2에서 busy 세션이 한 번도 고르지 않게 붙지 않음

- **관측**
  - 실패 메시지(`failures/shell_40_guava_cbrd_28270_cases_cbrd_28270_sh-48a72d8e6e/message.txt`): S1의 1~9번은 모두 OK(4개 worker, 41개 busy 세션이 고르게 분배, 각 worker `11 10 10 10`). 10번 S2만 NOK이며, 5라운드 모두 `(10 10 10 10)`입니다.
  - TC 소스(`4ea3f8e814:shell/_40_guava/cbrd_28270/cases/cbrd_28270.sh` 50~59행): S2는 busy 세션이 고르지 않게 붙은 라운드를 찾아야 rebalancing을 검사합니다. 이미 고른 라운드면 서버를 다시 시작하고 최대 5라운드까지 시도합니다. 그런 라운드가 없으면 각 라운드 수를 적은 NOK를 씁니다. 즉 이 NOK는 rebalancing 검사 실패가 아니라 **전제조건을 만들지 못한 것**입니다.
  - TC blob `ac385c03…`은 Chronicle에 색인된 7개 occurrence(6개 run, TC `5a799307ea`, `61fda58b8a`, `269979a2b8`, `7e8baa9f5e`, `4ea3f8e814`)에서 모두 같습니다.
  - Chronicle: 4 PASS는 모두 PR #8740 자체의 merge 전 head(엔진 `0b115fb196`, `2e7a04572e`, `b5f1651176`)입니다. 3 FAIL은 #8740 merge(`fc874e82ad`, 2026-12-02 21:12 KST) 이후의 develop 기반 PR(#8895, #8868, #8838)입니다. merge 이후 통과 기록은 없습니다.
  - PR #8838의 merge base는 `fc874e82ad`입니다. PR 변경 파일은 연결 배치 코드와 관련이 없습니다.
- **추론**: merge된 develop 엔진에서는 새 세션이 항상 고르게 배치되어, TC의 S2 전제조건(고르지 않은 초기 배치)이 CI 환경에서 성립하지 않습니다. 원인은 TC 전제조건이 너무 엄격하거나, merge 전 head와 squash 결과의 동작 차이, 또는 develop 동작 결함일 수 있습니다. merge 이후 3/3 실패이므로 flaky로 볼 근거는 부족합니다.
- **미확인**: merge 전 head(`b5f1651176` 등)와 `fc874e82ad`의 연결 배치 코드 차이(로컬 checkout에 해당 객체 없음). develop push run `46915165735`의 결과.
- **반증 조건**: develop run `46915165735`(엔진 `fc874e82ad`, PR 변경 없음)에서 `cbrd_28270`이 통과하고 PR head에서만 실패가 반복되면 이 추론은 약해집니다. 그래도 PR 변경 파일과 무관하므로 flaky 쪽으로 다시 판단해야 합니다.
- **다음 조치**: develop run `46915165735`의 `test_shell` 결과를 확인합니다. 실패하면 CBRD-28270 후속 이슈(TC 전제조건 또는 배치 동작)를 등록할지 사용자가 판단합니다.

## 6. Merge base 비교

| 항목 | 값 |
| --- | --- |
| Head | `b486a531436ff6e6edcd4ff77561d288d10ad1e4` (`CBRD-27874`) |
| Target / tip | `develop` / `fc874e82ad819596628c9503d260dfd7b7b0756a` (관측 시각 `2026-12-02T16:43:00Z`) |
| Merge base | `fc874e82ad819596628c9503d260dfd7b7b0756a` (`[CBRD-28270] Place and rebalance connections by active connections (#8740)`) |
| Baseline run | [`46915165735#1`](https://github.com/CUBRID/cubrid/actions/runs/46915165735) — 4개 스위트 모두 `PENDING`(`running`) |
| 수집/검증 | `BASE_EXIT=3`, `BASE_VERIFY_EXIT=3`, `baseline: unavailable`, `requested_summaries: none` |

**baseline을 사용할 수 없습니다.** merge base의 develop CI가 수집 시점에 아직 실행 중이었으므로 검증된 baseline 요약이 없습니다. 모든 head 실패는 `uncomparable`입니다. `git diff --stat fc874e82ad b486a53143`는 위의 3개 파일(+274/−37)만 보여 줍니다.

## 7. 테스트케이스 이력

- 도구: `cubrid-tcc 0.3.0`, `cubrid-tcr 0.2.1`.
- 현재 run 동기화: `cubrid-tcc sync-data --run 46888788379 --suite test_shell --revisit-limit 0 --json` 성공(observations 3,767, inserted_snapshots 50, partial_snapshots 2, unavailable_files 3, failures 없음).
- 질의: `cubrid-tcc history <TC> --suite test_shell --json`, 두 TC 모두 `SEEN_BEFORE`.

| TC | 현재 occurrence | 이력 | 첫 실패 / 마지막 | 판단 |
| --- | --- | --- | --- | --- |
| `cbrd_27139.sh` | id 208135, run 46888788379 shard 40, 엔진 `b486a53143`, TC `4ea3f8e814` | 54 FAIL / 0 PASS, 모두 develop 기반 | 2026-12-02T05:05Z / 16:27Z | 결정적 실패. flaky 아님 |
| `cbrd_28270.sh` | id 208110, run 46888788379 shard 15, 엔진 `b486a53143`, TC `4ea3f8e814` | 3 FAIL / 4 PASS. PASS는 모두 PR #8740 merge 전 head | 2026-12-02T15:32Z / 16:29Z | merge 이후 3/3 실패. flaky 검증 안 됨 |

- 공백: `cubrid-tcr`의 `sync_hint`(`cubrid-tcc sync-data --missing --since 2026-11-19T06:08:07Z --until 2026-11-25T01:56:09Z --suite shell`)는 실행하지 않았습니다. 두 TC 모두 2026-11-25 이후에 추가되었으므로 이 공백은 판단에 영향이 없습니다(추론).
- 이력은 PR 무관성이나 동일 근본 원인을 증명하지 않습니다. 또한 CI 요구 사항을 면제하지 않습니다.

## 8. 알려진 이슈와 JIRA 중복 검사

- `cubrid-tcr --json check --ci-attempt <test_shell> --record`: 두 건 모두 `no_match`(규칙 없음). `history.freshness: FRESH`.
- `cubrid-jira-dup candidate-find --json`(sync 포함, exit 0):
  - `cbrd_27139`: 정확히 일치하는 이슈가 없습니다. 후보는 원래 수정 이슈인 CBRD-27139(Tested), CBRD-27130(Resolved), CBRD-27146(Develop)이며 TC 결함 자체를 다루지 않습니다.
  - `cbrd_28270`: 정확히 일치하는 이슈가 없습니다. 후보는 CBRD-28270(Resolved, 기능 자체), CBRD-28288(Resolved, 서버 시작 직후 worker 미배정), CBRD-28323(Confirmed, 배치/이동 로깅과 테스트용 controller)입니다. CBRD-28323은 TC가 배치를 제어할 수단을 제공할 수 있어 관련성이 있습니다(추론).
- 새 버그 후보: 두 건 모두 활성 이슈나 규칙에 연결되지 않았으므로 후보로 기록합니다(PR 결함 아님).

### 이번 분석의 `cubrid-tcr` 기록

- `signature add` `cbrd28270-s2-precondition-never-uneven` (`--text "in none of 5 rounds did the busy sessions attach uneven"`). 이후 `check --record` 결과: `cbrd_28270` `added`, `cbrd_27139` `unchanged`(기존 시그니처 `cbrd27139-gdb-qo-plan-cmp-undefined`).
- `note` #38 (`cbrd_28270`): TC blob이 7개 실행에서 같고, merge 이후 3/3 실패하며, develop run `46915165735`가 진행 중이라는 사실 (ref: run `46888788379`).
- `note` #39 (`cbrd_27139`): 54 FAIL / 0 PASS, `PROBE ERROR ... Bad address` 동반, JIRA 이슈와 규칙 없음 (ref: run `46888788379`).
- **규칙 제안 (승인하지 않음)**: 아래 규칙은 사용자 승인 후에만 `--yes --approved-by <user>`로 추가합니다. JIRA 이슈가 생기면 `--expires` 대신 `--issue`를 씁니다.

```bash
cubrid-tcr rule add --id cbrd27139-gdb-symbol-ci \
  --signature cbrd27139-gdb-qo-plan-cmp-undefined \
  --expires 2026-12-17 \
  --not-covered "CASE lines that are printed but show a wrong verdict; any NOK other than 'no CASE line in the gdb output'"
```

`cbrd_28270`에는 규칙을 제안하지 않습니다. develop baseline 결과가 없고, flaky와 develop 결함 중 어느 쪽인지 정해지지 않았기 때문입니다.

## 9. 우선순위 조치

1. **재실행하지 않음**: `/run rerun 46888788379`는 `cbrd_27139` 때문에 결정적으로 다시 실패합니다. 자동 재실행 조건(모든 실패가 `known` 규칙, 검증된 flaky, 또는 죽은 샤드로 설명됨)을 충족하지 않습니다.
2. develop run [`46915165735`](https://github.com/CUBRID/cubrid/actions/runs/46915165735)가 끝나면 `cubrid-ci collect-base https://github.com/CUBRID/cubrid/pull/8838 --suite test_medium --suite test_sql --suite test_shell --suite test_sql_by_cci --json`으로 baseline을 다시 수집해 두 TC를 비교합니다.
3. 사용자 판단: `cbrd_27139` TC 결함 이슈와 `cbrd_28270` S2 전제조건 이슈를 등록할지 결정합니다(`cubrid-jira-issue-write`). 등록 후 8절의 규칙 제안을 승인하거나 수정합니다.
4. 별도 후속 작업: `test_sql` shard 01 JUnit 19건 누락(PL/CSQL `_05_bug_fix`)은 여러 PR과 develop에서 반복됩니다. CI 산출물 또는 `cubrid-ci` 검증 쪽 원인을 따로 조사합니다.
5. TC Merge Gate는 최종 merge handoff에서 처리합니다(TC PR 변경 0건).

## 10. 증거 파일

- head 요약: `<evidence>/providers/github-actions/runs/46888788379/attempts/1/{test_medium,test_shell,test_sql_by_cci}/summary.json`
- 실패: `<evidence>/providers/github-actions/runs/46888788379/attempts/1/test_shell/failures/shell_06_issues_26_2h_cbrd_27139_cases_cbrd_27139_sh-a09e056b7e/{message.txt,diff.txt,metadata.json}`
- 실패: `<evidence>/providers/github-actions/runs/46888788379/attempts/1/test_shell/failures/shell_40_guava_cbrd_28270_cases_cbrd_28270_sh-48a72d8e6e/{message.txt,diff.txt,metadata.json}`
- head observation: `<evidence>/observations/20261202T164228.556889943Z-3898954-0/result.json`
- baseline 선택: merge base `fc874e82ad`, run `46915165735#1`(실행 중, 검증 요약 없음)

`<evidence>` = `~/.local/share/cubrid-ci-data/github-actions/CUBRID-cubrid/pr-8838/b486a531436ff6e6edcd4ff77561d288d10ad1e4`

## 11. 추가 관측: `test_shell` 단독 재수집 (Space Lead 재분석)

- 요청: Commander가 run `46888788379`의 `gha-ci: test_shell` 실패 분석을 지시했습니다. 대상 스위트는 `test_shell` 하나입니다.
- 4개 스위트 재수집(`observations/20261202T164458.991433059Z-3972701-0`)도 `test_sql`에서 같은 무결성 불일치(`collect.log` 내용 불일치)로 `COLLECT_EXIT=4`였습니다. 무결성 실패는 우회하지 않았습니다.
- `test_shell` 단독 수집(`observations/20261202T164538.255121560Z-3995411-0`): `COLLECT_EXIT=0`, `VERIFY_EXIT=0`, assessment `observation: complete`. `report_mode`는 `full`이지만 baseline이 없어 `regression_conclusions_allowed: false`, `comparison_scope: none`입니다.
- 실패 목록은 4절과 같습니다(2건, 계획 3,767 / 실행 3,737 / 통과 3,735 / 스킵 30).
- `cubrid-tcr check --ci-attempt … --record`: 두 건 모두 `no_match`, record `unchanged`. `cubrid-tcr unblock --pr 8838`: `NEEDS ANALYSIS`(미분류 2건). 등록된 blocker 없음.
- Chronicle(`cubrid-tcc 0.3.0`, run sync 후): `cbrd_27139` FAIL 54 / PASS 0, `cbrd_28270` FAIL 3 / PASS 4(PASS 4회는 모두 PR #8740 자체). 7절과 같습니다.
- baseline: `cubrid-ci collect-base … --suite test_shell` 결과 `BASE_EXIT=3`, baseline `unavailable`. merge base `fc874e82ad`의 develop run [`46915165735`](https://github.com/CUBRID/cubrid/actions/runs/46915165735)은 확인 시점에 shell 샤드 50개가 모두 `queued`였습니다.
- **관측**: `qo_plan_cmp`는 `fc874e82ad:src/optimizer/query_planner.c:9124`의 `static` 함수입니다. PR은 `query_planner.c`를 변경하지 않습니다.
- **추론**: CI 빌드에서 이 `static` 함수가 인라인되거나 심볼로 남지 않아 gdb가 `Function "qo_plan_cmp" not defined`를 출력하는 것으로 보입니다. 반증 조건: 같은 CI 빌드 산출물의 심볼 테이블에 `qo_plan_cmp`가 있으면 이 추론은 틀립니다.
- JIRA 중복 후보(`cubrid-jira-dup candidate-find`, 읽기 전용): `cbrd_27139` 1순위 후보는 CBRD-27146(Develop, `qo_plan_cmp` 2차 재설계), CBRD-27130(Resolved), CBRD-27139(Tested)입니다. `cbrd_28270` 후보는 CBRD-22369(Closed), CBRD-28270(Resolved)입니다. 이 CI 실패 자체를 다루는 열린 이슈는 찾지 못했습니다. 이슈와 규칙은 등록하지 않았습니다.

### 판정: `blocked_on_develop_tc`

- 두 실패 모두 PR 관련성 `unlikely`(신뢰도 중간~높음). PR 결함이나 develop 뒤처짐의 증거는 없습니다(head는 develop `fc874e82ad` 위로 rebase됨).
- `cbrd_27139`은 모든 실행에서 결정적으로 실패하므로 재실행은 녹색을 만들 수 없습니다. 재실행하지 않았습니다.
- 해소 조건: `cbrd_27139` TC 또는 CI 빌드의 심볼 문제 수정, `cbrd_28270` S2 전제조건 문제의 develop/TC 수정. 그 뒤 `/run rerun` 또는 `/run all`을 실행합니다.

## 12. 정정과 JIRA 등록 (2026-12-03)

- **cbrd_27139 원인 가설 철회.**
  - 5절과 11절의 "static 함수 `qo_plan_cmp`가 인라인되었거나 심볼이 노출되지 않았다"는 가설을 철회한다.
  - `Function "qo_plan_cmp" not defined.` 다음에 `Breakpoint 1 (qo_plan_cmp) pending.`이 나온다. 이것은 TC가 `set breakpoint pending on`을 쓸 때 라이브러리 로드 전에 나오는 정상 출력이다.
  - CI에서도 중단점은 걸린 것으로 보인다.
  - 그 뒤 gdb가 `qo_plan_cmp(...)`를 직접 호출했고, 이 호출이 `Couldn't write extended state status: Bad address`로 실패했다(추론).
  - 원인 후보는 gdb, 커널, CPU, 컨테이너 ptrace 환경이다.
- **cbrd_28270 보충.**
  - PR #8740의 마지막 head `b5f1651176`과 merge 결과 `fc874e82ad`에서 `src/connection/` 트리가 같다(`b04e95f1`).
  - 관측된 TC 리비전에서 TC blob도 같다(`ac385c03`).
  - 그러므로 통과에서 실패로 바뀐 원인은 배치 코드 변경이 아니다. develop의 다른 변경이나 CI 환경 차이가 원인 후보다.
- **JIRA 등록(사용자 승인).**
  - [CBRD-28579](https://jira.cubrid.org/browse/CBRD-28579): cbrd_27139. Relates CBRD-27139.
  - [CBRD-28580](https://jira.cubrid.org/browse/CBRD-28580): cbrd_28270. Relates CBRD-28270.
  - 두 testcase를 각 이슈에 tracks로 연결했다.
  - known-issue 규칙은 제안만 했고 승인하지 않았다.
- **상태.** PR #8838은 `blocked_on_develop_tc`이다. 사용자 지시에 따라 CBRD-28580 수정이 develop에 반영될 때까지 대기한다. CBRD-28579도 모든 PR의 `test_shell`을 실패시키므로 함께 확인해야 한다.
