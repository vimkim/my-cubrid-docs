# CBRD-27265 / PR #9650 CI 분석 (head `58c8fd8209`, run 52723804966)

## 요약

- 대상: [CUBRID/cubrid#9650](https://github.com/CUBRID/cubrid/pull/9650) `[CBRD-27265] Fix CUBRID_DEBUG build errors and TDE dealloc log VPID`. head `58c8fd8209f5b8bfbc0ca1fb278427e30047a08f`, run [52723804966](https://github.com/CUBRID/cubrid/actions/runs/52723804966) attempt 1, cubrid-ci-watch 요청 411. 분석일 2026-12-30.
- 실패는 `test_shell` 의 `cbrd_28971.sh` 1건뿐이다. `test_medium`, `test_sql`, `test_sql_by_cci` 는 모두 통과했다.
- 이 실패는 이미 추적 중인 엔진 결함 [CBRD-29318](https://jira.cubrid.org/browse/CBRD-29318) (Develop)이다. 이 PR과의 관계는 `unlikely`(신뢰도 높음)이다.
- 분류: `known_ci_issue`. 새 버그 후보는 없다.
- 한계: merge base와 tested base에 CI run이 없어서 정확한 기준선 비교는 하지 못했다. 판단은 실패 이력과 코드 경로에 근거한다.
- **run과 별개로 PR이 현재 develop과 충돌한다**(`unit_tests/AGENTS.md`). 병합하려면 새 head가 필요하고, 그때 CI를 다시 실행해야 한다.
- 다음 조치: develop 위로 옮겨 충돌을 풀고 `/run all` 을 실행한다. 지금 head에서 rerun하는 것은 가능하지만 얻는 것이 적다.

## CI 스냅샷

| Suite | CI 상태 | summary | 계획/실행 | 통과 | 실패 | 오류 | skip |
| --- | --- | --- | --- | --- | --- | --- | --- |
| `test_medium` | SUCCESS | validated | 975/975 | 975 | 0 | 0 | 0 |
| `test_sql` | SUCCESS | validated | 18446/18446 | 18446 | 0 | 0 | 0 |
| `test_shell` | FAILURE | validated | 4206/4176 | 4175 | 0 | 1 | 30 |
| `test_sql_by_cci` | SUCCESS | validated | 18446/18446 | 18446 | 0 | 0 | 0 |

PR head에 `gha-ci: test_sql_by_cci` status가 있어서 이 suite를 포함했다. debug·release 빌드와 `Check TC PRs` 도 통과했다.

## 증거 범위

- 수집기 `cubrid-ci 0.2.0 (53a117df9ff7, release)`. head 수집 시작 2026-12-30T10:48:56Z. `collect` exit 0, `verify` exit 0, `report_mode` 는 `full`, `comparison_scope` 는 `none` 이다.
- 테스트된 엔진: merge `268f210a8b` = head `58c8fd8209` + develop `8b2422b25c`. 실패한 shard 38은 debug 빌드를 썼다.
- testcase: `cubrid-testcases` merge `cdc362b0bd` = `d96e256871` + `ed935a3a5a`, `cubrid-testcases-private-ex` merge `2798d77833` = `e1807cd9d9` + `59a85ff863`. private-ex의 merge commit은 로컬에 없다. `cbrd_28971.sh` 는 두 부모에서 blob이 같아서(`354efe94c3`) 정확한 소스로 본다. testtools는 `50e74bdeab` 이다.

## 실패 목록

| Testcase (shard) | 결과 | 관찰된 증상 | 기준선 | 분류 | PR 관계 | 신뢰도 |
| --- | --- | --- | --- | --- | --- | --- |
| `shell/_40_guava/cbrd_28971/cases/cbrd_28971.sh` (38) | error | 판정 2: kill -9 뒤 재시작에서 `-97 unable to find log page 31 in log archives`, `-644 vacuum_recover_lost_block_data`, cub_server core | `uncomparable` | 알려진 엔진 결함, flaky | `unlikely` | 높음 |

head 1 = 기준선 공통 0 + 추가 0 + 비교 불가 1. 기준선에만 있는 실패는 알 수 없다.

## 원인 분석: `cbrd_28971.sh`

- **관찰**: 재시작한 서버의 스택은 `net_server_start` → `boot_restart_server` → `vacuum_boot` → `vacuum_data_load_and_recover` → `vacuum_recover_lost_block_data` → `logpb_fatal_error` 이다. 그 앞의 -97 오류는 `vacuum_collect_dropped_files_in_log` 가 로그 페이지 31을 읽다가 났다.
- **관찰**: 이 TC는 `first_log_pageid=2147483648` 로 DB를 만든다. 따라서 페이지 31은 활성 로그에도 아카이브에도 없다.
- **관찰**: 이 PR의 `src/` 변경은 `page_buffer.c`, `page_buffer.h` 뿐이다. 실패 경로의 `vacuum.c`, `log_page_buffer.c`, `log_recovery.c`, `log_manager.c`, `boot_sr.c` 는 PR head와 develop `8b2422b25c` 에서 blob이 같다.
- **관찰**: `page_buffer.c` 의 변경은 대부분 `CUBRID_DEBUG` 를 정의해야 컴파일되는데, 기록된 CI 빌드 설정(`-m optdebug`)에는 이 정의가 없다. 그 밖의 변경은 읽기 전용 접근자의 `const` 추가, `pgbuf_rv_dealloc_undo_compensate ()` 의 TDE 디버그 로그 VPID, 단위 테스트용 함수이다. 모두 위 스택에 없다.
- **추론**: CBRD-29318의 설명이 이 실패에도 맞는다. `createdb` 는 디스크에 마지막 vacuum 블록을 0으로 남긴다. 첫 블록이 기록되기 전에 서버가 죽으면 재시작이 블록 1의 첫 페이지(31)부터 읽으려다 FATAL로 끝난다. 서버가 죽는 시점에 달려 있어서 간헐적이다.
- **미확인**: 이 run의 core를 열어 마지막 블록 번호를 직접 확인하지는 않았다.
- **반증 조건**: CBRD-29318 수정 [#9615](https://github.com/CUBRID/cubrid/pull/9615) 를 포함한 엔진에서 같은 스택과 페이지 31이 다시 나온다.
- **다음 조치**: #9615(OPEN, APPROVED)의 병합을 기다린다. 이 PR에서 고칠 것은 없다.

## 기준선 비교

- PR head `58c8fd8209`, merge base `a352115ccd` (2026-12-30T10:49:16Z 관측). 수집기가 본 target도 `a352115ccd` 이다. `collect-base` exit 3, 네 suite 모두 `not_observed`, `baseline=unavailable` 이다.
- tested base `8b2422b25c` 도 `collect-commit` 으로 찾았지만 네 suite 모두 `not_observed` 이다.
- 연결된 결과를 찾지 못했다는 뜻이며, run이 전혀 없었다는 증명은 아니다.
- 보조 증거: 같은 develop `8b2422b25c` 를 병합한 [#9651](../cbrd-29494/ci-analysis.md) 과 [#9655](../cbrd-27266/ci-analysis.md) 의 run도 같은 증상으로 실패했다. 기준선을 대신하지는 않는다.

## Testcase 이력

`cubrid-tcc 0.3.0`. run 52723804966의 `test_shell` 을 동기화한 뒤 `history` 를 조회했다. 결과는 `SEEN_BEFORE`, 이번 execution은 570684이다(run, shard 38, 엔진 `268f210a8b` 일치).

- 색인된 기록은 PASS 980건, 실패 131건이다. 실패는 run 121개에서 나왔다.
- 실패 131건 중 130건은 JUnit이 남아 있다. 이번 건을 포함해 130건 모두 페이지 31, `vacuum_collect_dropped_files_in_log`, `vacuum_recover_lost_block_data` 를 담고 있다. 나머지 1건(execution 473492)은 파일이 없어 확인하지 못했다.
- PR 없이 실행한 run에서도 실패했다. 예를 들어 `573d12b9ca` (run 52551854790)와 `c4fd39548d` (run 52551909282)는 이 PR의 merge base보다 앞선 커밋이다.
- 같은 엔진 커밋에서 실패와 통과가 모두 나온 짝이 6개 있다. 통과한 run의 `split.meta` 는 모두 `rerun_changed=0` 이다.

| 엔진 | 실패 execution | 통과 execution |
| --- | --- | --- |
| `9300f070dd` | 456492 | 456562 |
| `0a0b1632ba` | 544471 | 545756 |
| `55ea35bd92` | 553843 | 553222 |
| `702da825ba` | 563518, 564105 | 564621 |
| `24d74d8bef` | 565146, 565894 | 565526 |
| `14cfe1a3e5` | 565093 | 565893 |

- 실패율이 최근 크게 올랐다. 2026-12-29T12:00Z 이후 완료 시각이 있는 기록 131건 중 77건이 실패했다. 오른 원인은 조사하지 않았다.
- 한계: Chronicle의 `testcase_sha` 는 비어 있다. `cubrid-tcr` 는 2026-12-24~12-30 구간의 동기화를 제안했지만 실행하지 않았으므로 색인 건수는 하한이다.
- `cubrid-tc-health` 캐시 스냅샷도 strict flaky로 분류한다(14일 실패율 11.8%).

## 중복 이슈 확인

`cubrid-jira-dup candidate-find --json` 의 1순위는 CBRD-29386(Resolved, Duplicate), 2순위는 CBRD-29318(Develop)이다. 증상과 스택이 CBRD-29318과 같다. 새 이슈는 필요 없다.

## Rerun 판단

- `/run rerun` 을 막는 조건은 없다. 실행되지 않은 케이스 0건, 네 suite 모두 `rerun_short=0`, `rerun_gone=0` 이다. CI 서버에 남은 네 suite의 `held` 파일은 비어 있다(수집기 bundle에는 없어서 직접 읽었다). PR head와 두 `tc/pr-9650` 브랜치는 run 이후 그대로이다.
- 유일한 실패가 확인된 flaky 이력으로 설명되므로 summary의 `auto_rerun` 은 `true` 이다. 이 값은 증거 판정일 뿐이다. 개인 정책은 head당 자동 rerun을 0회로 둔다.
- 충돌은 rerun을 막지 않는다. rerun은 source run의 base `8b2422b25c` 를 다시 쓰고, 그 병합은 이미 성공했다. 새 `/run all` 은 현재 develop을 병합하므로 충돌을 풀기 전에는 빌드 없이 실패한다.
- rerun이 통과해도 충돌을 풀면 head가 바뀌어 그 결과를 쓸 수 없다. 최근 실패율로 보아 다시 실패할 가능성도 높다.

## PR 충돌

- GitHub 상태는 `CONFLICTING` / `DIRTY` 이다. develop `a97aa40004` 와의 로컬 `git merge-tree` 결과 충돌 파일은 `unit_tests/AGENTS.md` 하나이고, `unit_tests/CMakeLists.txt` 는 자동으로 병합된다.
- run 뒤에 develop에 들어온 커밋은 3개이다. 그중 #9530(CBRD-29138)이 `memory_wrapper` 단위 테스트를 추가하면서 같은 두 파일을 고쳤다.

## cubrid-tcr 기록

- `check --ci-attempt --record`: `no_match` (승인된 규칙 없음). 기존 signature `cbrd28971-restart-log-page-31-not-in-archives` 에 이번 실패를 기록했다. 새 signature, link, note는 필요하지 않았다. 이어서 `cubrid-tc-health refresh --wait` 를 실행했다.
- 제안하는 규칙(승인 필요, 등록하지 않음): `cbrd-29318-restart-log-page-31`. 위 signature를 CBRD-29318로 추적하는 `known` 규칙이다. PR #9655 분석의 제안과 같다.

## 조치 (우선순위)

1. PR을 develop 위로 옮겨 `unit_tests/AGENTS.md` 충돌을 풀고 `/run all` 을 실행한다. 그 전에 #9615가 병합되면 그 수정도 함께 들어간다.
2. #9615(CBRD-29318)를 병합한다. 여러 PR의 `test_shell` 을 막고 있는 서버 core이다.
3. 위 `known` 규칙의 승인 여부를 정한다.

기존 실패라는 사실이 PR의 CI 요구사항을 면제하지는 않는다.

## 증거 파일

- head: `~/.local/share/cubrid-ci-data/github-actions/CUBRID-cubrid/pr-9650/58c8fd8209f5b8bfbc0ca1fb278427e30047a08f/`, 관측 `observations/20261230T104858.364458833Z-2076341-0`
- suite: 위 경로의 `providers/github-actions/runs/52723804966/attempts/1/{test_medium,test_shell,test_sql,test_sql_by_cci}/`
- 실패 원문: `test_shell/failures/shell_40_guava_cbrd_28971_cases_cbrd_28971_sh-1db64362b0/message.txt` (sha256 `3075111cd021…`)
- 기준선 시도: `~/.local/share/cubrid-ci-data/github-actions/CUBRID-cubrid/commits/` 의 `a352115ccd…/observations/20261230T105028.922755876Z-2096761-0`, `8b2422b25c…/observations/20261230T105051.770974566Z-2182763-0`
