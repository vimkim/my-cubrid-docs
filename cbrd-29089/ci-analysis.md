# CBRD-29089 / PR #9389 CI 분석 (head `350792c7a5`, run 50913800561)

> **이 스냅샷으로는 회귀 여부나 근본 원인을 결론 내릴 수 없다.** `test_sql` 수집이 testtools 결함(CUBRIDQA-1693)으로 `collection_failed` 가 되었고, merge base에는 CI run이 없다. `report_mode` 는 `warning` 이다. 아래 실패 목록은 검증된 `test_shell`, `test_sql_by_cci` summary에서 읽었다. 원인 설명은 모두 가설이다.

## 요약

- 대상: [CUBRID/cubrid#9389](https://github.com/CUBRID/cubrid/pull/9389) `[CBRD-29089] Set an error when an OOS stub is malformed`. head `350792c7a5a9e300655aa2f8524a577701f9f8f0`, run [50913800561](https://github.com/CUBRID/cubrid/actions/runs/50913800561) attempt 1, cubrid-ci-watch 요청 311.
- 검증된 실패는 8건이다(`test_shell` 5, `test_sql_by_cci` 3). 8건 모두 다른 PR이나 develop 커밋 run에서 같은 증상이 관찰되었다. PR과의 관계는 모두 `unlikely` 로 본다.
- 4건은 CBRD-28051 엔진 PR만 병합되고 그 TC PR 두 개가 아직 OPEN인 상태와 맞는다.
- **따로 볼 것:** `cbrd_28971.sh` 는 kill 뒤 재시작에서 서버가 core를 남기고 중단된다. 등록된 이슈를 찾지 못했다. 무관한 PR #9388에서도 같은 스택이 나왔다.
- 다음 조치: CBRD-28051 TC PR이 병합된 뒤 새 `/run` 을 실행한다. 지금 재실행해도 같은 실패가 남는다.

## CI 스냅샷

| Suite | CI 상태 | 수집 상태 | summary | 계획/실행 | 통과 | 실패 | 오류 | skip |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| `test_medium` | SUCCESS | completed | validated | 975/975 | 975 | 0 | 0 | 0 |
| `test_sql` | FAILURE | `collection_failed` | absent | – | – | – | – | – |
| `test_shell` | FAILURE | completed | validated | 3996/3966 | 3961 | 4 | 1 | 30 |
| `test_sql_by_cci` | FAILURE | completed | validated | 18281/18281 | 18278 | 3 | 0 | 0 |

PR head에 `gha-ci: test_sql_by_cci` status가 있어서 이 suite를 포함했다.

## 증거 범위와 한계

- 수집기 `cubrid-ci 0.2.0 (0ccbb00bee57, release)`. head 수집은 2026-12-21T23:12:45Z에 시작했다. `collect` exit 4, `verify` exit 3: `identity=established`, `observation=incomplete`, `manifest=validated`, `requested_summaries=partial`.
- acquisition ledger: 요청한 shard 71개(`test_medium` 1, `test_shell` 50, `test_sql` 10, `test_sql_by_cci` 10)가 모두 `retained` 이다. `failed` 와 `not_attempted` 는 없다. binary budget은 536870912 bytes 중 0 bytes를 썼다.
- `test_sql` 진단: `result identity mismatch: shard 01 JUnit omits 18 testcases that summary_info reports (summary_info 3561/0/0, JUnit 3543/0/0)`. 빠진 18건은 모두 `sql/_05_plcsql/_01_testspec/_05_bug_fix/` 아래에 있다. [CUBRIDQA-1693](https://jira.cubrid.org/browse/CUBRIDQA-1693) 증상이며, 수정 PR [cubrid-testtools#793](https://github.com/CUBRID/cubrid-testtools/pull/793) 은 OPEN이다.
- 검증되지 않은 관찰: `test_sql` raw 결과의 `failed.list` 는 `1003.sql` (00), `cbrd_28792.sql` (03), `cbrd_26659_oos_bigone.sql` (09)이다. `test_sql_by_cci` 의 3건과 같다. suite 판정으로 쓰지 않는다.
- 테스트된 엔진: merge `516230e2af` = head `350792c7a5` + develop `d9306a74fe`.
- testcase: `cubrid-testcases` merge `8bc159b68c` = `794e496d22` + `5fe011dd1b`, `cubrid-testcases-private-ex` merge `26258d53c3` = `8fa3dc02fc` + `92a4bfb0d2`. merge commit은 로컬에 없다. 실패한 8건의 case와 answer(shell은 디렉터리 트리)는 두 부모에서 blob이 같아서 정확한 소스로 본다. testtools는 `01c8d8f613` 이다.

## 실패 목록 (검증된 suite)

기준선 분류는 8건 모두 `uncomparable` 이다(기준선 없음).

| Suite | Testcase (shard) | 결과 | 관찰된 증상 | 묶음 | PR 관계 | 신뢰도 |
| --- | --- | --- | --- | --- | --- | --- |
| `test_shell` | `shell/_40_guava/cbrd_28971/cases/cbrd_28971.sh` (04) | error | 재시작 중 `-97 unable to find log page 31 in log archives`, `-644`, core dump | 1 | `unlikely` | 높음 |
| `test_shell` | `shell/_06_issues/_26_2h/cbrd_27924/cases/cbrd_27924.sh` (22) | failure | setup에서 레코드 18072 bytes가 최대 16236 bytes를 넘는다는 오류 | 2 | `unlikely` | 높음 |
| `test_shell` | `shell/_06_issues/_17_1h/cbrd_20145_1/cases/cbrd_20145_1.sh` (25) | failure | step 4 histogram에 `HEAP_GET_MAXSLOTTED_RECLENGTH` 행이 더 있다 | 2 | `unlikely` | 높음 |
| `test_sql_by_cci` | `sql/_01_object/_01_type/_002_bit_varbit/cases/1003.sql` (00) | failure | `bit(1073741823)` CREATE CLASS가 `-1454`, answer는 `0` | 2 | `unlikely` | 높음 |
| `test_sql_by_cci` | `sql/_36_guava/cbrd_26659/cases/cbrd_26659_oos_bigone.sql` (09) | failure | `bit(140000)` CREATE TABLE이 `-1454`, answer는 `0` | 2 | `unlikely` | 높음 |
| `test_shell` | `shell/_06_issues/_26_2h/cbrd_27594/cases/cbrd_27594.sh` (34) | failure | `temp scan: serial`, answer는 `N workers` | 3 | `unlikely` | 높음 |
| `test_sql_by_cci` | `sql/_13_issues/_26_2h/cases/cbrd_28792.sql` (03) | failure | `_db_trigger` 텍스트가 쓴 그대로이다. answer는 파서 출력 형식이다 | 4 | `unlikely` | 높음 |
| `test_shell` | `shell/_35_cherry/issue_21654_server_side_loaddb/with_dml_2/cases/with_dml_2.sh` (39) | failure | scenario 2의 첫 `DELETE` 가 중단되지 않고 성공한다 | 5 | `unlikely` | 중간 |

이 PR의 엔진 변경은 손상된 OOS stub을 만났을 때의 오류 설정(`heap_file.c`)과, standalone loaddb가 무시한 insert의 오류 보존(`locator_sr.c`)이다. 8건의 메시지와 스택에 `-1396` (`ER_HEAP_OOS_BAD_INLINE_HEADER`)이나 이 두 경로는 나오지 않는다.

## 묶음별 관찰과 가설

### 1. `cbrd_28971.sh`: 재시작 중 서버 중단 (새 버그 후보)

- 관찰: TC는 디버그 전용 파라미터 `first_log_pageid=2147483648` 로 DB를 만들고 서버를 kill한 뒤 재시작한다. 로그 복구는 끝났고(`append_lsa = 2147483854|9136`), 그 뒤 `vacuum_boot` 가 로그 페이지 **31** 을 찾다가 중단되었다. 스택은 `vacuum_boot` → `vacuum_data_load_and_recover` → `vacuum_recover_lost_block_data` 이다.
- 관찰: PR [#9388](https://github.com/CUBRID/cubrid/pull/9388) 의 run [50825371649](https://github.com/CUBRID/cubrid/actions/runs/50825371649) 도 페이지 31과 스택이 같다. 그 PR은 `query_executor.c` 만 바꾼다. 완료 시각이 있는 색인 기록은 PASS 72, ERROR 2이다.
- 가설(코드 읽기만 함, 재현 안 함): `vacuum_collect_dropped_files_in_log` 는 `last_blockid + 1` 블록의 첫 페이지부터 읽는다. `last_blockid` 가 0이고 블록이 31페이지이면 그 페이지는 31이다. 이 DB의 로그는 2147483648에서 시작하므로 페이지 31은 없다. 이 함수는 `fe7078d4ff` (CBRD-27966, #8534)에서 추가되었다.
- 미확인: 왜 간헐적인지, 그리고 첫 로그 페이지가 0인 일반 DB에서도 생길 수 있는지 모른다.
- 반증 조건: 실패 시점의 `last_blockid` 가 0이 아니다. 또는 이 함수가 아닌 다른 호출이 페이지 31을 요청했다.
- 중복 확인: `cubrid-jira-dup` 과 JQL로 찾은 가장 가까운 이슈는 CBRD-28504 (Resolved)이다. 같은 함수에서 중단되지만 로그 끝 **뒤** 의 페이지를 읽는 `-81` 오류라서 증상이 다르다.
- 다음 조치: 이슈 등록을 검토한다. `vacuum_er_log` 를 켜고 TC를 반복 실행해 `last_blockid` 를 확인한다.

### 2. CBRD-28051 TC PR 미병합 (4건)

- 관찰: `4c75c382be` ([#8844](https://github.com/CUBRID/cubrid/pull/8844))가 `-1454` 오류와 `HEAP_GET_MAXSLOTTED_RECLENGTH` 요청을 넣었다. tested base에 들어 있다. TC PR [cubrid-testcases#4582](https://github.com/CUBRID/cubrid-testcases/pull/4582) 와 [cubrid-testcases-private-ex#5283](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/5283) 은 OPEN, APPROVED, `BLOCKED` 이다. 두 PR이 이 4개 TC를 고친다.
- 관찰: Chronicle의 develop 커밋 run에서 4건 모두 `c08b5545ed` 는 PASS, `78e797d381` (`4c75c382be` 바로 다음 커밋)과 `6d2f3be658` 은 FAIL이다.
- 가설: 엔진 변경에 맞는 TC가 아직 없어서 생기는 실패이다.
- 반증 조건: 두 TC PR 병합 뒤의 새 run에서도 같은 증상이 나온다.
- 다음 조치: 두 TC PR의 병합이 막힌 이유를 확인한다.

### 3. `cbrd_27594.sh`: CTE temp scan이 serial (새 버그 후보)

- 관찰: develop 커밋 run에서 `a7810e0221` 은 PASS, 바로 다음 커밋 `35539beeb5` ([#9218](https://github.com/CUBRID/cubrid/pull/9218), CBRD-28842)부터 색인된 모든 run이 FAIL이다.
- 가설: CBRD-28842의 CTE 변경이 병렬 temp scan 선택에 영향을 주었다. CBRD-28842는 Resolved이고, 이 증상을 다루는 활성 이슈는 찾지 못했다.
- 반증 조건: 같은 TC로 `a7810e0221` 을 반복 실행했을 때 serial이 나온다.
- 다음 조치: CBRD-28842 담당자에게 확인하고 이슈 등록을 검토한다.

### 4. `cbrd_28792.sql`: trigger 텍스트 형식 (새 버그 후보)

- 관찰: 색인된 develop 커밋 run 11개가 모두 FAIL이다. `cubrid-tc-health` 캐시 스냅샷은 14일간 39개 PR에서 60회 실패로 집계한다.
- 가설: CBRD-27357 (trigger를 쓴 그대로 저장)과 CBRD-28792의 answer가 충돌한다. 사실이면 TC answer 문제이다.
- 반증 조건: CBRD-27357 이전 엔진에서 같은 diff가 나온다.
- 중복 확인: 활성 후보 CBRD-29177, CBRD-29174, CBRD-29178은 trigger 관련이지만 이 answer 불일치를 다룬다는 근거는 없다.
- 다음 조치: answer 갱신을 담당할 이슈 등록을 검토한다.

### 5. `with_dml_2.sh`: 알려진 flaky

- 관찰: 증상이 [CBRD-29081](https://jira.cubrid.org/browse/CBRD-29081) (Analysis)의 설명과 같다. 이 이슈는 같은 엔진과 같은 TC에서 통과와 실패가 섞인 기록을 담고 있다. 이전 실패 4건(#9294, #9361, #9341, #9360)의 diff도 같다. 이번 실행 시간은 18.2초로, 이슈에 적힌 실패(약 22초)보다도 짧다.
- 가설: loaddb가 DML보다 먼저 끝났다. 엔진 결함을 가리키는 근거는 없다.
- 반증 조건: loaddb가 진행 중이었는데도 `DELETE` 가 성공한 기록이 나온다.
- 다음 조치: CBRD-29081에서 추적한다.

## 기준선

- PR head `350792c7a5`, target `develop` tip `d9306a74fe`, merge base `d9306a74fe` (2026-12-21T23:13:09Z 관측). tested base도 같은 커밋이다.
- `collect-base` exit 3. 네 suite 모두 `not_observed`, `baseline=unavailable`. exact-commit status와 check run만 찾았으므로 run이 전혀 없었다는 증명은 아니다.
- 위의 develop 커밋 run은 Chronicle 이력이다. 정확한 기준선을 대신하지 않는다.

## Testcase 이력

- `cubrid-tcc 0.3.0`. run 50913800561의 `test_sql` 과 `test_shell` 을 동기화한 뒤 8건을 `history` 로 조회했다. 모두 `SEEN_BEFORE` 이다.
- 이번 run의 execution: `cbrd_28971` 457666, `cbrd_27924` 457684, `cbrd_20145_1` 457687, `cbrd_27594` 457696, `with_dml_2` 457701.
- 비교한 이전 증거: 456492 (`cbrd_28971`), 457114 (`cbrd_27924`), 457104 (`cbrd_20145_1`), 457034 (`cbrd_27594`), 452209, 451174, 449476, 442866 (`with_dml_2`).
- 한계: `test_sql_by_cci` 는 Chronicle이 수집하지 않는다. 이 suite 3건의 이력은 같은 TC의 `test_sql` 기록이며 별개의 실행이다. Chronicle은 SQL 실패 본문을 보존하지 않아서 이 이력으로는 FAIL 여부만 확인했다. 증상은 PR #9316 run 50816355214의 `test_sql_by_cci` 증거와 비교했고, 3건 모두 `diff.txt` 가 바이트 단위로 같다. 최근 기록 대부분은 `testcase_sha` 가 없다.

## Rerun 판단

자동 rerun은 하지 않는다. `split.meta` 는 `rerun_short=0` 이고 `held` 표시가 없다. 그러나 `/run rerun` 은 source run의 base를 유지하고, 묶음 2의 TC PR이 아직 병합되지 않았다. `cubrid-tcr` 의 `known` 규칙에 맞는 실패도 없다(shell 5건 `no_match`, `test_sql_by_cci` 3건 `known_job`).

## cubrid-tcr 기록

- `check --ci-attempt` 는 summary schema v4를 읽지 못해 실패했다(`this cubrid-tcr reads 2, 3`). `--record` 대신 `check --case --stack-file` 로 8건을 확인했다.
- 추가한 signature: `cbrd28971-restart-log-page-31-not-in-archives`, `cbrd27924-setup-record-too-big-18072`, `with-dml-2-step5-delete-not-aborted`, `1003-create-class-error-1454`, `cbrd26659-bigone-create-error-1454`.
- 추가한 link: `cbrd_28971.sh` → CBRD-27966 (`suspected`).
- 추가한 note: `cbrd_28971.sh` (같은 증상과 코드 가설), `cbrd_27594.sh` (첫 실패 커밋 `35539beeb5`).
- 제안하는 규칙(승인 필요, 실행하지 않음): `with-dml-2-step5-delete-not-aborted` 를 CBRD-29081로 추적하는 `known` 규칙. 묶음 1, 3, 4는 이슈 등록 뒤에 검토한다.

## 조치 (우선순위)

1. TC PR #4582와 #5283의 병합이 막힌 이유를 확인한다. 병합된 뒤 PR #9389에 새 `/run` 을 실행한다.
2. `cbrd_28971` 재시작 중단의 이슈 등록을 검토한다. 서버 core이므로 후보 중 가장 먼저 본다.
3. `cbrd_27594` 와 `cbrd_28792` 의 이슈 등록을 검토한다.
4. `test_sql` 검증은 cubrid-testtools#793 반영 뒤에 가능하다.

기존 실패라는 사실이 PR의 CI 요구사항을 면제하지는 않는다.

## 증거 파일

- head: `~/.local/share/cubrid-ci-data/github-actions/CUBRID-cubrid/pr-9389/350792c7a5a9e300655aa2f8524a577701f9f8f0/`, 관측 `observations/20261221T231245.856732406Z-200793-0`
- suite: 위 경로의 `providers/github-actions/runs/50913800561/attempts/1/{test_medium,test_shell,test_sql,test_sql_by_cci}/`
- 기준선 시도: `~/.local/share/cubrid-ci-data/github-actions/CUBRID-cubrid/commits/d9306a74fe69b936509a2da33bcdcf294528a204/observations/20261221T231506.621928157Z-204589-0`
