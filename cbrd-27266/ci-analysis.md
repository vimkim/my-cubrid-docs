# CBRD-27266 / PR #9655 CI 분석 (head `3ccc813130`, run 52722932420)

## 요약

- 대상: [CUBRID/cubrid#9655](https://github.com/CUBRID/cubrid/pull/9655) `[CBRD-27266] Clarify page buffer logical flush, physical I/O, and victim stats`. head `3ccc8131302a486464eb90d77eb0a116f695c7d2`, run [52722932420](https://github.com/CUBRID/cubrid/actions/runs/52722932420) attempt 1, cubrid-ci-watch 요청 410. 분석일 2026-12-30.
- 실패는 `test_shell` 의 `cbrd_28971.sh` 1건뿐이다. `test_medium`, `test_sql`, `test_sql_by_cci` 는 모두 통과했다.
- 이 실패는 이미 추적 중인 엔진 결함 [CBRD-29318](https://jira.cubrid.org/browse/CBRD-29318) (Develop)이다. 이 PR과의 관계는 `unlikely`(신뢰도 높음)이다.
- 분류: `known_ci_issue`. 새 버그 후보는 없다.
- 한계: merge base에 CI run이 없어서 정확한 기준선 비교는 하지 못했다. 판단은 실패 이력과 코드 경로에 근거한다.
- 이 PR의 새 TC `cbrd_27266.sh` 는 이 run에서 통과했지만, run이 시작된 뒤 커밋 3개로 수정되었다. 수정본은 아직 CI에서 실행되지 않았다.
- 다음 조치: 수정된 TC를 CI에서 확인하려면 `/run rerun 52722932420` 이 맞다. 다만 `cbrd_28971.sh` 는 수정 PR [#9615](https://github.com/CUBRID/cubrid/pull/9615) 이 병합되기 전까지 다시 실패할 가능성이 높다.

## CI 스냅샷

| Suite | CI 상태 | summary | 계획/실행 | 통과 | 실패 | 오류 | skip |
| --- | --- | --- | --- | --- | --- | --- | --- |
| `test_medium` | SUCCESS | validated | 975/975 | 975 | 0 | 0 | 0 |
| `test_sql` | SUCCESS | validated | 18446/18446 | 18446 | 0 | 0 | 0 |
| `test_shell` | FAILURE | validated | 4207/4177 | 4176 | 0 | 1 | 30 |
| `test_sql_by_cci` | SUCCESS | validated | 18446/18446 | 18446 | 0 | 0 | 0 |

PR head에 `gha-ci: test_sql_by_cci` status가 있어서 이 suite를 포함했다.

## 증거 범위

- 수집기 `cubrid-ci 0.2.0 (53a117df9ff7, release)`. head 수집 시작 2026-12-30T10:43:43Z. `collect` exit 0, `verify` exit 0, `report_mode` 는 `full`, `comparison_scope` 는 `none` 이다.
- 테스트된 엔진: merge `055df2760e` = head `3ccc813130` + develop `8b2422b25c`. `test_shell` shard 50개가 모두 이 debug 빌드를 썼다.
- testcase: `cubrid-testcases` merge `93820db145` = `17db276f20` + `ed935a3a5a`, `cubrid-testcases-private-ex` merge `2606ed4ed4` = `2a73bc6931` + `59a85ff863`. private-ex의 merge commit은 로컬에 없다. `cbrd_28971.sh` 는 두 부모에서 blob이 같아서(`354efe94c3`) 정확한 소스로 본다. testtools는 `50e74bdeab` 이다.

## 실패 목록

| Testcase (shard) | 결과 | 관찰된 증상 | 기준선 | 분류 | PR 관계 | 신뢰도 |
| --- | --- | --- | --- | --- | --- | --- |
| `shell/_40_guava/cbrd_28971/cases/cbrd_28971.sh` (38) | error | 판정 2: kill -9 뒤 재시작에서 `-97 unable to find log page 31 in log archives`, `-644 vacuum_recover_lost_block_data`, cub_server core | `uncomparable` | 알려진 엔진 결함, flaky | `unlikely` | 높음 |

head 1 = 기준선 공통 0 + 추가 0 + 비교 불가 1. 기준선에만 있는 실패는 알 수 없다.

## 원인 분석: `cbrd_28971.sh`

- **관찰**: 재시작한 서버의 스택은 `net_server_start` → `boot_restart_server` → `vacuum_boot` → `vacuum_data_load_and_recover` → `vacuum_recover_lost_block_data` → `logpb_fatal_error` 이다. 그 앞의 -97 오류는 `vacuum_collect_dropped_files_in_log` 가 로그 페이지 31을 읽다가 났다.
- **관찰**: 이 TC는 `first_log_pageid=2147483648` 로 DB를 만든다. 따라서 페이지 31은 활성 로그에도 아카이브에도 없다.
- **관찰**: PR의 `src/` 변경은 `page_buffer.c`, `double_write_buffer.cpp`, `show_meta.c` 의 통계 집계, 주석, 단위 테스트용 함수이다. 실패 경로의 `vacuum.c`, `log_page_buffer.c`, `log_recovery.c`, `log_manager.c`, `boot_sr.c` 는 PR head와 develop `8b2422b25c` 에서 blob이 같다.
- **추론**: CBRD-29318의 설명이 이 실패에도 맞는다. `createdb` 는 디스크에 마지막 vacuum 블록을 0으로 남긴다. 첫 블록이 기록되기 전에 서버가 죽으면 재시작이 블록 1의 첫 페이지(31)부터 읽으려다 FATAL로 끝난다. 서버가 죽는 시점에 달려 있어서 간헐적이다.
- **미확인**: 이 run의 core를 열어 마지막 블록 번호를 직접 확인하지는 않았다.
- **반증 조건**: #9615를 포함한 엔진에서 같은 스택과 페이지 31이 다시 나온다.
- **다음 조치**: #9615(OPEN, APPROVED)의 병합을 기다린다. 이 PR에서 고칠 것은 없다.

## 기준선 비교

- PR head `3ccc813130`, target `develop` tip `8b2422b25c`, merge base `8b2422b25c` (2026-12-30T10:44:07Z 관측). tested base도 같은 커밋이라 따로 수집하지 않았다.
- `collect-base` exit 3. 네 suite 모두 `not_observed`, `baseline=unavailable` 이다. 이 커밋에 연결된 결과를 찾지 못했다는 뜻이며, run이 전혀 없었다는 증명은 아니다.

## Testcase 이력

`cubrid-tcc 0.3.0`. run 52722932420의 `test_shell` 을 동기화한 뒤 `history` 를 조회했다. 결과는 `SEEN_BEFORE`, 이번 execution은 570634이다.

- 색인된 기록은 PASS 980건, 실패 130건이다. 실패는 run 120개에서 나왔다.
- 실패 run 120개 중 119개는 JUnit이 남아 있다. 이번 run을 포함해 119개 모두 페이지 31, `vacuum_collect_dropped_files_in_log`, `vacuum_recover_lost_block_data` 를 담고 있다. 나머지 1개(run 51243714337, 결과 `FAIL`)는 파일이 없어 확인하지 못했다.
- PR 없이 실행한 run에서도 같은 증상이 나왔다. 예를 들어 `573d12b9ca` (run 52551854790)와 `c4fd39548d` (run 52551909282)는 이 PR의 merge base보다 앞선 develop 커밋이다.
- 같은 엔진 커밋에서 실패와 통과가 모두 나온 짝이 6개 있다. 통과한 run의 `split.meta` 는 모두 `rerun_changed=0` 이다.

| 엔진 | 실패 execution | 통과 execution |
| --- | --- | --- |
| `9300f070dd` | 456492 | 456562 |
| `0a0b1632ba` | 544471 | 545756 |
| `55ea35bd92` | 553843 | 553222 |
| `702da825ba` | 563518, 564105 | 564621 |
| `24d74d8bef` | 565146, 565894 | 565526 |
| `14cfe1a3e5` | 565093 | 565893 |

- 실패율이 최근 크게 올랐다. 12-21~12-28에는 날마다 실패가 0~4건이었다. 2026-12-29T12:00Z 이후에는 완료 시각이 있는 기록 120건 중 71건이 실패했다. 오른 원인은 조사하지 않았다.
- 한계: Chronicle의 `testcase_sha` 는 비어 있다. `cubrid-tcr` 는 2026-12-24~12-30 구간의 동기화를 제안했지만 실행하지 않았으므로 색인 건수는 하한이다.
- `cubrid-tc-health` 캐시 스냅샷도 strict flaky로 분류한다(14일 실패율 11.6%).

## 중복 이슈 확인

`cubrid-jira-dup candidate-find --json` 의 첫 후보가 CBRD-29318(Develop)이다. 비슷한 CBRD-29386은 CBRD-29318의 중복으로 닫혔다. 새 이슈는 필요 없다.

## Rerun 판단

- `/run rerun` 을 막는 조건은 없다. 실행되지 않은 케이스 0건, 결과를 남기지 못한 shard 0개, `rerun_short=0`, `rerun_gone=0` 이고 네 suite의 `held` 파일은 비어 있다. PR head도 그대로이다.
- `tc/pr-9655` (private-ex)는 `2a73bc6931` 에서 `7773693855` 로 바뀌었다. 바뀐 파일은 `cases/cbrd_27266.sh` 하나이고 develop 병합은 없다. rerun은 이 TC도 다시 실행한다.
- 유일한 실패가 확인된 flaky 이력으로 설명되므로 summary의 `auto_rerun` 은 `true` 이다. 이 값은 증거 판정일 뿐이다. `cubrid-pr-flow` 의 `auto_rerun_max_per_head` 정책은 0이다.
- rerun은 source run의 base를 유지하므로 #9615가 병합되어도 그 수정이 들어가지 않는다. 수정을 포함하려면 PR을 새 develop 위로 옮기고 새로 실행해야 한다.

## cubrid-tcr 기록

- `check --ci-attempt --record`: `no_match` (승인된 규칙 없음). 기존 signature `cbrd28971-restart-log-page-31-not-in-archives` 에 이번 실패를 기록했다. 새 signature, link, note는 필요하지 않았다.
- 제안하는 규칙(승인 필요, 등록하지 않음): `cbrd-29318-restart-log-page-31`. 위 signature를 CBRD-29318로 추적하는 `known` 규칙이다. 페이지 31이 아니거나 다른 스택인 재시작 실패는 제외한다.

## 조치 (우선순위)

1. #9615(CBRD-29318)를 병합한다. 여러 PR의 `test_shell` 을 막고 있는 서버 core이다.
2. 수정된 `cbrd_27266.sh` 를 `/run rerun 52722932420` 으로 CI에서 확인한다.
3. 위 `known` 규칙의 승인 여부를 정한다.

기존 실패라는 사실이 PR의 CI 요구사항을 면제하지는 않는다.

## 증거 파일

- head: `~/.local/share/cubrid-ci-data/github-actions/CUBRID-cubrid/pr-9655/3ccc8131302a486464eb90d77eb0a116f695c7d2/`, 관측 `observations/20261230T104345.041574035Z-1732777-0`
- suite: 위 경로의 `providers/github-actions/runs/52722932420/attempts/1/{test_medium,test_shell,test_sql,test_sql_by_cci}/`
- 실패 원문: `test_shell/failures/shell_40_guava_cbrd_28971_cases_cbrd_28971_sh-1db64362b0/message.txt`
- 기준선 시도: `~/.local/share/cubrid-ci-data/github-actions/CUBRID-cubrid/commits/8b2422b25c0af3f3ea77cc80012cbf27345e3d69/observations/20261230T104521.853812551Z-1765578-0`
