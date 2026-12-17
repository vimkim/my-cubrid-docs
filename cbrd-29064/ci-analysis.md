# CBRD-29064 / PR #9316 CI 분석 (head `69c3d16b7d`, run 50010844967)

> **이 스냅샷으로는 회귀 여부나 근본 원인을 결론 내릴 수 없다.** `test_sql` 수집이 testtools 결함(CUBRIDQA-1693)으로 `collection_failed` 가 되어 `report_mode` 가 `warning` 이다. merge-base이자 tested base인 `3d41155f12` 에는 gha-ci 결과가 없다(`baseline=unavailable`). 아래 실패 목록은 검증된 `test_shell`, `test_sql_by_cci` summary에서 읽었다. 이 목록은 회귀 판정이 아니고 참고용 관찰이다.

## 요약

- 대상: [CUBRID/cubrid#9316](https://github.com/CUBRID/cubrid/pull/9316) `[CBRD-29064] Keep the histogram when MODIFY leaves values unchanged`. head `69c3d16b7dbb36dc090ec607c7fffbe204ecd265`, run [50010844967](https://github.com/CUBRID/cubrid/actions/runs/50010844967) attempt 1. cubrid-ci-watch 요청 284.
- 빨간 suite: `test_shell` (실패 2), `test_sql_by_cci` (실패 57). `test_medium` 은 975/975 통과했다. `test_sql` 은 CI에서 SUCCESS이지만 수집 검증에 실패했다.
- 관찰: 59건 모두 이 PR과 관계없는 기존 실패의 증상과 맞는다.
  - `apis_1125.sh` 케이스 19 (`_19_trailing_dot_host_name`): `localhost.` 로 접속할 때 `ERROR -21013` 이 난다. 2026-12-15~16의 다른 PR과 develop dispatch run 10건에서 같은 하위 케이스가 실패했다. [CBRD-28420](https://jira.cubrid.org/browse/CBRD-28420) (Open)이 추적한다.
  - `cbrd_27923.sh` 판정 2: CDC DDL의 `t17` DOUBLE DEFAULT 값이 answer와 다르다. Chronicle에서 114개 PR에 걸쳐 FAIL 184 / PASS 5이다. CBRD-27923과 `suspected` 로 연결되어 있다. TC 수정 PR private-ex #5871은 아직 Draft/OPEN이다.
  - `test_sql_by_cci` 57건: 무관한 PR #9311 run 50005029645 (base `a121b471cc`)와 실패 목록이 같다. 57건 모두 diff가 바이트 단위로 같다. `cubrid-tcr` 규칙 `sql-by-cci-every-branch-20270108` (`known_job`)이 적용된다.
- 이 PR은 `src/query/execute_schema.c` 한 파일만 바꾼다(ALTER MODIFY/CHANGE 시 histogram drop 조건). JDBC SSL 호스트 처리, CDC DDL 문자열, CCI 문자셋 변환과는 관계가 없어 보인다. 이것은 추론이다. 위 비교는 정확한 merge-base 비교가 아니다.
- 다음 조치: private-ex #5871 병합 뒤 새 `/run` 을 실행한다. 또는 리뷰 통과 뒤 force-merge 경로를 검토한다. `/run rerun` 으로는 `test_shell` 을 green으로 만들 수 없다(아래 "Rerun 판단").

## CI 스냅샷

| Suite | CI 상태 | 수집 상태 | summary | 계획/실행 | 통과 | 실패 | 오류 | skip |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| `test_medium` | SUCCESS | completed | validated | 975/975 | 975 | 0 | 0 | 0 |
| `test_sql` | SUCCESS | `collection_failed` | absent | – | – | – | – | – |
| `test_shell` | FAILURE | completed | validated | 3950/3920 | 3918 | 2 | 0 | 30 |
| `test_sql_by_cci` | FAILURE | completed | validated | 18238/18238 | 18181 | 57 | 0 | 0 |

모든 suite는 run 50010844967 attempt 1이다. PR head에 `gha-ci: test_sql_by_cci` status가 있어서 `test_sql_by_cci` 를 포함했다.

## 증거 범위

- 수집기: `cubrid-ci 0.2.0 (0ccbb00bee57, release)`. head 수집 시작 2026-12-17T10:08:52Z. exit 4 (`test_sql` integrity 오류). `verify` exit 3: `identity=established`, `observation=incomplete`, `manifest=validated`, `requested_summaries=partial`. `report_mode.py` 결과: `{"mode":"warning","regression_conclusions_allowed":false,"comparison_scope":"none"}`.
- 관측 디렉터리: `~/.local/share/cubrid-ci-data/github-actions/CUBRID-cubrid/pr-9316/69c3d16b7dbb36dc090ec607c7fffbe204ecd265/observations/20261217T100854.835177131Z-3477472-0`
- 테스트된 엔진: merge `36d12db7c5` = head `69c3d16b7d` + develop `3d41155f12`.
- testcase 리비전:
  - `cubrid-testcases` (`tc/pr-9316`): merge `978068b7b3` = head `ca2feecf49` + base `fdb2eccda0`.
  - `cubrid-testcases-private-ex` (`tc/pr-9316`): merge `abb8b0a814` = head `39b577a1f2` + base `918bf363ba`. merge commit은 로컬에 없다. `apis_1125` 케이스 19 answer의 blob은 head와 base에서 같다(`9d5321a5b8`). 그래서 이 파일은 정확한 소스로 본다.
  - testtools `01c8d8f613` (develop).
- `test_sql` 진단: `result identity mismatch: shard 01 JUnit omits 17 testcases that summary_info reports (summary_info 3560/0/0, JUnit 3543/0/0)`. 빠진 17건은 모두 `sql/_05_plcsql/_01_testspec/_05_bug_fix/` 아래(cbrd-27500, 27556, 27584, 27633, 27634, 27927)에 있다. 이것은 [CUBRIDQA-1693](https://jira.cubrid.org/browse/CUBRIDQA-1693) 증상이다. 수정 PR [cubrid-testtools#793](https://github.com/CUBRID/cubrid-testtools/pull/793)은 아직 OPEN이다. PR #9311, #9275에서도 같은 17건으로 같은 오류가 났다.
- `summary_info` 기준으로 `test_sql` 실패는 0건이다. 이 수치는 검증되지 않았다.

## 실패 목록 (검증된 suite만)

| Suite | Testcase | 결과 | 관찰된 증상 | 기준선 분류 | 범주 | PR 관계 | 신뢰도 |
| --- | --- | --- | --- | --- | --- | --- | --- |
| `test_shell` | `shell/_06_issues/_26_2h/apis_1125/cases/apis_1125.sh` (shard 43) | failure | `_19_trailing_dot_host_name-19 : NOK`; `jdbc:cubrid:localhost.:<port>` 접속 2건이 `ERROR -21013 Cannot connect to a broker[CAS INFO-localhost.:<port>,0,0]`, answer는 `OK` | `uncomparable` | 간헐 환경/TC 실패 (CBRD-28420) | `unlikely` | 높음 |
| `test_shell` | `shell/_06_issues/_26_2h/cbrd_27923/cases/cbrd_27923.sh` (shard 02) | failure | `cbrd_27923-2 : NOK`; `T15 DDL ... CREATE TABLE [dba].[t17] ([d] DOUBLE DEFA` 행 차이 | `uncomparable` | 낡은 answer (CBRD-27923, private-ex #5871) | `unlikely` | 높음 |
| `test_sql_by_cci` | 57건 (shard 03: 2, 06: 54, 08: 1) | failure | CCI 출력의 EUC-KR/BINARY 문자열 차이 | `uncomparable` | develop 공통 CCI 실패 (`known_job`) | `unlikely` | 높음 |

합계: head 실패 59 = `uncomparable` 59. `also_observed_on_base` 0, `additional_on_head` 0, `base_only` 0. 검증된 기준선이 없어서 모두 `uncomparable` 이다.

## 원인 분석

### 1. `apis_1125.sh` 케이스 19: `localhost.` 접속 실패 (CBRD-28420)

- 관찰: 케이스 1~18, 20~45는 OK이다. 케이스 19만 `localhost.` (끝에 점이 있는 호스트명)로 broker에 접속하지 못한다. Chronicle 검색에서 2026-12-12 이후 FAIL 26 / PASS 503이다. 2026-12-15~16의 실패 10건(execution 414954, 414455, 414596, 410771, 409252, 408430, 404872, 402022, 400788, 395196)의 보존 XML을 읽었다. 10건 모두 `_19_trailing_dot_host_name-19 : NOK` 만 실패했다. 이 중 3건(run 49832014600, 49831959473, 49831947638)은 PR 없는 develop `workflow_dispatch` run이다. execution 414954에도 같은 `ERROR -21013 ... CAS INFO-localhost.:<port>,0,0` 문자열이 있다. `cubrid-jira-dup` 이 1순위로 [CBRD-28420](https://jira.cubrid.org/browse/CBRD-28420) "apis_1125 TC 의 케이스 19 가 runner 에 따라 localhost. 로 브로커에 접속하지 못하고 실패한다" (Open)를 찾았다.
- 추론: runner의 이름 해석이 `localhost.` 를 처리하지 못하는 환경 의존 실패이다. 이 PR의 histogram 변경과는 관계가 없다.
- 미확인: 이 runner(`cubrid-arc-586zc-runner-9lcbd`)의 `/etc/hosts` 와 resolver 설정.
- 반증 조건: 같은 engine과 testcase 리비전으로 다시 실행했을 때 케이스 19가 계속 실패하고, develop의 다른 run은 계속 통과한다.
- 다음 조치: CBRD-28420 담당자의 수정을 기다린다. `cubrid-tcr` 에 시그니처와 `tracks` 링크를 추가했다(아래). `known` 규칙 추가를 제안한다.

### 2. `cbrd_27923.sh` 판정 2: DOUBLE DEFAULT 값 answer 불일치

- 관찰: 판정 1, 3, 4, 5는 OK이다. 판정 2만 `t17` 의 `DOUBLE DEFAULT` 행이 answer와 다르다. Chronicle에서 FAIL 184 / PASS 5, PR 114개이다. 오늘 PR #9314 run 50012365955 (execution 424233)에서도 같은 `cbrd_27923-2 : NOK` 와 `DOUBLE DEFA` 행 차이가 있다. `cubrid-tcr` 에 시그니처 `cbrd-27923-2-double-default` 와 CBRD-27923 `suspected` 링크가 이미 있다. answer를 고치는 TC PR [cubrid-testcases-private-ex#5871](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/5871)은 Draft/OPEN이다.
- 추론: CBRD-28060 뒤로 바뀐 DOUBLE 기본값 출력에 answer가 맞지 않는다. 이 PR과 무관하다.
- 반증 조건: #5871이 병합된 testcase로 실행해도 이 PR head에서만 판정 2가 실패한다.
- 다음 조치: #5871 병합 뒤 새 `/run`.

### 3. `test_sql_by_cci` 57건

- 관찰: 실패 경로 57개가 PR #9311 run 50005029645 (`tested.engine` `9f76ba4c27`, base `a121b471cc`)와 같다. 57건의 `diff.txt` 가 모두 바이트 단위로 같다. `cubrid-tcr check --job "gha-ci: test_sql_by_cci"` 결과는 `known_job` (규칙 `sql-by-cci-every-branch-20270108`)이다.
- 추론: develop 공통 CCI 출력 실패이다. 이 PR과 무관하다.
- 반증 조건: 같은 날 다른 develop 기반 run에서 이 57건 중 일부가 통과한다.
- 다음 조치: 없음 (optional suite, 별도 추적).

## 기준선 비교

- `collect-base` (exit 3): target `develop` tip `3d41155f12ea968a2e2ff547ff21ad1d1be7dd56` = merge base `3d41155f12`. 관측 시각 2026-12-17T10:09:37Z. 4개 suite 모두 `not_observed`. `verify` 결과 `baseline=unavailable`.
- tested base(`tested.engine.merge.base`)도 `3d41155f12` 이다. `collect-commit` (exit 3)도 4개 suite 모두 `not_observed` 이다.
- 그래서 정확한 merge-base 비교는 할 수 없다. 위 "무관" 판단은 Chronicle 이력과 다른 PR의 같은 증상에 근거한 추론이다.

## Testcase 이력 (Chronicle)

- `cubrid-tcc 0.3.0`. `sync-data --run 50010844967 --suite test_shell --revisit-limit 0` 성공.
- `apis_1125.sh` (`history --suite test_shell`): `SEEN_BEFORE`. 현재 실패는 occurrence 424332 (run 50010844967, shard 43, engine `36d12db7c5`, testcase_sha 미기록). 전체 FAIL 333 / PASS 2403, 실패 PR 147개. 증상 비교는 위 원인 1 참고. `cubrid-tcr` 가 `sync_hint` (`--since 2026-12-11T06:35:27Z --until 2026-12-17T09:52:18Z --suite shell`)를 냈다. 이 구간은 동기화하지 않았다.
- `cbrd_27923.sh`: `SEEN_BEFORE`. 현재 실패는 occurrence 424291 (run 50010844967, shard 02). 진단: `provenance_unresolved` (tc_sha 없음), `runner_error`.
- `test_sql_by_cci`: Chronicle이 이 suite를 수집하지 않는다(`UNSUPPORTED_SUITE`). 이력 없음.
- `cubrid-tc-health pr 9316 --no-fallback` (캐시 스냅샷, 2026-12-17T10:15:23Z, 정확한 merge-base 비교가 아님): `all_pr_unrelated=true`, `force_merge_eligible=true`, `flaky=2`, 권장 `FORCE_MERGE`.

## Rerun 판단

- `split.meta`: 모든 suite `rerun_short=0`. held 표시 없음.
- `cbrd_27923-2` 는 #5871 병합 전까지 매번 실패한다. `/run rerun` 은 원래 run의 testcase commit을 그대로 쓴다. 그래서 rerun으로 `test_shell` 을 green으로 만들 수 없다.
- `apis_1125` 케이스 19는 간헐 실패이지만 `known` 규칙이 없다. `test_sql_by_cci` 는 `known_job` 일 뿐 `known` 이 아니다.
- 결론: 자동 rerun 하지 않는다.

## cubrid-tcr 기록

- `signature add shell/_06_issues/_26_2h/apis_1125/cases/apis_1125.sh --suite shell --id apis-1125-19-trailing-dot-host --text "_19_trailing_dot_host_name-19 : NOK"`
- `link ... apis_1125.sh --suite shell --issue CBRD-28420 --relation tracks --signature apis-1125-19-trailing-dot-host`
- `note ... apis_1125.sh --suite shell` (이 run의 증상과 Chronicle 관측 요약)
- `cubrid-tc-health refresh --wait` 완료.
- 제한: `cubrid-tcr 0.2.1` 의 `check --ci-attempt` 는 summary schema v4를 읽지 못해 exit 2로 끝났다. 그래서 testcase별로 `check --case ... --stack-file` 을 실행했다(두 건 모두 `no_match`). `--record` 로 occurrence에 시그니처를 붙이지 못했다.
- 제안 (승인하지 않음): `apis_1125.sh` 케이스 19에 대해 CBRD-28420을 근거로 `cubrid-tcr rule add` (`known`). 이 규칙은 사용자 승인이 있어야 추가한다.

## 우선 조치

1. private-ex #5871 (CBRD-27923 answer 수정) 병합 뒤 새 `/run` 을 실행한다. 또는 리뷰 승인 뒤 force-merge 경로를 검토한다.
2. `apis_1125` 케이스 19용 `known` 규칙(CBRD-28420)을 승인할지 결정한다.
3. CUBRIDQA-1693 수정(cubrid-testtools#793)이 병합되면 `test_sql` 을 다시 검증한다.
4. `cubrid-tcr` 가 summary schema v4를 읽도록 갱신한다.

## 증거 파일

- head 결과/검증: `~/.local/state/cubrid-ci-analyze-pr9316-req284/{status,result,verify,assessment}.json`
- 기준선: `~/.local/state/cubrid-ci-analyze-pr9316-req284/{base-result,base-verify,tested-base-result}.json`
- 실패 메시지 (sha256):
  - `test_shell/failures/shell_06_issues_26_2h_apis_1125_cases_apis_1125_sh-6770e4b84e/message.txt` `c5125fc5eb8a8e3f…`
  - `test_shell/failures/shell_06_issues_26_2h_cbrd_27923_cases_cbrd_27923_sh-61d9e71c71/message.txt` `4f044e6e8375dd60…`
- `cubrid-tcr`/`cubrid-tcc`/`cubrid-jira-dup`/`cubrid-tc-health` 출력: 같은 state 디렉터리의 `tcr-*.json`, `tcc-*.json`, `jdup-*.json`, `tch-pr.json`
