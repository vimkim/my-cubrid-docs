# CBRD-29468 / PR #9654 CI 분석 (head `f9764a9682`, run 52731282694)

## 요약

- 대상: [CUBRID/cubrid#9654](https://github.com/CUBRID/cubrid/pull/9654) `[CBRD-29468] Destroy auxiliary files on heap creation rollback`. head `f9764a9682d7add3e7dced97ad5e40c7c01292f3`, run [52731282694](https://github.com/CUBRID/cubrid/actions/runs/52731282694) attempt 1, cubrid-ci-watch 요청 413. 분석일 2026-12-30.
- 실패는 `test_shell` 3건뿐이다. `test_medium`, `test_sql`, `test_sql_by_cci` 는 모두 통과했다. 이 PR의 새 TC `cbrd_29468.sh` 도 통과했다(shard 48).
- 3건 모두 이 PR과의 관계는 `unlikely` 이다. 다른 PR에서 같은 증상이 나온 것을 보존된 증거로 확인했다.
  - `cbrd_28971.sh`: 이미 추적 중인 엔진 결함 [CBRD-29318](https://jira.cubrid.org/browse/CBRD-29318) (Develop). 수정 PR [#9615](https://github.com/CUBRID/cubrid/pull/9615) 은 승인되었지만 아직 병합되지 않았다.
  - `cbrd_28634.sh`: 이미 추적 중인 TC 문제 [CUBRIDQA-1849](https://jira.cubrid.org/browse/CUBRIDQA-1849) (Open).
  - `cbrd_28653.sh`: TC가 deadlock을 우연에 맡겨서 간헐 실패하는 것으로 보인다. **추적하는 JIRA 이슈가 없다.**
- 분류: `new_bug_candidate`. `cbrd_28653.sh` 의 TC 문제가 새 이슈 후보이다. PR 결함은 찾지 못했다.
- `auto_rerun` 은 `false` 이다. 새 이슈 후보가 있고, `cbrd_28653.sh` 는 같은 엔진에서 통과한 기록이 없다.
- 한계: merge base와 tested base 모두 CI run이 없어서 정확한 기준선 비교는 하지 못했다. 판단은 이력, TC 소스, 코드 경로에 근거한다.
- 다음 조치: `cbrd_28653.sh` 의 이슈를 등록한다. 이 PR에서 고칠 것은 없다.

## CI 스냅샷

| Suite | CI 상태 | summary | 계획/실행 | 통과 | 실패 | 오류 | skip |
| --- | --- | --- | --- | --- | --- | --- | --- |
| `test_medium` | SUCCESS | validated | 975/975 | 975 | 0 | 0 | 0 |
| `test_sql` | SUCCESS | validated | 18448/18448 | 18448 | 0 | 0 | 0 |
| `test_shell` | FAILURE | validated | 4207/4177 | 4174 | 2 | 1 | 30 |
| `test_sql_by_cci` | SUCCESS | validated | 18448/18448 | 18448 | 0 | 0 | 0 |

네 suite 모두 위 run의 attempt 1이다. PR head에 `gha-ci: test_sql_by_cci` status가 있어서 이 suite를 포함했다.

## 증거 범위

- 수집기 `cubrid-ci 0.2.0 (53a117df9ff7, release)`. head 수집 2026-12-30T11:35:26Z. `collect` exit 0, `verify` exit 0, `report_mode` 는 `full`, `comparison_scope` 는 `none` 이다.
- 테스트된 엔진: merge `bf06fd251f` = head `f9764a9682` + develop `a97aa40004`. 네 suite의 shard가 모두 이 빌드를 썼다.
- testcase: `cubrid-testcases` merge `7ae9e01cf3` = `1964f2f4f3` + `9022cb29e3`, `cubrid-testcases-private-ex` merge `6147e3631f` = `ee772d5ba8` + `59a85ff863`. private-ex merge commit은 로컬에 없다. 실패한 TC 3건은 두 부모에서 blob이 같아서(`f7615e13c5`, `354efe94c3`, `dfc216e9f3`) 정확한 소스로 본다. testtools는 `50e74bdeab` 이다.

## 실패 목록

기준선 분류는 3건 모두 `uncomparable` 이다(기준선 없음).

| Testcase (shard) | 결과 | 관찰된 증상 | 분류 | PR 관계 | 신뢰도 |
| --- | --- | --- | --- | --- | --- |
| `shell/_40_guava/cbrd_28971/cases/cbrd_28971.sh` (14) | error | 판정 2: kill -9 뒤 재시작에서 `-97 unable to find log page 31 in log archives`, `-644`, cub_server core | 알려진 엔진 결함, flaky | `unlikely` | 높음 |
| `shell/_06_issues/_26_2h/cbrd_28634/cases/cbrd_28634.sh` (38) | failure | 판정 2: `runtime_memory.c bytes grew by 1048888 (limit 1000000)`. 질의 결과는 10회 모두 맞다 | 알려진 TC 문제, flaky | `unlikely` | 높음 |
| `shell/_06_issues/_26_2h/cbrd_28653/cases/cbrd_28653.sh` (10) | failure | 판정 2: `session B was never a deadlock victim in 40 iterations`. 판정 1, 3, 4, 5는 OK | 추적되지 않은 TC 문제, flaky 추정 | `unlikely` | 중간~높음 |

head 3 = 기준선 공통 0 + 추가 0 + 비교 불가 3. 기준선에만 있는 실패는 알 수 없다.

## 원인 분석

### PR이 바꾸는 경로

- `heap_create_internal ()` 이 힙을 만들 때 undo 로그 레코드 `RVHF_UNDO_CREATE_AUX_FILES` 를 하나 더 남긴다(`heap_file.c:6530`).
- 그 undo 함수 `heap_rv_undo_create_aux_files ()` 는 힙을 만든 작업이 undo될 때만 실행된다.
- `oos_bestspace_drop_file ()` 이 OOS 회수 상태도 지운다. 잠금, deadlock 감지, vacuum 복구, 메모리 할당 코드는 바꾸지 않는다.

### 1. `cbrd_28653.sh`: 세션 B가 한 번도 deadlock 희생자가 되지 않음

- **관찰**: TC는 세션 A(`insert`, `update statistics on all classes`)와 세션 B(`drop table`, `create table` 등)를 동시에 돌린다. 판정 2는 40회 중 한 번 이상 B가 희생자가 되어야 OK이다. TC는 deadlock을 강제로 만들지 않는다. TC 설명도 이 경우 "the test proves nothing; raise $iterations" 라고 적는다.
- **관찰**: 40회를 모두 돌았고 csql crash, 숨은 오류, 남은 serial은 없었다. 원래 결함(CBRD-28653, Closed)의 증상인 판정 1, 3, 4, 5의 NOK와 다르다.
- **관찰**: 같은 NOK가 이전 run 10개, 다른 PR 6개에서 나왔다(아래 이력). 그중 [#9629](https://github.com/CUBRID/cubrid/pull/9629) 는 `semantic_check.c` 만 바꾼다.
- **추론**: 두 세션의 실행 시점이 겹치지 않았거나 A만 희생자가 되어 판정 2가 실패했다. 엔진 오류의 증거는 없다.
- **추론**: B의 deadlock abort가 기록되지 않았으므로, 이 PR의 새 undo 함수가 그 abort에서 실행되어 결과를 바꿨을 수 없다. 남는 영향은 힙 생성 때 추가되는 로그 레코드 하나의 시간 차이뿐이다.
- **미확인**: A가 희생자였는지, deadlock이 아예 없었는지는 TC가 기록하지 않는다. 같은 엔진에서 통과한 기록과 PR 없이 실패한 기록도 없다. 2026-12-29T12:00Z 이후 134건 중 4건이 실패해 이전보다 잦지만, develop의 변경 때문인지는 확인하지 않았다.
- **반증 조건**: 같은 부하에서 `f9764a9682` 와 merge base를 반복 실행했을 때 PR 쪽만 희생자 수가 뚜렷이 줄어든다.
- **다음 조치**: TC 이슈를 등록한다. 희생자가 나올 때까지 시간 한도 안에서 반복하거나, 잠금 순서를 고정해 deadlock을 만들도록 고친다.

### 2. `cbrd_28971.sh`: 재시작 중 서버 중단

- **관찰**: 호출 순서는 `boot_restart_server` → `vacuum_boot` → `vacuum_data_load_and_recover` → `vacuum_recover_lost_block_data` → `logpb_fatal_error` 이다. 그 전에 `vacuum_collect_dropped_files_in_log` 가 로그 페이지 31을 읽다 실패했다. 스택과 페이지 번호가 CBRD-29318과 같다.
- **관찰**: 서버 로그에 `Log recovery is finished.` 가 먼저 찍혔다. 이 PR의 undo 함수가 실행될 수 있는 복구 단계는 이미 끝난 뒤이다.
- **추론**: CBRD-29318의 분석이 이 실패에도 맞는다. 재시작이 마지막 vacuum 블록 다음 블록의 첫 페이지(31)부터 읽는데, 이 DB의 로그는 2147483648에서 시작하므로 그 페이지가 없다.
- **미확인**: 이 run의 core는 열지 않았고, 마지막 블록 번호를 직접 확인하지 않았다.
- **반증 조건**: #9615를 포함한 엔진에서 같은 스택과 페이지 31이 다시 나온다.
- **다음 조치**: #9615 병합을 기다린다.

### 3. `cbrd_28634.sh`: 메모리 증가량이 한도를 조금 넘음

- **관찰**: 증가량 1,048,888바이트는 64 KiB 블록 16개에 312바이트를 더한 값이다. 다른 판정 8개는 OK이다. 고쳐진 원래 누수(CBRD-28634)는 56~109 MB였다.
- **추론**: CBRD-28848 뒤로 서버가 재사용하려고 남겨 둔 빈 메모리까지 TC가 증가량으로 센다(CUBRIDQA-1849의 추정).
- **미확인**: 늘어난 메모리가 실제로 재사용용인지는 TC가 기록하지 않는다.
- **반증 조건**: 반복 횟수를 늘렸을 때 증가량이 멈추지 않고 계속 커진다.
- **다음 조치**: CUBRIDQA-1849에서 판정 방식을 고친다.

## 기준선 비교

- PR head `f9764a9682`, target `develop` tip `a352115ccd`, merge base `a352115ccd24962720842bb8bbd7b80952689364` (2026-12-30T11:35:50Z 관측).
- `collect-base` exit 3. 네 suite 모두 `not_observed`, `baseline=unavailable` 이다. exact-commit status와 check run만 찾았으므로 run이 전혀 없었다는 증명은 아니다.
- tested base `a97aa40004` 도 `collect-commit` exit 3, 네 suite 모두 `not_observed` 이다.

## Testcase 이력

`cubrid-tcc 0.3.0`. run 52731282694의 `test_shell` 을 동기화한 뒤 `cubrid-tcc history <TC> --suite test_shell --json` 으로 조회했다. 3건 모두 `SEEN_BEFORE` 이다.

| Testcase | 이번 execution | 색인 기록 | 같은 엔진에서 실패와 통과를 확인한 짝 (실패 / 통과 execution) |
| --- | --- | --- | --- |
| `cbrd_28971.sh` | 571227 | PASS 984, 실패 136 | `9300f070dd` 456492/456562, `0a0b1632ba` 544471/545756, `55ea35bd92` 553843/553222, `702da825ba` 563518, 564105/564621, `14cfe1a3e5` 565093/565893, `24d74d8bef` 565146, 565894/565526 |
| `cbrd_28634.sh` | 571251 | PASS 2428, 실패 23 | `dac93fbaaf` 543675/550363, `04100958df` 555042/556252, `d315bd88ba` 555379/556497, `15bce478f7` 570107/569190 |
| `cbrd_28653.sh` | 571223 | PASS 2104, 실패 18 | 없음 |

위 짝의 JUnit을 직접 읽었다. `cbrd_28971` 실패는 모두 페이지 31 오류이고, `cbrd_28634` 실패의 증가량은 1,048,784~1,245,464바이트이다.

`cbrd_28653.sh` 에서 같은 NOK를 확인한 이전 run은 다음과 같다.

| PR | 엔진 | run | execution |
| --- | --- | --- | --- |
| #7837 | `e2c6a07e34`, `94b8d3f0b9`, `c0d8d5dc94`, `91bf837278` | 50416850499, 50432279881, 50441452006, 50468642537 | 442252, 442628, 442700, 443274 |
| #9492 | `63845f48b1` | 51424833766 | 493326 |
| #9517 | `831d6c5005` | 51565951415 | 517540 |
| #9540 | `4570e72fa7` | 52478385704, 52632165298 | 555794, 562257 |
| #9629 | `a23a9fc439` | 52689514566 | 566959 |
| #9642 | `c4070339e3` | 52714532215 | 570174 |

- 나머지 실패 run 3개는 증상이 달라서 뺐다. 48499198900과 49043486881은 원래 결함의 증상이고, 50366898171은 csql crash이다.
- #9540은 같은 엔진에서 두 번 모두 실패했다. 따라서 이 TC의 flaky 판단은 다른 PR과 엔진의 이력에 근거한 추정이다.
- 색인의 실패 건수는 같은 run을 두 번 센 기록을 포함한다. Chronicle의 `testcase_sha` 는 이번 execution에서 비어 있다.
- `cubrid-tcr` 는 2026-12-24~12-30 구간의 동기화를 제안했다. 실행하지 않았으므로 색인 건수는 하한이다.
- `cubrid-tc-health` 캐시 스냅샷은 `cbrd_28971` 과 `cbrd_28634` 를 strict flaky, `cbrd_28653` 을 lax flaky로 분류한다(14일 실패율 12.0%, 1.4%, 0.8%).

## 중복 이슈 확인

- `cbrd_28653`: `cubrid-jira-dup candidate-find --json` 의 후보 20건 중 이 TC나 증상을 다루는 이슈는 없다. 이 도구는 CUBRIDQA를 색인하지 않으므로 JQL로 `cbrd_28653`, `28653`, 증상 문구를 따로 찾았다. 나온 것은 Closed인 원래 이슈 CBRD-28653뿐이다.
- `cbrd_28971`, `cbrd_28634`: `cubrid-tcr` 에 연결된 CBRD-29318(Develop)과 CUBRIDQA-1849(Open)의 상태를 JIRA에서 확인했다.

## Rerun 판단

- `/run rerun 52731282694` 을 막는 조건은 없다. 실행되지 않은 케이스 0건, `rerun_short=0`, `rerun_gone=0` 이고, 수집한 증거에 `held` 파일이 없으며, PR head도 그대로이다.
- 그래도 `auto_rerun` 은 `false` 이다. 승인된 `cubrid-tcr` `known` 규칙이 3건 모두 없고, `cbrd_28653.sh` 는 새 이슈 후보이다.
- rerun의 실익도 적다. `cbrd_28971.sh` 는 2026-12-29T12:00Z 이후 139건 중 81건이 실패했다. rerun은 source run의 base를 유지하므로 #9615가 병합되어도 그 수정이 들어가지 않는다.

## cubrid-tcr 기록

- `check --ci-attempt --record`: 3건 모두 `no_match` (승인된 규칙 없음). `cbrd_28971` 과 `cbrd_28634` 는 기존 signature에 기록했다.
- 새 signature: `cbrd-28653-no-deadlock-victim`. 다시 `check --record` 를 실행해 이번 실패를 기록했다.
- 새 note: `cbrd_28653.sh` 에 증상, 확인한 이력, 이슈가 없다는 사실을 남겼다. 그 뒤 `cubrid-tc-health refresh --wait` 가 끝났다.
- 제안하는 규칙(승인 필요, 등록하지 않음): `cbrd28971-restart-log-page-31-not-in-archives` 를 CBRD-29318로, `cbrd-28634-rtmem-growth-over-1mb` 를 CUBRIDQA-1849로 추적하는 `known` 규칙. `cbrd-28653-no-deadlock-victim` 규칙은 이슈를 등록한 뒤 제안한다.

## 조치 (우선순위)

1. `cbrd_28653.sh` 판정 2의 TC 이슈를 등록하고 `cubrid-tcr` 에 연결한다.
2. #9615(CBRD-29318)를 병합한다. 서버 core이고 실패율이 가장 높다.
3. CUBRIDQA-1849에서 `cbrd_28634.sh` 의 판정을 고친다.
4. 위 `known` 규칙의 승인 여부를 정한다.

기존 실패라는 사실이 PR의 CI 요구사항을 면제하지는 않는다.

## 증거 파일

- head: `~/.local/share/cubrid-ci-data/github-actions/CUBRID-cubrid/pr-9654/f9764a9682d7add3e7dced97ad5e40c7c01292f3/`, 관측 `observations/20261230T113526.008611574Z-885358-0`
- suite: 위 경로의 `providers/github-actions/runs/52731282694/attempts/1/{test_medium,test_shell,test_sql,test_sql_by_cci}/`
- 기준선 시도: `~/.local/share/cubrid-ci-data/github-actions/CUBRID-cubrid/commits/a352115ccd24962720842bb8bbd7b80952689364/observations/20261230T113658.839451802Z-913601-0`
- tested base 시도: `~/.local/share/cubrid-ci-data/github-actions/CUBRID-cubrid/commits/a97aa4000413b996eb94d2fa67ab6ee54ec2c8fc/observations/20261230T113702.371520276Z-995948-0`
