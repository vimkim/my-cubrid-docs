# CBRD-29064 / PR #9316 CI 분석 (head `5e02337217`, run 50816355214)

> **이 스냅샷으로는 회귀 여부나 근본 원인을 결론 내릴 수 없다.** `test_sql` 수집이 testtools 결함(CUBRIDQA-1693)으로 `collection_failed` 가 되어 `report_mode` 가 `warning` 이다. 아래 실패 목록은 검증된 `test_shell`, `test_sql_by_cci` summary에서 읽었다. 원인 설명은 가설이고, 회귀 판정이 아니다.

## 요약

- 대상: [CUBRID/cubrid#9316](https://github.com/CUBRID/cubrid/pull/9316) `[CBRD-29064] Keep the histogram when MODIFY leaves values unchanged`. head `5e023372172ad843ea4a7000163016299db77c26`. run [50816355214](https://github.com/CUBRID/cubrid/actions/runs/50816355214) attempt 1. cubrid-ci-watch 요청 306.
- 빨간 suite: `test_shell` (실패 4), `test_sql_by_cci` (실패 3), `test_sql` (CI FAILURE, 수집 검증 실패). `test_medium` 은 975/975 통과했다.
- 이 PR은 `src/query/execute_schema.c` 한 파일만 바꾼다(ALTER MODIFY/CHANGE의 histogram drop 조건). 실패 7건은 모두 다른 PR에서도 같은 증상으로 실패한다. 이 PR과의 관계는 모두 `unlikely` 이다.
- 가장 큰 원인 가설(실패 4건): 엔진 PR [#8844](https://github.com/CUBRID/cubrid/pull/8844) (CBRD-28051, `4c75c382be`)가 2026-12-21T13:05Z에 develop에 병합되었다. 그러나 그 TC PR [cubrid-testcases#4582](https://github.com/CUBRID/cubrid-testcases/pull/4582) 와 [cubrid-testcases-private-ex#5283](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/5283) 은 승인 상태로 아직 OPEN이다. 이 run의 tested base `6d2f3be658` 에는 `4c75c382be` 가 들어 있다. 두 TC PR이 바꾸는 파일이 `1003.sql`, `cbrd_26659_oos_bigone.sql`, `cbrd_20145_1` (`histogram.answer`), `cbrd_27924.sh` 와 정확히 같다.
- 나머지 3건은 develop 공통 실패이다: `cbrd_27594.sh` (CTE temp scan이 serial), `cbrd_28792.sql` (trigger 텍스트를 쓴 그대로 저장), `cbrd_28270.sh` (strict flaky).
- 다음 조치: TC PR #4582와 #5283이 병합(tc-pin)된 뒤 새 `/run` 을 실행한다. `/run rerun` 은 source run의 testcase commit을 그대로 쓰므로 CBRD-28051 관련 4건을 green으로 만들 수 없다.

## CI 스냅샷

| Suite | CI 상태 | 수집 상태 | summary | 계획/실행 | 통과 | 실패 | 오류 | skip |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| `test_medium` | SUCCESS | completed | validated | 975/975 | 975 | 0 | 0 | 0 |
| `test_sql` | FAILURE | `collection_failed` | absent | – | – | – | – | – |
| `test_shell` | FAILURE | completed | validated | 3993/3963 | 3959 | 4 | 0 | 30 |
| `test_sql_by_cci` | FAILURE | completed | validated | 18282/18282 | 18279 | 3 | 0 | 0 |

모든 suite는 run 50816355214 attempt 1이다. PR head에 `gha-ci: test_sql_by_cci` status가 있어서 `test_sql_by_cci` 를 포함했다.

## 증거 범위

- 수집기: `cubrid-ci 0.2.0 (0ccbb00bee57, release)`. head 수집 시작 2026-12-21T14:45Z. `collect` exit 4 (`test_sql` integrity 오류). `verify` exit 3: `identity=established`, `observation=incomplete`, `manifest=validated`, `requested_summaries=partial`. `report_mode.py` 결과: `{"mode":"warning","regression_conclusions_allowed":false,"comparison_scope":"none"}`. 기준선 상태(`partial_exact`)를 넣어도 head 판정은 `warning` 그대로이다.
- 관측 디렉터리: `~/.local/share/cubrid-ci-data/github-actions/CUBRID-cubrid/pr-9316/5e023372172ad843ea4a7000163016299db77c26/observations/20261221T144538.134971427Z-2159476-0`
- 테스트된 엔진: merge `247a4ce04a` = head `5e02337217` + develop `6d2f3be658`.
- testcase 리비전:
  - `cubrid-testcases` (`tc/pr-9316`): merge `2211e354bd` = head `0cec188990` + base `5fe011dd1b`. merge commit은 로컬에 없다. `1003.answer` (`311ed22906`)와 `cbrd_26659_oos_bigone.answer` (`165e5b0f26`)는 head와 base에서 blob이 같다. 그래서 이 두 파일은 정확한 소스로 본다. `cbrd_28792` 는 base에만 있다.
  - `cubrid-testcases-private-ex` (`tc/pr-9316`): merge `efc5d57898` = head `39b577a1f2` + base `069c1ef0ab`. merge commit은 로컬에 없다. `histogram.answer` (`73c708862f`)와 `cbrd_27924.sh` (`575c37cacb`)는 head와 base에서 blob이 같다. `cbrd_27594.sh` 는 base에만 있다.
  - testtools `01c8d8f613` (develop).
- `test_sql` 진단: `result identity mismatch: shard 01 JUnit omits 18 testcases that summary_info reports (summary_info 3561/0/0, JUnit 3543/0/0)`. 빠진 18건은 모두 `sql/_05_plcsql/_01_testspec/_05_bug_fix/` 아래에 있다. 이것은 [CUBRIDQA-1693](https://jira.cubrid.org/browse/CUBRIDQA-1693) 증상이다(수정 PR [cubrid-testtools#793](https://github.com/CUBRID/cubrid-testtools/pull/793)). 이 PR의 결함이 아니다.
- 검증되지 않은 관찰(참고용): read-only Actions API에서 `sql` shard 00, 03, 09가 failure이다. 보존된 raw JUnit의 실패 케이스는 `1003.sql` (00), `cbrd_28792.sql` (03), `cbrd_26659_oos_bigone.sql` (09)이다. `test_sql_by_cci` 의 3건과 같다. 이 목록은 suite 판정으로 쓰지 않는다.
- binary budget: 536870912 bytes 중 0 bytes 사용. 산출물 다운로드는 없었다.

## 실패 목록 (검증된 suite만)

| Suite | Testcase (shard) | 결과 | 관찰된 증상 | 기준선 분류 | 범주 | PR 관계 | 신뢰도 |
| --- | --- | --- | --- | --- | --- | --- | --- |
| `test_shell` | `shell/_06_issues/_17_1h/cbrd_20145_1/cases/cbrd_20145_1.sh` (00) | failure | `cbrd_20145_1-4 : NOK`. `histogram.result` 에 `HEAP_GET_MAXSLOTTED_RECLENGTH` 행이 더 있다 | `uncomparable` (TC 트리 다름) | 낡은 answer, CBRD-28051 TC PR 미병합 | `unlikely` | 높음 |
| `test_shell` | `shell/_06_issues/_26_2h/cbrd_27924/cases/cbrd_27924.sh` (49) | failure | `cbrd_27924-1 : NOK`. 37행 명령이 OOS 최대 레코드 크기 오류로 실패한다 | `additional_on_head` (기준선 PASS, TC 트리 같음) | 낡은 TC, CBRD-28051 TC PR 미병합 | `unlikely` | 높음 |
| `test_shell` | `shell/_06_issues/_26_2h/cbrd_27594/cases/cbrd_27594.sh` (01) | failure | 11개 중 8개 NOK. `temp scan: serial`, answer는 `N workers` | `uncomparable` (기준선 TC에 없음) | develop 공통 실패 | `unlikely` | 높음 |
| `test_shell` | `shell/_40_guava/cbrd_28270/cases/cbrd_28270.sh` (38) | failure | `cbrd_28270-6 : NOK`. S1 worker별 busy session이 `11 10 10 10` → `10 10 11 10` 으로 바뀐다 | `uncomparable` (TC 트리 다름) | strict flaky | `unlikely` | 중간 |
| `test_sql_by_cci` | `sql/_01_object/_01_type/_002_bit_varbit/cases/1003.sql` (00) | failure | `bit(1073741823)` CREATE CLASS가 `Error:-1454`, answer는 `0` | `additional_on_head` (기준선 PASS, TC 트리 같음) | 낡은 answer, CBRD-28051 TC PR 미병합 | `unlikely` | 높음 |
| `test_sql_by_cci` | `sql/_13_issues/_26_2h/cases/cbrd_28792.sql` (03) | failure | `_db_trigger` 의 action_definition/condition이 쓴 그대로의 텍스트이다. answer는 출력 형식이다 | `uncomparable` (TC 트리 다름) | develop 공통 실패 | `unlikely` | 높음 |
| `test_sql_by_cci` | `sql/_36_guava/cbrd_26659/cases/cbrd_26659_oos_bigone.sql` (09) | failure | `bit(140000)` CREATE TABLE이 `Error:-1454`. 다음 문장이 `-493`, answer는 `-1397` | `additional_on_head` (기준선 PASS, TC 트리 같음) | 낡은 answer, CBRD-28051 TC PR 미병합 | `unlikely` | 높음 |

합계: head 실패 7 = `additional_on_head` 3 + `uncomparable` 4. `also_observed_on_base` 0. `base_only` 59 (`test_shell` 2: `apis_1125.sh`, `cbrd_27923.sh`. `test_sql_by_cci` 57). `base_only` 는 head 합계에 넣지 않는다.

`additional_on_head` 는 PR 결함의 증거가 아니다. merge base `3d41155f12` 와 tested base `6d2f3be658` 사이에 develop 커밋 30개가 있다. 이 커밋에는 CBRD-28051 (`4c75c382be`)이 들어 있다.

## 원인 분석

### 1. CBRD-28051 엔진 병합 뒤 TC PR 미병합 (4건)

- 관찰:
  - `4c75c382be` 는 `ER_SM_FIXED_PART_EXCEEDS_MAX_RECORD_SIZE` (-1454)를 추가했다. 고정 길이 부분이 한 페이지를 넘는 테이블은 DDL에서 거부된다. 엔진 PR #8844는 2026-12-21T13:05Z에 병합되었다.
  - TC PR #4582 (OPEN, APPROVED, `BLOCKED`)는 `1003.sql/.answer` 와 `cbrd_26659_oos_bigone.sql/.answer` 를 바꾼다. TC PR #5283 (OPEN, APPROVED)은 `cbrd_20145_1/cases/histogram.answer` 에 `HEAP_GET_MAXSLOTTED_RECLENGTH` 행 1개를 넣고, `cbrd_27924.sh` 를 고친다. 그 추가 행은 이 run의 diff에서 더 있는 행과 같다.
  - 정확한 merge base run 50087903378 (엔진 `3d41155f12`)에서 `cbrd_20145_1`, `cbrd_27924`, `1003`, `cbrd_26659_oos_bigone` 은 PASS이다.
  - Chronicle: `cbrd_20145_1` 과 `cbrd_27924` 는 2026-12-21 10:06~12:27Z의 다른 PR run 9건에서 모두 PASS이다. 13:05Z 뒤에 색인된 run은 이 run뿐이다. PR #8844 자기 run (50772658013)은 `tc/pr-8844` 로 PASS이다.
  - `cubrid-tcr` 노트: `cbrd_20145_1` step -4는 RPC가 추가되는 엔진 변경에서 결정적으로 실패한다. 예시로 PR #8844의 `HEAP_GET_MAXSLOTTED_RECLENGTH` 가 적혀 있다.
- 추론: tested base에는 CBRD-28051 엔진 변경이 있다. 그러나 testcase develop에는 그에 맞는 answer가 아직 없다. 그래서 base가 `4c75c382be` 이상인 모든 develop 기반 PR run에서 이 4건이 실패할 것이다.
- 미확인: tc-pin이 #4582와 #5283을 왜 아직 병합하지 않았는지 모른다. #4582는 `mergeStateStatus=BLOCKED` 이다.
- 반증 조건: TC PR 두 개가 병합된 뒤의 새 run에서도 이 4건이 같은 증상으로 실패한다. 또는 `4c75c382be` 이후 base로 돈 다른 PR run에서 이 4건이 PASS이다.
- 다음 조치: #8844의 TC 마무리(tc-pin, `tc-branch-finalize`) 상태를 확인하고 #4582와 #5283을 병합한다. 그 뒤 PR #9316에 새 `/run` 을 실행한다.

### 2. `cbrd_27594.sh`: CTE temp scan이 serial (develop 공통)

- 관찰: Chronicle 최근 실패가 PR #9384, #9385, #9031, #9293, #8844, #8899, #9375에 있다. `cubrid-tc-health` (캐시 스냅샷): 14일간 서로 다른 29개 PR에서 FAIL 35 / PASS 13, `untriaged_repeated`. `cubrid-tcr` 시그니처 `cbrd27594-cte-temp-scan-serial` 이 이미 있다. `suspected` 링크는 CBRD-28842 (Resolved)이다. TC는 2026-12-21 01:34Z에 추가되었다(private-ex #5895).
- 추론: develop의 `35539beeb5` [CBRD-28842] (CTE pruning)이 CBRD-27594의 worker 수 동작과 충돌할 가능성이 있다(`cubrid-tcr` 노트의 가설). 확인되지 않았다.
- 미확인: 정확한 원인 커밋. 활성 JIRA 이슈 없음. `cubrid-jira-dup` 은 CBRD-27594 (Tested) 자체와 parallel scan 관련 종료 이슈만 찾았다.
- 반증 조건: CBRD-28842 이전 develop에서도 같은 serial 증상이 나온다.
- 다음 조치: 새 버그 후보로 등록을 검토한다(CBRD-27594 / CBRD-28842 담당자 확인).

### 3. `cbrd_28792.sql`: trigger 텍스트 형식 (develop 공통)

- 관찰: `cubrid-tcr` 노트: 2026-12-21 04:30Z 이후 무관한 PR 27개 이상에서 `test_sql` 과 `test_sql_by_cci` 가 실패했다. 시그니처 `cbrd28792-trigger-text-as-written` 이 있다. `suspected` 링크는 CBRD-27357 (Resolved)이다. `cubrid-tcr check` 는 `known_job` (규칙 `sql-by-cci-every-branch-20270108`, 추적 이슈 없음)이다.
- 추론: `5ce3e667c9` [CBRD-27357] (trigger를 쓴 그대로 저장)와 `bb512d1662` [CBRD-28792]의 answer 사이에 의미 충돌이 있다. 확인되지 않았다.
- 미확인: 활성 JIRA 이슈 없음. `cubrid-jira-dup` 상위 후보(CBRD-29177, CBRD-29178, CBRD-25719)는 answer 불일치 자체를 다루지 않는다.
- 반증 조건: CBRD-27357 이전 develop에서 같은 TC가 같은 diff로 실패한다.
- 다음 조치: 새 버그 후보(TC answer 갱신 필요)로 등록을 검토한다.

### 4. `cbrd_28270.sh` S1 step 6: strict flaky

- 관찰: 이 run의 S1 증상(`11 10 10 10` → `10 10 11 10`)은 기존 시그니처 `cbrd28270-s1-busy-sessions-per-worker-changed` 와 같다. `cubrid-tc-health` (캐시 스냅샷): strict flaky, 14일간 FAIL 159 / PASS 1049 (110개 PR), 같은 커밋에서 PASS/FAIL 혼재 19건. CBRD-28580 (Resolved)은 S2만 다룬다.
- 추론: connection worker 재배치의 시간 의존 동작에 따른 간헐 실패이다.
- 미확인: S1을 추적하는 JIRA 이슈 없음(`cubrid-jira-dup` 상위 후보는 CBRD-28580, CBRD-28846, 둘 다 종료).
- 반증 조건: 같은 엔진과 TC 리비전의 재실행에서 S1 step 6이 계속 실패한다.
- 다음 조치: S1 `known` 규칙 추가를 사용자에게 제안한다(아래).

## 기준선 비교

- 고정한 identity: PR #9316 head `5e02337217`, target `develop` tip `3d41155f12` (collect-base 관측 2026-12-21T14:46:23Z), merge base `3d41155f12`.
- `collect-base` exit 4, `verify` exit 3, `baseline=partial_exact`. 검증된 suite: `test_medium`, `test_shell`, `test_sql_by_cci` (run 50087903378 attempt 1). `test_sql` 은 같은 CUBRIDQA-1693 오류(17건 누락)로 `collection_failed` 이다.
- 입력 리비전: 기준선 testcase `fdb2eccda0` (public, `test_sql_by_cci`), `918bf363ba` (private-ex). head와 다르다. 영향받는 디렉터리 트리 비교: `cbrd_27924` (`70117f8428`), `1003` (`0a00ee6640`), `cbrd_26659` (`4832c2067a`)는 같다. `cbrd_20145_1`, `cbrd_28270`, `cbrd_28792` 는 다르다. `cbrd_27594` 는 기준선에 없다.
- tested base: `cubrid-ci collect-commit 6d2f3be658` 은 모든 suite가 `not_observed` 이다(exit 3). 더 가까운 비교는 없다.
- 제한: head 엔진은 merge base 이후의 develop 커밋 30개를 포함한다. 그래서 `additional_on_head` 3건도 PR 변경이 아니라 develop 변경으로 설명될 수 있다(원인 1).

## Testcase 이력

- `cubrid-tcc 0.3.0`. `cubrid-tcc sync-data --run 50816355214 --suite test_shell --revisit-limit 0` 성공(관측 3912, 사용 불가 파일 54).
- 질의: `cubrid-tcc history <case> --suite test_shell --json`. 4건 모두 `SEEN_BEFORE` 이다. 현재 실패는 run 50816355214의 해당 shard, 엔진 `247a4ce04a` 와 일치한다(execution 455534, 455583, 455535, 455572). `testcase_sha` 는 null이다.
- `cbrd_20145_1`, `cbrd_27924`: 직전 색인 9건 모두 PASS이다(2026-12-21 10:06~12:27Z). `cubrid-tc-health` 의 flaky 분류는 이전 기간의 다른 증상(step -1/-3)을 포함한다. 이번 step -4 증상과는 다르다.
- `cbrd_27594`: 직전 색인 9건 모두 FAIL이다.
- `cbrd_28270`: 직전 색인 9건 중 FAIL 2 / PASS 7이다. FAIL 2건은 같은 run 50778478619 (PR #9031)의 중복 항목이다.
- `test_sql_by_cci` 는 `cubrid-tcc` 가 지원하지 않는다(`UNSUPPORTED_SUITE`). 이력은 `cubrid-tcr` 노트로만 확인했다.
- 제한: 13:05Z 이후 색인된 다른 run이 없다. 그래서 CBRD-28051 병합 뒤 다른 PR에서 재현되었는지는 아직 확인하지 못했다.

## Rerun 판단

- `split.meta`: `rerun_short=0`, `held` 표시 없음.
- `/run rerun` 은 적합하지 않다. CBRD-28051 관련 4건은 testcase develop이 바뀌기 전까지 결정적으로 실패한다. `test_sql_by_cci` 3건은 `known_job` 이고 `known` 이 아니다. `test_sql` 증거가 불완전하다.
- 자동 rerun: 하지 않는다.

## cubrid-tcr 기록

- `cubrid-tcr check --ci-attempt` 는 exit 2이다(`summary.json has schema_version 4; this cubrid-tcr reads 2, 3`). 그래서 `--record` 를 실행하지 못했다. 대신 `check --case ... --stack-file` 로 케이스별로 확인했다. shell 4건은 `no_match`, `test_sql_by_cci` 3건은 `known_job` 이다.
- 추가한 기록:
  - `signature add cbrd20145-1-step4-heap-get-maxslotted-reclength` (`cbrd_20145_1`, shell, text `HEAP_GET_MAXSLOTTED_RECLENGTH`).
  - `link --issue CBRD-28051 --relation suspected`: `cbrd_20145_1.sh`, `cbrd_27924.sh` (shell), `1003.sql`, `cbrd_26659_oos_bigone.sql` (sql).
  - 위 4건에 run 50816355214를 참조하는 `note` (TC PR #4582/#5283 미병합 설명).
  - `cubrid-tc-health refresh --wait` 완료(generated_at 2026-12-21T14:53:59Z).
- 제안하는 규칙(사용자 승인 필요, 실행하지 않음):
  - `cbrd_28270.sh` S1 (`cbrd28270-s1-busy-sessions-per-worker-changed`)의 `known` 규칙. JIRA 이슈 등록 후.
  - `cbrd_27594.sh` (`cbrd27594-cte-temp-scan-serial`)와 `cbrd_28792.sql` (`cbrd28792-trigger-text-as-written`)의 `known` 규칙. 각 JIRA 이슈 등록 후.

## 조치 (우선순위)

1. CBRD-28051 TC PR [cubrid-testcases#4582](https://github.com/CUBRID/cubrid-testcases/pull/4582) 와 [cubrid-testcases-private-ex#5283](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/5283) 의 tc-pin 병합 상태를 확인한다.
2. 두 PR 병합 뒤 PR #9316에 새 `/run` 을 실행한다(`/run rerun` 이 아님).
3. `cbrd_27594`, `cbrd_28792` 의 JIRA 이슈 등록을 검토한다. 이 두 건은 PR #9316의 CI 요구사항을 면제하지 않는다.
4. `test_sql` 검증은 CUBRIDQA-1693 수정(cubrid-testtools#793) 이후에 가능하다.

## 증거 파일

- head 관측: `~/.local/share/cubrid-ci-data/github-actions/CUBRID-cubrid/pr-9316/5e023372172ad843ea4a7000163016299db77c26/observations/20261221T144538.134971427Z-2159476-0`
- head suite: `.../pr-9316/5e02337217.../providers/github-actions/runs/50816355214/attempts/1/{test_shell,test_sql_by_cci,test_medium}/summary.json`, `failures/*/message.txt`, `diff.txt`
- 기준선: `~/.local/share/cubrid-ci-data/github-actions/CUBRID-cubrid/commits/3d41155f12ea968a2e2ff547ff21ad1d1be7dd56/providers/github-actions/runs/50087903378/attempts/1/`
- 분석 작업 파일(비보존): `/tmp/ci-9316-req306/` (status, result, verify, base, tcr, tcc, jira-dup JSON)
