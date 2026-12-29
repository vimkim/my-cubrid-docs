# CBRD-28818 / PR #9617 CI 분석 (head `2df52a77b1`, run 52461343481)

## 요약

- 대상: [CUBRID/cubrid#9617](https://github.com/CUBRID/cubrid/pull/9617) `[CBRD-28818] Fix GCC 14 release build failure in pl_executor.cpp`. head `2df52a77b1ff5cac5dc71ac9266f813080fcca69`, run [52461343481](https://github.com/CUBRID/cubrid/actions/runs/52461343481) attempt 1, cubrid-ci-watch 요청 397. 분석일 2026-12-29 (Asia/Seoul).
- 빨간 suite는 `test_shell` 하나, 실패는 `cbrd_28634.sh`의 판정 2 한 건이다. 메모리 증가량이 1,245,408바이트로 한도 1,000,000바이트를 넘었다. 질의 결과는 10회 모두 맞다.
- **이 PR과의 관계는 `unlikely` (신뢰도 높음)이다.** 이 PR이 없는 develop 커밋 `be1d60119c`에서도 같은 증상으로 실패했다. 같은 엔진으로 실패와 통과가 모두 나온 run도 있다.
- 이 증상은 [CBRD-28848](https://jira.cubrid.org/browse/CBRD-28848)([#9330](https://github.com/CUBRID/cubrid/pull/9330))이 2026-12-28에 merge된 뒤 run 11개(이 run 포함)에서 나왔다. 추적하는 JIRA 이슈를 찾지 못해 **새 버그 후보**로 분류한다. TC의 한도 문제인지 엔진의 메모리 증가인지는 아직 모른다.
- **자동 rerun은 하지 않는다.** 이슈가 없는 새 버그 후보가 있기 때문이다.
- 한계: merge base와 tested base에는 CI run이 없다. 위 판단은 정확한 커밋의 기준선이 아니라 다른 run의 이력에 근거한다.

## CI 스냅샷

| Suite | CI 상태 | summary | 계획/실행 | 통과 | 실패 | 오류 | skip |
| --- | --- | --- | --- | --- | --- | --- | --- |
| `test_medium` | SUCCESS | validated | 975/975 | 975 | 0 | 0 | 0 |
| `test_sql` | SUCCESS | validated | 18426/18426 | 18426 | 0 | 0 | 0 |
| `test_shell` | FAILURE | validated | 4149/4119 | 4118 | 1 | 0 | 30 |
| `test_sql_by_cci` | SUCCESS | validated | 18426/18426 | 18426 | 0 | 0 | 0 |

debug와 release 빌드, `Check TC PRs`는 SUCCESS이다.

## 증거 범위

- 수집기 `cubrid-ci 0.2.0 (86a083ee9cb2, release)`. `collect`와 `verify`는 exit 0, 수집 시각은 2026-12-29T07:09:48Z, observation은 `20261229T070933.354873813Z-2894681-0`이다.
- `report_mode`는 `full`이다. 기준선이 없어 `comparison_scope=none`, `regression_conclusions_allowed=false`이다.
- 테스트된 엔진: merge `04100958df` = head `2df52a77b1` + develop `1a438515fc`. `test_shell`은 debug 빌드이다.
- shell testcase: merge `528c20fc35` = `100bab62a2` (`tc/pr-9617`) + `e650aa0b77`. merge 커밋은 로컬에 없지만, 실패한 TC 파일은 두 부모에서 blob `dfc216e9f3`으로 같으므로 정확한 소스로 본다. testtools는 `5369a4ce3b`이다.

## 실패 목록

| Suite | Testcase (shard) | 결과 | 관찰된 증상 | 기준선 분류 | `cubrid-tcr` | PR 관계 | 신뢰도 |
| --- | --- | --- | --- | --- | --- | --- | --- |
| `test_shell` | `shell/_06_issues/_26_2h/cbrd_28634/cases/cbrd_28634.sh` (41) | failure | 판정 2 `varchar_400_bytes_no_heap_growth`: `runtime_memory.c bytes grew by 1245408 (limit 1000000)` | `uncomparable` | `no_match` (규칙 없음) | `unlikely` | 높음 |

head 실패 1건 = 공통 0 + 추가 0 + `uncomparable` 1. 기준선에만 있는 실패는 셀 수 없다.

## 원인 분석

### 관찰

1. 나머지 판정 8개는 OK이다. 메모리 제한 아래의 직렬 build(판정 8)와 서버 재시작·core·누수 보고 검사(판정 9)도 통과했다.
2. TC는 병렬 hash join을 3회 예열한 뒤 10회 실행하고, `cubrid memmon`이 보고한 `runtime_memory.c` 바이트의 증가량을 잰다. 1,000,000바이트 이상이면 실패한다.
3. TC와 엔진에 CBRD-28848이 들어간 뒤의 실패 11건은 모두 같은 형태이다.

| Run | PR | 판정 | 증가량 (바이트) | 64 KiB 블록 + 나머지 |
| --- | --- | --- | --- | --- |
| [52246654380](https://github.com/CUBRID/cubrid/actions/runs/52246654380) | #9315 | 2 | 1,441,896 | 22 + 104 |
| [52250002242](https://github.com/CUBRID/cubrid/actions/runs/52250002242) | #8850 | 2 | 1,179,752 | 18 + 104 |
| [52273649701](https://github.com/CUBRID/cubrid/actions/runs/52273649701) | #9564 | 2 | 1,048,664 | 16 + 88 |
| [52281515266](https://github.com/CUBRID/cubrid/actions/runs/52281515266) | #9579 | 2 | 1,245,464 | 19 + 280 |
| [52289794284](https://github.com/CUBRID/cubrid/actions/runs/52289794284) | #9496 | 2 | 1,179,768 | 18 + 120 |
| [52325377805](https://github.com/CUBRID/cubrid/actions/runs/52325377805) | 없음 (develop `be1d60119c`) | 2 | 1,179,944 | 18 + 296 |
| [52392737041](https://github.com/CUBRID/cubrid/actions/runs/52392737041) | #9102 | 5 | 1,114,376 | 17 + 264 |
| [52439319669](https://github.com/CUBRID/cubrid/actions/runs/52439319669) | #9609 | 2 | 1,114,216 | 17 + 104 |
| [52454267276](https://github.com/CUBRID/cubrid/actions/runs/52454267276) | #9511 | 2 | 1,048,872 | 16 + 296 |
| [52459279439](https://github.com/CUBRID/cubrid/actions/runs/52459279439) | #9611 | 2 | 1,179,960 | 18 + 312 |
| [52461343481](https://github.com/CUBRID/cubrid/actions/runs/52461343481) | #9617 (이 run) | 2 | 1,245,408 | 19 + 224 |

4. `be1d60119c`는 tested base `1a438515fc`의 조상이고 CBRD-28848(`eb2e743e12`)을 포함한다. 이 PR의 변경은 없다.
5. run 52281515266은 엔진 `dac93fbaaf`로 처음에는 실패했고, 같은 run을 다시 실행했을 때 통과했다.
6. 이 PR은 `src/sp/pl_executor.cpp`의 한 줄에서 불필요한 `std::move`만 뺀다. 이 코드는 저장 프로시저 실행 경로에 있고, TC는 저장 프로시저를 쓰지 않는다.
7. tested base의 `src/base/runtime_memory.c`는 메모리를 64 KiB 단위(`RTMEM_GRANULE_SIZE`)로 잡는다.

### 추론

- 증가량이 64 KiB의 배수에 가깝다. 할당기가 블록 단위로 잡아 둔 메모리가 측정 구간에서 늘어난 것으로 보인다(신뢰도 중간). 한도 1,000,000바이트는 64 KiB 블록 15.3개이므로, 블록이 16개 늘면 실패한다.
- CBRD-28634의 원래 누수가 다시 생겼을 가능성은 낮다. 수정 전 엔진(run [47762370043](https://github.com/CUBRID/cubrid/actions/runs/47762370043))에서는 같은 판정들이 56~109 MB 늘었고 core도 남았다.

### 모르는 것

- 블록이 늘어나는 코드 경로, 그리고 실행을 더 반복하면 계속 늘어나는지 여부. 계속 늘면 엔진 결함이고, 일정한 값에서 멈추면 TC의 한도 문제이다.
- 통과한 run의 증가량. TC는 통과할 때 이 값을 출력하지 않는다.

### 반증 조건

- 같은 TC를 여러 번 돌려 `be1d60119c`에서는 더 나오지 않고 이 PR에서만 나온다면 "PR과 무관"이라는 판단이 틀린 것이다.
- 64 KiB 배수에서 크게 벗어난 증가량이 나오면 블록 단위 설명이 틀린 것이다.

## 기준선 비교

- merge base `ba3bd0ef6c4df2fe232b1dfd0241ae7eae6b5657`: 네 suite 모두 `not_observed`(`collect-base` exit 3).
- tested base `1a438515fc1c2e40671256cb79288aa5cd263b5b`: 네 suite 모두 `not_observed`(`collect-commit` exit 3).
- 따라서 정확한 커밋의 기준선 비교는 없다. 찾은 범위는 해당 커밋의 status와 check run이다.

## Testcase 이력

- `cubrid-tcc 0.3.0`, `history <TC> --suite test_shell`. 이 run을 먼저 색인했다(run 전체 4149건, 이 TC의 실행 ID 555042).
- 2026-12-28 06:39Z(새 TC의 merge) 뒤에 끝난 run은 실패 11개, 통과 124개이다. 통과한 run에는 CBRD-28848이 없는 엔진이 섞여 있을 수 있으므로 정확한 실패율은 아니다.
- 그 전의 실패 2건은 원인이 다르다. run 47762370043은 원래 누수이고, run 50119928526은 CBRD-28848의 PR(#9330)이 merge되기 전에 난 판정 1의 실패이다.
- `cubrid-tc-health`(캐시된 값, 14일)도 이 TC를 strict flaky로 분류한다.
- 한계: 색인된 실행에는 testcase SHA가 없는 것이 많고, `cubrid-tcr`는 2026-12-24 ~ 12-29 구간에 색인하지 않은 run이 있을 수 있다고 알린다. 위 수는 색인된 run만 센 것이다.

## 중복 이슈 확인

- `cubrid-jira-dup candidate-find --json`: 이 증상과 같은 이슈가 없다. 가장 가까운 후보는 원래 누수 이슈인 [CBRD-28634](https://jira.cubrid.org/browse/CBRD-28634)(Resolved)이다.
- JQL로 `cbrd_28634`와 판정 이름을 CBRD와 CUBRIDQA에서 찾았다. 이 실패를 다루는 이슈는 없다.
- TC를 고치는 열린 PR도 찾지 못했다.

## 조치

1. 이 실패 때문에 PR #9617을 고치지 않는다.
2. flaky 이슈를 새로 등록한다. 담당 판단에는 CBRD-28848의 변경 내용이 필요하다. 먼저 반복 횟수를 10회에서 50회, 100회로 늘려 증가량이 멈추는지 확인하면 TC 문제와 엔진 문제를 가를 수 있다.
3. rerun을 막는 조건은 찾지 못했다(같은 head, 실행되지 않은 케이스 0건). 필요하면 사람이 `/run rerun 52461343481`을 정한다. 현재 정책은 같은 head의 자동 rerun을 0회로 둔다.

## `cubrid-tcr` 기록

- signature `cbrd-28634-rtmem-growth-over-1mb` 추가, 이 실패에 연결했다.
- CBRD-28848을 `suspected` 관계로 연결했다. 원인으로 확인된 것은 아니다.
- 블록 크기와 develop 실패를 note로 남겼다.
- 제안만 한 규칙(승인 전, 등록하지 않음): `cbrd-28634-rtmem-growth`, 만료 2027-01-31. 2 MB 이상의 증가, 틀린 행, worker 2개 미만, 판정 7~9의 실패는 제외한다.
