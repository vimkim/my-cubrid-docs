# CI 분석: PR #8493 run 46863051590 (경고 보고서)

> **이 스냅샷은 수집이 완전하지 않다.** `test_sql` 수집이 무결성 검사에서 실패해(아래 참고) `report_mode`가 `warning`이다. 따라서 회귀·근본 원인에 대한 공식 결론은 내리지 않는다. 아래 판단은 원시 증거와 이력에 근거한 관찰이다.

## 요약

- 대상: PR #8493 head `d9603f814c8077ec530278371cdedc8299a5c558`, gha-ci run [46863051590](https://github.com/CUBRID/cubrid/actions/runs/46863051590) attempt 1.
- 실패 테스트케이스는 2개다. 둘 다 PR 변경(OOS 빈 페이지 재사용)과 관련이 없어 보인다.
  1. `sql/_13_issues/_26_2h/cases/cbrd_28455.sql`: `test_sql`, `test_sql_by_cci` shard 03에서 실패.
     - TC는 develop 동기화로 `tc/pr-8493`에 들어왔다(testcases `98f9f1af0`, #4529).
     - 짝이 되는 엔진 수정 `9a1f70b2ab`(CBRD-28455, #8803)는 엔진 head에 없다. head보다 develop이 8커밋 앞서 있다.
  2. `shell/_06_issues/_26_2h/cbrd_27139/cases/cbrd_27139.sh`: `test_shell` shard 41에서 실패.
     - 2026-12-02T05:05Z부터 develop 기반 PR 약 30개에서 53회 실패했고, 그 뒤로 통과한 적이 없다.
     - gdb가 `Function "qo_plan_cmp" not defined`를 출력하고 CASE 줄을 찍지 못한다.
- `/run rerun` 불가: develop을 `tc/pr-8493`에 병합했지만 엔진 head에는 짝이 되는 엔진 수정이 없다(cubrid-ci-trigger Step 3 disqualifier). `cbrd_28455`는 rerun해도 같은 결과가 나온다.
- 다음 조치(사용자 승인 필요): 엔진 PR에 develop을 병합해 push한 뒤 `/run all`을 실행한다. `cbrd_27139`는 develop 전체의 문제라 병합해도 빨간색으로 남을 수 있다. 이 문제는 별도 이슈로 다룬다.

## CI 스냅샷

| Suite | 상태 | 수집 | 통계 | 실패 |
|---|---|---|---|---|
| build (debug/release) | SUCCESS | - | - | - |
| test_medium | SUCCESS | validated | - | 0 |
| test_shell | FAILURE | validated | 3765 계획, 3734 통과, 1 실패, 30 skip | `cbrd_27139.sh` (shard 41) |
| test_sql | FAILURE | `collection_failed` | 원시 JUnit에서 shard 03 실패 1건 | `cbrd_28455.sql` (shard 03) |
| test_sql_by_cci | FAILURE | validated | 18002 실행, 18001 통과, 1 실패 | `cbrd_28455.sql` (shard 03) |

## 증거 범위와 한계

- 수집기: `cubrid-ci 0.2.0 (fd05d75dc8ab, release)`. 관측 시각 2026-12-02T16:30Z.
- 증거 디렉터리: `~/.local/share/cubrid-ci-data/github-actions/CUBRID-cubrid/pr-8493/d9603f814c.../observations/20261202T163021.986495878Z-3636613-0`.
- `test_sql` 수집 실패 원인: shard 01의 JUnit에 `summary_info`보다 테스트케이스가 19개 적다(3543 대 3562, 모두 `sql/_05_plcsql/...`). 그래서 수집기가 suite 요약을 만들지 않았다. shard 03의 실패는 원시 JUnit(`raw/shards/03/linux_sql_64bit_optdebug.xml`)에서 직접 확인했다. 실패 1건, `cbrd_28455.sql`.
- 수집기가 `test_sql` 요약을 검증하지 못했으므로 merge-base 기준 비교는 하지 않았다.
- testcase SHA: `test_sql_by_cci` 메시지는 testcases `278140617a`를 가리킨다.

## 실패 분석

### `cbrd_28455.sql` (`test_sql`, `test_sql_by_cci`)

- 관찰:
  - OR의 한 피연산자가 행을 반환하지 않는 서브쿼리에 대한 IN이나 `= ANY`일 때, `count(*)`가 기대값 2 대신 0을 반환한다. 나머지 OR 피연산자도 함께 사라진다.
  - 이 TC는 2026-12-02 19:34 KST에 develop에 추가됐다(testcases `98f9f1af0`).
  - 짝이 되는 엔진 수정 `9a1f70b2ab`는 `d9603f814c`의 조상이 아니다(`git merge-base --is-ancestor`로 확인).
  - `cubrid-tcr`: `test_sql_by_cci`는 job 단위 규칙 `sql-by-cci-every-branch-20270108`에 걸려 `known_job`으로 나온다. 이 규칙은 증상 분석까지 대신하지 않는다. `sql`에는 이 실행 외에 실패 이력이 없다(실패 2건은 모두 이 실행이고 통과는 18건).
- 추론: TC가 기대하는 동작은 `9a1f70b2ab`에 있고 엔진 head에는 없다. PR 관련성: `unlikely`. 신뢰도: 높음.
- 반증 조건: `9a1f70b2ab`가 들어간 엔진에서도 같은 차이가 나면 이 추론은 틀렸다.
- 조치: develop을 엔진 PR에 병합하고 `/run all`을 실행한다.

### `cbrd_27139.sh` (`test_shell`)

- 관찰:
  - 모든 케이스가 `NOK`다. gdb 출력 끝이 `Function "qo_plan_cmp" not defined. Breakpoint 1 (qo_plan_cmp) pending.`이고, CASE 줄이 없다.
  - `cubrid-tcr`/`cubrid-tcc` 이력: 2026-12-02T05:05Z부터 develop 기반 PR(#8868, #8815, #8895, #8889, #8883 등)에서 53회 실패, 0회 통과.
  - 엔진 수정 `1e9d4dec1f`(CBRD-27139)는 head에 있다. `qo_plan_cmp`는 head와 develop 모두에 `static` 함수로 남아 있다.
- 추론: develop 쪽 변경이나 CI 빌드·환경 변화로 gdb가 이 static 함수를 찾지 못한다. 그 결과 TC 자체가 성립하지 않는다. 원인 커밋은 확인하지 않았다. 첫 실패 시각 직전에 병합된 커밋 중에는 `query_planner.c`를 바꾼 `2c48c513d8`(CBRD-28426)가 있다. PR 관련성: `unlikely`. 신뢰도: 높음.
- 반증 조건: 같은 시기 develop 기반의 다른 PR에서 이 TC가 통과한 기록이 나오면 이 추론은 틀렸다.
- 조치: JIRA 이슈 등록과 `cubrid-tcr` known 규칙 추가를 검토한다(사용자 결정). 이 PR에서 고칠 문제가 아니다.

## cubrid-tcr 기록

- `check --ci-attempt test_shell --record`: 기존 시그니처 `cbrd27139-gdb-qo-plan-cmp-undefined`를 이번 실패에 연결했다.
- `note`(sql): `cbrd_28455.sql`은 `9a1f70b2ab`가 없는 엔진에서 실패하며, 해결 방법은 develop 병합이다.
- `note`(shell): `cbrd_27139.sh`는 2026-12-02T05:05Z부터 develop 전체에서 실패하며, rerun으로는 해결되지 않는다.
- 제안(미승인): `cbrd27139-gdb-qo-plan-cmp-undefined` 시그니처에 대한 known 규칙. 추적 이슈가 먼저 필요하다.
