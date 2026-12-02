# test_shell 실패 분석: PR #8848 run 46894093266

## 결론

- **판정:** `blocked_on_develop_tc`. PR 결함은 없습니다.
- **실패 2건은 develop 기반 PR 전체에서 함께 깨지는 TC입니다.**
  - `shell/_06_issues/_26_2h/cbrd_27139/cases/cbrd_27139.sh`
  - `shell/_40_guava/cbrd_28270/cases/cbrd_28270.sh`
- **이전 run의 실패 2건은 이번 run에서 통과했습니다.**
  - `cbrd_25619`: 엔진 수정 `7200b0ef7a`로 fetch 수가 복원되었습니다.
  - `bug_xdbms_sus1468`: develop TC 수정 `89a8bd639`가 동기화되었습니다.
- **rerun하지 않습니다.** 두 TC는 engine develop과 TC develop 어디에도 수정이 없어, rerun해도 같은 실패가 반복됩니다.
- **한계:** merge-base 기준선(`fc874e82`)은 수집하지 못했습니다(`unavailable`, 완료된 develop shell run 없음). 그래서 기준선 비교 대신 Chronicle 이력과 다른 PR의 동일 증상으로 판정했습니다.

## CI 스냅샷

| Context | 상태 | 비고 |
|---|---|---|
| build (debug) | SUCCESS | |
| build (release) | SUCCESS | |
| test_medium | SUCCESS | |
| test_sql | SUCCESS | |
| test_sql_by_cci | SUCCESS | optional |
| test_shell | FAILURE | planned 3767, passed 3735, failures 2, errors 0, skipped 30 |
| Check TC PRs (TC Merge Gate) | FAILURE | TC PR 2건이 열려 있음. 최종 merge handoff 때 처리합니다. |

- **Run:** <https://github.com/CUBRID/cubrid/actions/runs/46894093266>, attempt 1
- **Trigger:** `/run all` <https://github.com/CUBRID/cubrid/pull/8848#issuecomment-7347270517>

## 증거 범위

- **PR head:** `7200b0ef7ab357663285c5e1b2aecd29424f2700`
  - develop `fc874e82ad` 위에 `4e392bad83`과 `7200b0ef7a`를 얹은 커밋입니다.
- **TC 브랜치:** private `tc/pr-8848` `3fbbf2456`, 내용은 develop과 같습니다.
- **수집기:** `cubrid-ci 0.2.0 (fd05d75dc8ab)`
  - 수집 시각: 2026-12-02T17:04:33Z, `test_shell`만 수집
  - verify exit 0, report mode `full`
- **증거 디렉터리:** `~/.local/share/cubrid-ci-data/github-actions/CUBRID-cubrid/pr-8848/7200b0ef7ab357663285c5e1b2aecd29424f2700/providers/github-actions/runs/46894093266/attempts/1/test_shell`
- **기준선:** `collect-base`가 exit 3으로 `unavailable`을 반환했습니다.
  - 대상 develop: `09a34bf50c`, merge base `fc874e82ad`, 관측 시각 2026-12-02T17:05:37Z
  - develop run `46915165735`(`09a34bf50c`)은 그 시점에 queued 상태였습니다.

## 실패 목록

| Testcase | Shard | 관측 시그니처 | PR 관련성 | 신뢰도 |
|---|---|---|---|---|
| `shell/_06_issues/_26_2h/cbrd_27139/cases/cbrd_27139.sh` | 41 | 모든 case에서 gdb가 `Function "qo_plan_cmp" not defined` 출력, `CASE` 줄 없음 (NOK 88줄) | unlikely | high |
| `shell/_40_guava/cbrd_28270/cases/cbrd_28270.sh` | 15 | `S2: in none of 5 rounds did the busy sessions attach uneven: (10 10 10 10) (10 10 10 10) (9 11 10 10) (10 10 10 10) (9 10 10 11)` | unlikely | high |

시그니처 기준으로 head 실패 2건은 모두 `uncomparable`입니다(기준선 없음).

## 원인 분석

### cbrd_27139: gdb가 qo_plan_cmp 심볼을 찾지 못함

