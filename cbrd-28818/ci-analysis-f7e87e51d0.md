# CBRD-28818 / PR #9436 CI 분석 (head `f7e87e51d0`, run 51294795185)

> **이 스냅샷으로는 회귀 여부나 근본 원인을 결론 내릴 수 없다.** `test_sql` 증거가 검증되지 않았고 merge base와 tested base에는 수집된 CI run이 없다. `report_mode` 는 `warning` 이다. 실패 목록은 검증된 `test_shell` summary에서 읽었고, 원인 설명은 모두 가설이다.

## 요약

- 대상: [CUBRID/cubrid#9436](https://github.com/CUBRID/cubrid/pull/9436) `[CBRD-28818] Fix release build failures with GCC 8, 11 and 14`. head `f7e87e51d0bae792cb8824a4cb0978e31f19ad4c`, run [51294795185](https://github.com/CUBRID/cubrid/actions/runs/51294795185) attempt 1, cubrid-ci-watch 요청 344. 분석일 2026-12-23 (Asia/Seoul).
- CI에서 빨간 suite는 `test_shell` 하나이고 실패는 2건이다. 둘 다 PR과의 관계를 `unlikely` 로 본다.
  - `cbrd_28270.sh`: 이미 [CBRD-29295](https://jira.cubrid.org/browse/CBRD-29295)가 추적하는 간헐 실패와 증상이 같다.
  - `bug_bts_12003.sh`: broker 포트 55512를 다른 소켓이 쓰고 있어 `broker2` 가 뜨지 못했다. 이 증상의 이전 기록과 기존 이슈를 찾지 못했다. 새 이슈 후보이다.
- [이전 분석](ci-analysis.md)의 실패 TC 3개(`cbrd_28247.sql`, `cbrd_29127.sh`, `cbrd_27594.sh`)는 이번 run에서 모두 통과했다.
- 다음 조치: `/run rerun 51294795185` 는 가능하다. 다만 `bug_bts_12003.sh` 의 이력이 이번 증상을 설명하지 못하므로 자동으로 실행하지 않고 사람이 결정한다.

## CI 스냅샷

| Suite | CI 상태 | 수집 상태 | summary | 계획/실행 | 통과 | 실패 | 오류 | skip |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| `test_medium` | SUCCESS | completed | validated | 975/975 | 975 | 0 | 0 | 0 |
| `test_sql` | SUCCESS | `collection_failed` | absent | – | – | – | – | – |
| `test_shell` | FAILURE | completed | validated | 4022/3992 | 3990 | 2 | 0 | 30 |
| `test_sql_by_cci` | SUCCESS | completed | validated | 18302/18302 | 18302 | 0 | 0 | 0 |

debug와 release 빌드는 SUCCESS이다. PR head에 `gha-ci: test_sql_by_cci` status가 있어서 이 suite를 포함했다.

## 증거 범위와 한계

- 수집기 `cubrid-ci 0.2.0 (86a083ee9cb2, release)`. `collect` exit 4, `verify` exit 3: `identity=established`, `observation=incomplete`, `manifest=validated`, `requested_summaries=partial`. 수집 시각은 2026-12-23T10:49:27Z이다.
- acquisition ledger: `test_medium` 1개, `test_shell` 50개, `test_sql_by_cci` 10개 shard가 모두 `retained` 이다. `test_sql` shard는 이 관측의 ledger에 없으므로 상태를 알 수 없다. binary budget은 536870912 bytes 중 0 bytes를 썼다.
- `test_sql` 진단은 두 가지이다.
  - 이 분석의 관측: `immutable evidence already exists with different content`. 약 1분 앞서 다른 프로세스가 저장한 `test_sql/raw/github/collect.log` 와 내용이 다르다고 수집기가 거부했다. 내용이 달라진 이유는 확인하지 못했다. 저장된 증거는 고치거나 지우지 않았다.
  - 앞선 관측(10:48:19Z): `shard 01 JUnit omits 18 testcases that summary_info reports`. [CUBRIDQA-1693](https://jira.cubrid.org/browse/CUBRIDQA-1693) 증상이며, 수정 PR [cubrid-testtools#793](https://github.com/CUBRID/cubrid-testtools/pull/793) 은 OPEN이다.
  - 검증되지 않은 관찰: 저장된 raw의 `verdict` 는 `pass` 이고 JUnit 18284건에 실패가 없다. suite 판정으로 쓰지 않는다.
- 테스트된 엔진: merge `b7d7f41af0` = head `f7e87e51d0` + develop `5d86d4e3a3`.
- testcase: `cubrid-testcases-private-ex` merge `5c86fcbc79` = `1b837cd7c7` + `4fc0e32a8e`, `cubrid-testcases` merge `bc769f2a98` = `dce127d5e5` + `bebd9d6213`. 실패한 두 shell TC의 디렉터리 트리는 두 부모에서 같으므로 정확한 소스로 본다. testtools는 `6c35bb21a7` 이다.

## 실패 목록 (검증된 suite)

기준선이 없으므로 기준선 분류는 2건 모두 `uncomparable` 이다. head에만 있는 실패, 공통 실패, 기준선에만 있는 실패는 셀 수 없다.

| Suite | Testcase (shard) | 결과 | 관찰된 증상 | `cubrid-tcr` | PR 관계 | 신뢰도 |
| --- | --- | --- | --- | --- | --- | --- |
| `test_shell` | `shell/_40_guava/cbrd_28270/cases/cbrd_28270.sh` (36) | failure | 19개 판정 중 6번만 NOK. busy 세션이 `11 10 10 10` 에서 `10 11 10 10` 으로 바뀌었다 | `no_match` (규칙 없음, signature는 일치) | `unlikely` | 높음 |
| `test_shell` | `shell/_06_issues/_13_2h/bug_bts_12003/cases/bug_bts_12003.sh` (45) | failure | 18개 판정 중 8번만 NOK. `broker2:  (OS error code = 98, Address already in use)` 뒤에 `cubrid broker is not running.` | `no_match` | `unlikely` | 중간 |

## 관찰과 가설

### 1. `cbrd_28270.sh`: busy 세션 하나가 다른 worker로 옮겨진다

- 관찰: 증상이 signature `cbrd28270-s1-busy-sessions-per-worker-changed` 와 같다. 서버 재시작, 질의 중단, 다른 NOK는 없다.
- 관찰: Chronicle에 FAIL 372건, PASS 1597건이 있다. 42개 엔진 커밋에서는 PASS와 FAIL이 모두 나왔다. 최근 다른 run의 실패 8건을 열어 보니 모두 판정 6의 같은 문구였다.
- 관찰: PR diff에는 `src/connection` 변경이 없다. `thread_manager.cpp` 에서는 배열 크기의 형 변환과 assert만 바뀌었다.
- 가설: CBRD-29295가 추적하는 간헐 실패이다. 엔진 동작과 TC 기대값 중 어느 쪽을 고칠지는 그 이슈에서 정한다.
- 반증 조건: 이 PR의 head에서만 실패율이 눈에 띄게 높거나, 판정 6이 아닌 판정이 함께 실패한다.

### 2. `bug_bts_12003.sh`: broker 포트 55512를 이미 다른 소켓이 쓰고 있다

- 관찰: 시나리오 3은 `broker1`(55511)과 `broker2`(55512)를 띄운다. `cubrid broker start` 가 두 번 모두 `broker2` 의 errno 98로 실패했다. broker가 떠 있지 않으므로 이어진 `cubrid broker stop` 이 실패해 8번이 NOK가 되었다. 7번은 시작 실패를 기대하는 판정이라 OK로 나왔다.
- 관찰: `src/broker/broker.c` 의 `init_env()` 는 `SO_REUSEADDR` 를 켜고 `bind()` 한다. 이 PR은 `broker.c` 를 바꾸지 않는다. 같은 디렉터리에서 바꾼 것은 `broker_admin_pub.c` 의 `getid` 출력, `broker_monitor.c` 의 `calloc` 인자 순서, `cas_log.c` 의 scratch 경로 길이이다.
- 관찰: tested base에만 있는 커밋은 `5d86d4e3a3` ([#9400](https://github.com/CUBRID/cubrid/pull/9400)) 하나이고, `broker_monitor.c` 의 상태 출력만 바꾼다.
- 가설: 55512가 Linux 기본 임시 포트 범위(32768~60999) 안에 있어, 같은 컨테이너의 나가는 연결이 이 포트를 잠시 썼다. 시나리오 3 동안에도 DB 서버는 떠 있다.
- 모르는 것: 포트를 잡고 있던 프로세스와 runner의 `ip_local_port_range` 값. 로그에 남아 있지 않다.
- 반증 조건: runner의 임시 포트 범위에 55512가 없거나, 실패 시점의 `ss -tanp` 에서 남아 있는 broker가 55512를 listen한다.
- 다음 조치: TC가 실패할 때 `ss -tanp` 를 남기게 하거나, 임시 포트 범위 밖의 포트를 쓰게 한다.

### 중복 확인

`bug_bts_12003.sh` 증상으로 `cubrid-jira-dup candidate-find --json` 을 실행했다. 이 TC를 다루는 이슈는 상위 12개 후보에 없었다. [CBRD-28592](https://jira.cubrid.org/browse/CBRD-28592)(`cbrd_26896_b.sh`, 전용 포트 474xx가 이미 사용 중)는 증상이 비슷하지만 다른 TC이다. 같은 원인인지는 확인하지 못했다.

## 기준선

- PR head `f7e87e51d0`, target `develop` 과 merge base는 `637375a93c` 이다(2026-12-23T10:49:27Z 관측). `collect-base` exit 3, 네 suite 모두 `not_observed`, `baseline=unavailable`.
- tested base `5d86d4e3a3` 는 merge base보다 한 커밋 앞선다. `collect-commit` 도 네 suite 모두 `not_observed` 이다.
- exact-commit status와 check run만 찾았으므로, run이 전혀 없었다는 증명은 아니다.

## Testcase 이력

`cubrid-tcc 0.3.0`. run 51294795185의 `test_shell` 을 동기화한 뒤 `history` 로 조회했다. 두 TC 모두 `SEEN_BEFORE` 이다.

| Testcase | 이번 execution | FAIL / PASS 기록 | 이전 실패의 증상 |
| --- | --- | --- | --- |
| `cbrd_28270.sh` | 481767 | 372 / 1597 | 열어 본 8건 모두 이번과 같다 |
| `bug_bts_12003.sh` | 481776 | 8 / 3795 | 이번과 다르다 |

- `bug_bts_12003.sh` 의 이전 실패는 모두 PR #7837의 run 4개(50366898171, 50416850499, 50432279881, 50441452006)이다. JUnit에서 5번과 15~18번 NOK, `failed to initialize appl server shared memory` 를 확인했다. 이번 증상의 flaky 근거로 쓸 수 없다.
- 기록 수는 execution 기준이라 한 run이 두 번 들어간 경우가 있다. Chronicle에는 testcase SHA가 비어 있어, 같은 엔진의 PASS와 FAIL이 같은 TC였는지는 이 조회로 확인하지 못했다.
- `cubrid-tcr` 은 2026-12-11 ~ 2026-12-23 shell 구간의 추가 동기화를 권했다. 실행하지 않았다.
- `cubrid-tc-health` 캐시 스냅샷은 2건 모두 PR과 무관하다고 본다. `cbrd_28270.sh` 는 strict flaky, `bug_bts_12003.sh` 는 lax flaky로 분류한다. 뒤의 분류는 증상을 구분하지 않은 횟수이다.

## Rerun 판단

- `split.meta` 는 네 suite 모두 `rerun_short=0` 이고 `held` 파일은 없다. PR head도 그대로이므로 `/run rerun 51294795185` 를 막는 조건은 찾지 못했다.
- 자동 rerun은 하지 않는다. `bug_bts_12003.sh` 에는 `known` 규칙도, 같은 증상의 flaky 이력도 없고, 새 이슈 후보이다.
- rerun은 실패한 두 TC만 다시 실행한다. `cbrd_28270.sh` 는 간헐 실패가 잦으므로 다시 실패할 수 있다.

## cubrid-tcr 기록

- `bug_bts_12003.sh` 에 note 1건을 추가했다. 한 번만 관찰한 증상이라 signature는 만들지 않았다.
- `check --ci-attempt --record` 로 `cbrd_28270.sh` 의 이번 실패를 기존 signature와 연결했다.
- 제안하는 `known` 규칙(승인 전, 등록하지 않음): signature `cbrd28270-s1-busy-sessions-per-worker-changed`, 이슈 CBRD-29295. 승인하면 이후 같은 실패를 `known` 으로 판정한다.
- `cubrid-tc-health refresh --wait` 는 100초 안에 끝나지 않았다. 대시보드 반영은 확인하지 않았다.

## 조치 (우선순위)

1. `/run rerun 51294795185` 실행 여부를 정한다. 두 TC가 통과하는지 확인한다.
2. `bug_bts_12003.sh` 의 포트 충돌을 새 `[TC][flaky]` 이슈로 등록할지 정한다. 관찰은 한 번뿐이다.
3. CBRD-29295에 대한 `known` 규칙을 승인할지 정한다.
4. 수집기의 `test_sql` 검증은 cubrid-testtools#793 반영 뒤에 가능하다.

PR과 무관해 보인다는 사실이 PR의 CI 요구사항을 면제하지는 않는다.

## 증거 파일

- head: `~/.local/share/cubrid-ci-data/github-actions/CUBRID-cubrid/pr-9436/f7e87e51d0bae792cb8824a4cb0978e31f19ad4c/`, 관측 `observations/20261223T104921.824810741Z-1936874-0`, 앞선 관측 `observations/20261223T104805.272797793Z-1887230-0`
- suite: 위 경로의 `providers/github-actions/runs/51294795185/attempts/1/{test_medium,test_shell,test_sql,test_sql_by_cci}/`
- merge base 시도: `~/.local/share/cubrid-ci-data/github-actions/CUBRID-cubrid/commits/637375a93ca788a2aeae93dfd77fd6b49ae00e86/observations/20261223T104941.781505267Z-1946155-0`
- tested base 시도: `~/.local/share/cubrid-ci-data/github-actions/CUBRID-cubrid/commits/5d86d4e3a3b9eae79ed458eca6377064eff3c9bb/`
- Chronicle 증거: `bug_bts_12003.sh` 의 이전 실패 execution 441889, 442272, 442641, 442670과 `cbrd_28270.sh` 의 비교 execution 475816, 475999, 476191, 477214, 477339, 477750, 478835, 481242의 JUnit
