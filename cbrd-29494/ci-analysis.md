# CBRD-29494 / PR #9651 CI 분석 (head `f1a1efd51a`, run 52721800045)

## 요약

- 대상: [CUBRID/cubrid#9651](https://github.com/CUBRID/cubrid/pull/9651) `[CBRD-29494] Preserve caller thread state when external task runs inline`. head `f1a1efd51a1a21850568043ef29b8de1f5b1291d`, run [52721800045](https://github.com/CUBRID/cubrid/actions/runs/52721800045) attempt 1, cubrid-ci-watch 요청 408.
- 실패는 `test_shell` 2건뿐이다. `test_medium`, `test_sql`, `test_sql_by_cci` 는 모두 통과했다.
- 2건 모두 이 PR과의 관계는 `unlikely`(신뢰도 높음)이다. 다른 PR에서 같은 증상이 나왔고, 같은 엔진 커밋에서 실패와 통과가 모두 나온 이력을 보존된 증거로 확인했다.
  - `cbrd_28971.sh`: 이미 추적 중인 엔진 결함 [CBRD-29318](https://jira.cubrid.org/browse/CBRD-29318) (Develop). 수정 PR [#9615](https://github.com/CUBRID/cubrid/pull/9615) 은 승인되었지만 아직 병합되지 않았다.
  - `cbrd_28634.sh`: 이미 추적 중인 TC 문제 [CUBRIDQA-1849](https://jira.cubrid.org/browse/CUBRIDQA-1849) (Open).
- 분류: `known_ci_issue`. 새 버그 후보는 없다.
- 한계: merge base와 tested base 모두 CI run이 없어서 정확한 기준선 비교는 하지 못했다. 판단은 이력과 코드 경로에 근거한다.
- 다음 조치: 이 PR에서 고칠 것은 없다. #9615의 병합을 기다린다.

## CI 스냅샷

| Suite | CI 상태 | summary | 계획/실행 | 통과 | 실패 | 오류 | skip |
| --- | --- | --- | --- | --- | --- | --- | --- |
| `test_medium` | SUCCESS | validated | 975/975 | 975 | 0 | 0 | 0 |
| `test_sql` | SUCCESS | validated | 18446/18446 | 18446 | 0 | 0 | 0 |
| `test_shell` | FAILURE | validated | 4206/4176 | 4174 | 1 | 1 | 30 |
| `test_sql_by_cci` | SUCCESS | validated | 18446/18446 | 18446 | 0 | 0 | 0 |

PR head에 `gha-ci: test_sql_by_cci` status가 있어서 이 suite를 포함했다.

## 증거 범위

- 수집기 `cubrid-ci 0.2.0 (53a117df9ff7, release)`. head 수집 2026-12-30T10:36:08Z. `collect` exit 0, `verify` exit 0, `report_mode` 는 `full`, `comparison_scope` 는 `none` 이다.
- 테스트된 엔진: merge `7e478a5c63` = head `f1a1efd51a` + develop `8b2422b25c`. `test_shell` shard 50개가 모두 이 빌드를 썼다.
- testcase: `cubrid-testcases` merge `9f9ab5a09f` = `b754924b33` + `ed935a3a5a`, `cubrid-testcases-private-ex` merge `873aad4713` = `1d56361136` + `59a85ff863`. merge commit은 로컬에 없다. 실패한 TC 2건은 두 부모에서 blob이 같아서(`354efe94c3`, `dfc216e9f3`) 정확한 소스로 본다. testtools는 `50e74bdeab` 이다.

## 실패 목록

기준선 분류는 2건 모두 `uncomparable` 이다(기준선 없음).

| Testcase (shard) | 결과 | 관찰된 증상 | 분류 | PR 관계 | 신뢰도 |
| --- | --- | --- | --- | --- | --- |
| `shell/_40_guava/cbrd_28971/cases/cbrd_28971.sh` (36) | error | 판정 2: kill -9 뒤 재시작에서 `-97 unable to find log page 31 in log archives`, `-644`, cub_server core | 알려진 엔진 결함, flaky | `unlikely` | 높음 |
| `shell/_06_issues/_26_2h/cbrd_28634/cases/cbrd_28634.sh` (41) | failure | 판정 2: `runtime_memory.c bytes grew by 1048696 (limit 1000000)`. 질의 결과는 10회 모두 맞다 | 알려진 TC 문제, flaky | `unlikely` | 높음 |

head 2 = 기준선 공통 0 + 추가 0 + 비교 불가 2. 기준선에만 있는 실패는 알 수 없다.

## 원인 분석

### PR이 바꾸는 경로

- `src/` 변경은 `server_support.c` 의 `css_push_external_task ()` 뿐이다. worker pool이 NULL일 때만 새 코드를 실행한다.
- 이 함수의 호출자는 `log_abort_all_active_transaction ()` 하나이고(`log_manager.c:1936`), 그 함수는 서버 종료 때만 불린다(`boot_sr.c:3196`).

### 1. `cbrd_28971.sh`: 재시작 중 서버 중단

- **관찰**: 스택은 `net_server_start` (`network_sr.c:1362`) → `boot_restart_server` → `vacuum_boot` → `vacuum_data_load_and_recover` → `vacuum_recover_lost_block_data` → `logpb_fatal_error` 이다. `css_init ()` 은 그 뒤인 1371행(tested base `8b2422b25c` 기준)에서 불리므로 중단 시점은 서버 종료 경로에 닿기 전이다. 앞선 서버도 kill -9로 끝나서 종료 경로를 지나지 않았다.
- **관찰**: 스택과 페이지 번호 31이 CBRD-29318의 설명과 같다.
- **추론**: CBRD-29318의 분석이 이 실패에도 맞는다. 새 DB의 마지막 vacuum 블록이 0이라 재시작이 블록 1의 첫 페이지(31)부터 읽는다. 이 DB의 로그는 2147483648에서 시작하므로 그 페이지가 없다. 첫 vacuum 블록이 기록되기 전에 서버가 죽었을 때만 생겨서 간헐적이다.
- **미확인**: 이 run의 core는 열지 않았고, 마지막 블록 번호를 직접 확인하지 않았다.
- **반증 조건**: #9615를 포함한 엔진에서 같은 스택과 페이지 31이 다시 나온다.
- **다음 조치**: #9615 병합을 기다린다.

### 2. `cbrd_28634.sh`: 메모리 증가량이 한도를 조금 넘음

- **관찰**: 증가량 1,048,696바이트는 64 KiB 블록 16개에 120바이트를 더한 값이다. 다른 판정 8개는 OK이다. 고쳐진 원래 누수(CBRD-28634)는 같은 판정에서 56~109 MB였다.
- **관찰**: tested base에는 LZ4 상태 초기화를 바꾼 `8b2422b25c` (CBRD-29556)가 들어 있다. 같은 증상은 그 병합(2026-12-30) 전인 12-28부터 나왔으므로 이 커밋이 원인은 아니다.
- **추론**: CBRD-28848 뒤로 서버가 재사용하려고 남겨 둔 빈 메모리까지 TC가 증가량으로 센다(CUBRIDQA-1849의 추정).
- **미확인**: 늘어난 메모리가 실제로 `kept_free` 인지는 TC가 기록을 남기지 않아 알 수 없다. 엔진의 작은 메모리 증가가 섞였을 가능성은 남아 있다.
- **반증 조건**: 반복 횟수를 늘렸을 때 증가량이 멈추지 않고 계속 커진다.
- **다음 조치**: CUBRIDQA-1849에서 판정 방식을 고친다.

## 기준선 비교

- PR head `f1a1efd51a`, target `develop` tip `a352115ccd`, merge base `a352115ccd` (2026-12-30T10:36:28Z 관측).
- `collect-base` exit 3. 네 suite 모두 `not_observed`, `baseline=unavailable`. exact-commit status와 check run만 찾았으므로 run이 전혀 없었다는 증명은 아니다.
- tested base `8b2422b25c` 도 `collect-commit` exit 3, 네 suite 모두 `not_observed` 이다.

## Testcase 이력

`cubrid-tcc 0.3.0`. run 52721800045의 `test_shell` 을 동기화한 뒤 조회했다. 2건 모두 `SEEN_BEFORE` 이다.

| Testcase | 이번 execution | 색인 기록 | 같은 엔진에서 실패와 통과를 확인한 짝 (실패 / 통과 execution) |
| --- | --- | --- | --- |
| `cbrd_28971.sh` | 570582 | PASS 980, 실패 129 | `9300f070dd` 456492/456562, `55ea35bd92` 553843/553222, `702da825ba` 563518/564621, `24d74d8bef` 565146/565526, `14cfe1a3e5` 565093/565893 |
| `cbrd_28634.sh` | 570587 | PASS 2419, 실패 22 | `dac93fbaaf` 543675/550363, `04100958df` 555042/556252, `d315bd88ba` 555379/556497, `15bce478f7` 570107/569190 |

- 위 짝의 JUnit을 직접 읽었다. `cbrd_28971` 실패 5건은 모두 페이지 31과 `vacuum_recover_lost_block_data` 를 담고 있다. `cbrd_28634` 실패 4건의 증가량은 1,048,784~1,245,464바이트이다.
- PR 없이 돌린 develop `be1d60119c` ([run 52325377805](https://github.com/CUBRID/cubrid/actions/runs/52325377805), execution 546783)에서도 `cbrd_28634` 가 1,179,944바이트 증가로 실패했다.
- 한계: Chronicle의 `testcase_sha` 는 비어 있다. 통과한 rerun의 `split.meta` 는 `rerun_changed=0` 으로, 실패한 run 이후 바뀐 TC가 없다고 기록한다. 같은 run 안에서 통과한 `dac93fbaaf` 는 rerun 계획이 아니어서 이 근거가 없다.
- `cubrid-tcr` 는 2026-12-24~12-30 구간의 동기화를 제안했다. 실행하지 않았으므로 색인 건수는 하한이다.
- `cubrid-tc-health` 캐시 스냅샷도 2건을 strict flaky로 분류한다(14일 실패율 11.5%, 1.3%).

## 중복 이슈 확인

- `cbrd_28971`: `cubrid-jira-dup candidate-find` 가 CBRD-29318(Develop)을 찾았다. 비슷한 CBRD-29386은 Resolved이다.
- `cbrd_28634`: CBRD 프로젝트에는 맞는 이슈가 없다. 이 도구는 CUBRIDQA를 색인하지 않는다. 추적 이슈 CUBRIDQA-1849는 `cubrid-tcr` 와 JQL로 확인했다.

## Rerun 판단

- `/run rerun` 을 막는 조건은 없다. 실행되지 않은 케이스 0건, `rerun_short=0`, `rerun_gone=0`, 네 suite의 `held` 파일은 비어 있고, PR head와 두 TC 브랜치도 그대로이다.
- 실패 2건이 모두 확인된 flaky 이력으로 설명되므로 summary의 `auto_rerun` 은 `true` 이다. 이 값은 증거 판정일 뿐이다. `cubrid-pr-flow` 의 `auto_rerun_max_per_head` 는 0이므로 자동 재실행은 일어나지 않는다.
- rerun은 source run의 base를 유지하므로 #9615가 병합되어도 그 수정이 들어가지 않는다.

## cubrid-tcr 기록

- `check --ci-attempt --record`: 2건 모두 `no_match` (승인된 규칙 없음). 기존 signature `cbrd28971-restart-log-page-31-not-in-archives` 와 `cbrd-28634-rtmem-growth-over-1mb` 에 이번 실패를 기록했다. 새 signature, link, note는 필요하지 않았다.
- 제안하는 규칙(승인 필요, 등록하지 않음): 앞의 signature를 CBRD-29318로, 뒤의 signature를 CUBRIDQA-1849로 추적하는 `known` 규칙.

## 조치 (우선순위)

1. #9615(CBRD-29318)를 병합한다. 서버 core이고 실패율도 더 높다.
2. CUBRIDQA-1849에서 `cbrd_28634.sh` 의 판정을 고친다.
3. 위 `known` 규칙 2건의 승인 여부를 정한다.

기존 실패라는 사실이 PR의 CI 요구사항을 면제하지는 않는다.

## 증거 파일

- head: `~/.local/share/cubrid-ci-data/github-actions/CUBRID-cubrid/pr-9651/f1a1efd51a1a21850568043ef29b8de1f5b1291d/`, 관측 `observations/20261230T103608.003988185Z-1205478-0`
- suite: 위 경로의 `providers/github-actions/runs/52721800045/attempts/1/{test_medium,test_shell,test_sql,test_sql_by_cci}/`
- 기준선 시도: `~/.local/share/cubrid-ci-data/github-actions/CUBRID-cubrid/commits/a352115ccd24962720842bb8bbd7b80952689364/observations/20261230T103744.038416815Z-1233708-0`