- **관측**
  - Chronicle 이력은 58 FAIL / 0 PASS이고, 모두 develop 기반 PR입니다.
  - 첫 실패는 2026-12-02T05:05Z로, TC `3850df5d3`이 추가된 직후입니다.
  - 약 30개 PR에서 엔진 변경과 무관하게 실패합니다. 예를 들어 PR 8895는 unit_tests만 바꿉니다.
- **추론:** CI 빌드에서 `qo_plan_cmp`를 gdb가 해석할 수 없습니다(static, 인라인, 또는 디버그 정보 부재). 즉 TC/CI 환경 결함입니다. 이 PR은 optimizer를 건드리지 않습니다.
- **반증 조건:** 같은 TC가 develop이나 다른 PR에서 PASS하는데 이 PR에서만 FAIL하면, 이 판정은 틀린 것입니다.
- **다음 조치:** TC 작성자 또는 CBRD-27139 담당자가 TC 또는 빌드를 수정해야 합니다. 수정이 develop에 들어가면 `tc/pr-8848`를 동기화한 뒤 `/run rerun`을 실행합니다.

### cbrd_28270: S2 전제조건(세션 쏠림)이 성립하지 않음

- **관측**
  - Chronicle 이력은 7 FAIL / 4 PASS입니다.
  - 4 PASS는 모두 PR 8740 자체의 merge 전 head입니다.
  - 7 FAIL은 모두 #8740 merge(`fc874e82`) 이후 develop 기반 PR입니다(8895, 8868, 8754, 8838, 8896, 8848).
  - TC blob은 모든 run에서 같습니다.
- **추론:** #8740 merge 이후 develop의 connection 배치 동작 결함이거나, TC 전제조건 결함입니다. 이 PR의 OOS read-ahead는 broker/connection 배치와 무관합니다.
- **반증 조건:** develop 자체 run(`46915165735` 등)에서 이 TC가 PASS하고, OOS 무관 PR들도 PASS하는데 이 PR에서만 FAIL하면, 이 판정은 틀린 것입니다.
- **다음 조치:** CBRD-28270 담당자가 확인해야 합니다. 수정이 develop에 반영되면 engine 동기화 여부를 판단한 뒤 rerun합니다.

## develop 뒤처짐 확인

- **engine:** `HEAD..origin/develop`은 1커밋입니다(`09a34bf50c` [CBRD-28259] loaddb 파티션 배치 삽입). 두 TC와 무관합니다.
- **TC:** private develop에는 `3fbbf2456` 이후 새 커밋이 없습니다. `cbrd_27139`와 `cbrd_28270`의 마지막 변경은 각각 TC 추가 커밋(`3850df5d3`, `0c6a7c045`)입니다.
- 따라서 develop 동기화로 해결되는 실패는 없습니다.

## 이전 실패의 해소 확인

| Testcase | 이전 run 46506186435 | 이번 run 46894093266 |
|---|---|---|
| `shell/_10_plcsql/cbrd_25619/cases/cbrd_25619.sh` | FAIL (PR 직접 원인: heap header fix로 fetch +4) | PASS (shard 43, 8.4s, `<failure>` 없음) |
| `shell/_05_addition/bug_xdbms_sus1468/cases/bug_xdbms_sus1468.sh` | FAIL (기존 TC 결함) | PASS (shard 05, 21.1s, `<failure>` 없음) |

## 기록한 지식

- `cubrid-tcr check --ci-attempt ... --record`: 두 건 모두 `no_match`(규칙 없음)이고, occurrence를 기록했습니다.
- 두 TC에 `cubrid-tcr note`를 추가했습니다(ref `run:46894093266`).
- 지시에 따라 tcr 규칙과 JIRA 이슈는 자동 등록하지 않았습니다.

## 조치 우선순위

1. 두 TC의 develop 측 수정을 기다립니다(`blocked_on_develop_tc`).
2. 수정이 develop에 들어가면 `tc/pr-8848`(및 필요하면 engine)을 동기화한 뒤 `/run rerun 46894093266`을 실행합니다. 이것은 Step 3 eligibility 확인 후 진행합니다.
3. TC Merge Gate(`Check TC PRs`)는 최종 merge handoff에서 처리합니다.
