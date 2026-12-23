# CBRD-28818 / PR #9436 CI 분석 (head `ef224cfd4d`, run 51331244530)

> **2026-12-24 정정:** 처음 판에는 "#8688 이후 색인된 14개 run에서 모두 실패"라고 적었다. 색인에 빠진 run이 있어 틀린 수치였다. CI 결과 XML을 직접 세어(2026-12-23 23:04 KST 기준) #8688 포함은 실패 28 / 통과 2, 미포함은 실패 0 / 통과 17로 고쳤다. 이에 따라 원인 추론의 신뢰도, rerun 판단의 근거, 조치 2도 고쳤다.

## 요약

- 대상: [CUBRID/cubrid#9436](https://github.com/CUBRID/cubrid/pull/9436) `[CBRD-28818] Fix release build failures with GCC 8, 11 and 14`. head `ef224cfd4d000e4903954e3d964cb20b8bd664c1`, run [51331244530](https://github.com/CUBRID/cubrid/actions/runs/51331244530) attempt 1, cubrid-ci-watch 요청 365. 분석일 2026-12-23 (Asia/Seoul).
- 빨간 suite는 `test_shell` 하나, 실패는 `_06_partition_extend.sh` 1건이다. `SHOW HEAP CAPACITY` 의 `Avg_rec_len` 한 줄만 다르다(결과 23, 답지 24).
- **이 PR과의 관계는 `unlikely` (신뢰도 높음)이다.** 같은 TC가 develop `d3d26599d0` ([#8688](https://github.com/CUBRID/cubrid/pull/8688), [CBRD-26787](https://jira.cubrid.org/browse/CBRD-26787))을 포함한 엔진에서는 30개 run 중 28개에서 실패했고(통과 2), 포함하지 않은 엔진의 17개 run에서는 모두 통과했다(2026-12-23 23:04 KST 기준). 실패 28건은 PR 26개에서 나왔다. 이 PR도 #8688 이전 base에서는 통과했다.
- 이 TC의 취약점은 [CUBRIDQA-1821](https://jira.cubrid.org/browse/CUBRIDQA-1821)(Open)이 이미 추적한다. 새 버그 후보는 없다.
- **자동 rerun은 권하지 않는다.** #8688 이후에는 대부분 실패하므로 다시 돌려도 실패할 가능성이 높다. 다만 항상 실패하지는 않는다. #8688을 포함한 rerun 3건 중 1건은 통과했다.
- 한계: merge base와 tested base에는 수집할 수 있는 CI run이 없다. 정확한 커밋의 기준선 비교는 하지 못했고, 위 판단은 다른 run의 이력에 근거한다.

## CI 스냅샷

| Suite | CI 상태 | summary | 계획/실행 | 통과 | 실패 | 오류 | skip |
| --- | --- | --- | --- | --- | --- | --- | --- |
| `test_medium` | SUCCESS | validated | 975/975 | 975 | 0 | 0 | 0 |
| `test_sql` | SUCCESS | validated | 18313/18313 | 18313 | 0 | 0 | 0 |
| `test_shell` | FAILURE | validated | 4027/3997 | 3996 | 1 | 0 | 30 |
| `test_sql_by_cci` | SUCCESS | validated | 18313/18313 | 18313 | 0 | 0 | 0 |

debug와 release 빌드는 SUCCESS이다. PR head에 `gha-ci: test_sql_by_cci` status가 있어 이 suite를 포함했다.

## 증거 범위

- 수집기 `cubrid-ci 0.2.0 (86a083ee9cb2, release)`. `collect` exit 0, `verify` exit 0. 수집 완료 시각 2026-12-23T13:45:24Z. binary budget 536870912 bytes 중 0 bytes를 썼다.
- `report_mode` 는 `full` 이다. 기준선이 없어 `comparison_scope=none`, `regression_conclusions_allowed=false` 이다.
- 테스트된 엔진: merge `9e9a1ed2f7` = head `ef224cfd4d` + develop `e72c343e67`. `test_shell` 은 debug 빌드이다.
- testcase: `cubrid-testcases-private-ex` merge `4838c9a0ee` = `74d14ced09` + `aaf59384fc`, `cubrid-testcases` merge `e7cae23972` = `67869cdb46` + `3381560207`. merge 커밋 `4838c9a0ee` 는 로컬에 없지만, 실패한 TC의 세 파일(`.sh`, `answer`, `partition_extend.sql`)은 두 부모에서 blob이 같으므로 정확한 소스로 본다. testtools는 `df75ed59d0` 이다.

## 실패 목록

| Suite | Testcase (shard) | 결과 | 관찰된 증상 | 기준선 분류 | `cubrid-tcr` | PR 관계 | 신뢰도 |
| --- | --- | --- | --- | --- | --- | --- | --- |
| `test_shell` | `shell/_32_features_930/issue_12506_show_heap_header/_06_partition_extend/cases/_06_partition_extend.sh` (17) | failure | 마지막 `show heap capacity of dba.x1__p__p0` 의 `Avg_rec_len` 이 23, 답지는 24 | `uncomparable` | `no_match` (규칙 없음), signature `partition-extend-avg-rec-len` 일치 | `unlikely` | 높음 |

head 실패 1건 = 공통 0 + 추가 0 + `uncomparable` 1. 기준선에만 있는 실패는 셀 수 없다.

## 원인 분석

### 관찰

1. 다른 줄은 하나뿐이다. 행 수 100, 페이지 수 1, overhead 404, 스키마 값은 모두 답지와 같다.
2. `Avg_rec_len` 은 힙 레코드 길이의 합을 레코드 수로 나눈 정수다(head의 `src/storage/heap_file.c`, `heap_capacity_accum_to_info ()`).
3. 실패 빈도는 #8688을 경계로 크게 달라진다. 2026-12-23 17:38 ~ 23:01 KST에 시작한 develop 대상 PR의 `test_shell` run에서, 23:04까지 이 TC의 결과가 나온 것을 모두 셌다. 결과는 run별 JUnit XML에서, #8688 포함 여부는 테스트한 merge 커밋의 부모에서 확인했다.

| 테스트한 엔진 | 실패 | 통과 |
| --- | --- | --- |
| #8688 미포함 | 0 | 17 |
| #8688 포함 (`d3d26599d0` 이후) | 28 | 2 |

- 실패 28건은 모두 `Avg_rec_len` 만 다르다(결과 23, 답지 24).
- 통과 2건은 PR #8961의 rerun [51341363318](https://github.com/CUBRID/cubrid/actions/runs/51341363318)과 PR #9468의 첫 실행 [51320401931](https://github.com/CUBRID/cubrid/actions/runs/51320401931)이다. PR #8961은 같은 엔진 빌드 `3104417cc1` 로 처음에는 실패했다([51317687299](https://github.com/CUBRID/cubrid/actions/runs/51317687299)). 두 PR 모두 이 TC의 답지를 바꾸지 않았다.
- #8688을 포함한 run을 나누면 첫 전체 실행은 실패 26 / 통과 1, rerun은 실패 2 / 통과 1이다.

4. #8688 자체의 색인된 run 2개([51005841888](https://github.com/CUBRID/cubrid/actions/runs/51005841888), [51275974249](https://github.com/CUBRID/cubrid/actions/runs/51275974249))도 merge 전에 같은 값(23)으로 실패했다. #8688의 TC PR은 이 TC의 답지를 바꾸지 않았다.
5. 이 PR의 이전 head `f7e87e51d0` 은 base `5d86d4e3a3` 에서 이 TC를 통과했다(run [51294795185](https://github.com/CUBRID/cubrid/actions/runs/51294795185)). 두 head에서 PR이 `src` 와 `3rdparty` 에 더한 변경은 같다. 새 head는 develop merge와 단위 테스트 파일 한 줄만 더했다.
6. 이 PR은 `heap_file.c` 를 바꾸지만, 바꾼 것은 insert·delete·update의 시간 측정 변수 위치뿐이다. 레코드 길이 계산과 `src/query/vacuum.c` 는 바꾸지 않는다.

### 추론

- #8688이 이 TC의 실패 빈도를 높였을 가능성이 크다(신뢰도 중간). 부모 커밋 `5d86d4e3a3` 에 병합해 돈 run 12개는 모두 통과했고 #8688 커밋 `d3d26599d0` 에 병합해 돈 run 3개는 모두 실패했으며, 두 커밋 사이에는 다른 커밋이 없다. 다만 모두 다른 변경이 섞인 PR run이고, develop만 빌드해 비교하지는 않았다.
- 값이 바뀌는 경로는 vacuum으로 추정한다(신뢰도 중간). vacuum이 insert MVCCID 8바이트를 지우면 레코드가 24바이트에서 16바이트로 줄고, 100개 중 1~12개만 처리되면 평균은 23이 된다.
- #8688이 로그 양을 바꿔 vacuum 블록의 경계가 이 테이블의 INSERT 앞부분으로 옮겨졌을 수 있다(신뢰도 낮음). 실패한 28건의 값이 모두 23인 점과 맞지만, 확인하지 않은 가설이다.
- 관찰한 값은 답지가 vacuum 진행에 의존한다는 CUBRIDQA-1821의 설명과 맞는다. 제품 결함을 가리키는 증거는 찾지 못했다.

### 모르는 것과 반증 조건

- 어떤 레코드가 vacuum되었는지는 로그에 없다.
- PR 무관 판단의 반증: #8688을 포함한 develop 단독 빌드에서 이 TC가 반복해서 통과하고, 같은 base의 이 PR에서만 실패한다.
- #8688 원인 판단의 반증: `5d86d4e3a3` 과 `d3d26599d0` 빌드에서 이 TC를 반복했을 때 실패율이 달라지지 않는다.
- vacuum 추론의 반증: vacuum을 멈춘 상태에서도 23이 나온다.

## 기준선 비교

- merge base와 target `develop` tip은 `9c63c1786c` 이다(2026-12-23T13:45:25Z 관측). `collect-base` exit 3, 네 suite 모두 `not_observed`, `baseline=unavailable`.
- tested base `e72c343e67` 도 `collect-commit` 에서 네 suite 모두 `not_observed` 이다. merge base보다 두 커밋(#9107, #9456) 앞선다.
- exact-commit status와 check run만 찾았으므로, run이 전혀 없었다는 증명은 아니다.
- 같은 커밋 `9c63c1786c` 에 병합해 돈 다른 PR의 run 15개 중 13개가 같은 증상으로 실패하고 2개가 통과했다. 다른 PR의 변경이 섞여 있어 정확한 기준선으로 쓰지 않는다.

## Testcase 이력

- `cubrid-tcc 0.3.0`. run 51331244530의 `test_shell` 을 동기화한 뒤 `cubrid-tcc history <TC> --suite test_shell` 로 조회했다. 결과는 `SEEN_BEFORE`, 이번 execution은 486057이다. `cubrid-tcr` 집계는 FAIL 77, PASS 3785이다.
- 2026-12-09 이후 실패 execution 24건의 JUnit을 모두 열었다. 답지와 다른 줄은 전부 `Avg_rec_len` 이다. run 51303160239와 50504448575는 두 곳, 나머지는 마지막 한 곳이 다르다.
- #8688 이전에도 드문 간헐 실패가 있었다. PR #9349의 엔진 `4037f93b3f` 는 run 50999716326에서 실패하고, 같은 빌드를 쓴 rerun 51010277466에서 통과했다. 이 이력은 #8688 이후의 높은 실패율(30개 run 중 28개)을 설명하지 못한다.
- `cubrid-tc-health` 캐시 스냅샷은 이 TC를 strict flaky(14일 실패율 1.6%)로 분류하고 `RERUN` 을 권한다. 14일 평균이라 #8688 이후의 변화를 반영하지 못한다.
- 한계: Chronicle의 testcase SHA가 비어 있는 run이 있다. `cubrid-tcr` 이 권한 2026-12-11 ~ 2026-12-23 구간의 추가 동기화는 실행하지 않아 색인에 없는 run이 있었다. 그래서 #8688 전후 수치는 색인 대신 CI 결과 XML을 직접 세어 구했다.

## Rerun 판단

- `/run rerun 51331244530` 을 막는 조건은 찾지 못했다. 네 suite 모두 `rerun_short=0` 이고, 분석 시점의 PR head도 그대로다. `held` 파일은 수집 대상에 없어 값을 직접 읽지 못했다.
- `auto_rerun` 은 `false` 이다. 승인된 `known` 규칙이 없고, 예전 flaky 이력은 지금의 높은 실패율을 설명하지 못한다. 같은 빌드가 rerun에서 통과한 예가 1건 있지만(PR #8961), #8688을 포함한 rerun 3건 중 2건은 다시 실패했다.

## 조치 (우선순위)

1. 이 실패 때문에 PR #9436의 코드를 고칠 필요는 없다. merge는 PR과 무관한 실패로 처리하는 절차를 따른다.
2. CUBRIDQA-1821의 우선순위를 올릴지 정한다. #8688 이후 실패가 크게 늘었다는 사실은 2026-12-23에 [코멘트](https://jira.cubrid.org/browse/CUBRIDQA-1821?focusedCommentId=4782403)로 알렸다. 이슈 본문에는 실패율 약 0.6%, 우선순위 Minor로 적혀 있다. develop 대상 PR의 `test_shell` 이 모두 영향을 받을 수 있다.
3. TC가 `Avg_rec_len` 을 고정값과 비교하지 않게 고친다. 답지를 23으로 바꾸는 것은 해결책이 아니다.
4. `known` 규칙을 승인할지 정한다(아래).

PR과 무관해 보인다는 사실이 PR의 CI 요구사항을 면제하지는 않는다.

## cubrid-tcr 기록

- `check --ci-attempt --record`: 이번 실패를 signature `partition-extend-avg-rec-len` 에 연결했다.
- note 1건: #8688 이후 연속 실패한다는 내용과 근거 run. 이 note(id 798)의 14/14는 정정 전 수치이며, 2026-12-24에 정정 note(id 801)를 추가했다.
- link 1건: CBRD-26787, relation `suspected`.
- 제안하는 규칙(승인 전, 등록하지 않음): id와 signature `partition-extend-avg-rec-len`, 이슈 CUBRIDQA-1821, `not_covered` "Any difference other than Avg_rec_len, or an Avg_rec_len outside 16..24".
- 중복 확인: `cubrid-jira-dup candidate-find --json` 상위 20개에 이 TC를 다루는 CBRD 이슈는 없었다. 이 도구는 CBRD만 색인하므로 CUBRIDQA-1821은 `cubrid-tcr` 과 JIRA에서 직접 확인했다.

## 증거 파일

- head: `~/.local/share/cubrid-ci-data/github-actions/CUBRID-cubrid/pr-9436/ef224cfd4d000e4903954e3d964cb20b8bd664c1/`, 관측 `observations/20261223T134508.279197426Z-4114534-0`
- suite: 위 경로의 `providers/github-actions/runs/51331244530/attempts/1/{test_medium,test_shell,test_sql,test_sql_by_cci}/`
- 실패 증거: `test_shell/failures/shell_32_features_930_issue_12506_show_heap_header_06_partition_extend_cases_06_-f8d734c3e2/{message.txt,diff.txt}`
- 이전 head의 분석: [ci-analysis-f7e87e51d0.md](ci-analysis-f7e87e51d0.md)
