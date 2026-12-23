# CBRD-28818 / PR #9436 CI 분석 (head `ba41e7c96a`, run 51249035995)

> **이 스냅샷으로는 회귀 여부나 근본 원인을 결론 내릴 수 없다.** `test_sql` 수집이 testtools 결함(CUBRIDQA-1693)으로 `collection_failed` 가 되었고, merge base와 tested base에는 수집된 CI run이 없다. `report_mode` 는 `warning` 이다. 실패 목록은 검증된 `test_shell`, `test_sql_by_cci` summary에서 읽었다. 원인 설명은 모두 가설이다.

## 요약

- 대상: [CUBRID/cubrid#9436](https://github.com/CUBRID/cubrid/pull/9436) `[CBRD-28818] Fix release build failures with GCC 8, 11 and 14`. head `ba41e7c96a78a8932b544b80a36a169d134cfdb2`, run [51249035995](https://github.com/CUBRID/cubrid/actions/runs/51249035995) attempt 1, cubrid-ci-watch 요청 320. 분석일 2026-12-23 (Asia/Seoul).
- 검증된 실패는 3건이다(`test_shell` 2, `test_sql_by_cci` 1). 셋 다 TC 기대값이 엔진보다 낡은 상태와 맞는다. PR과의 관계는 모두 `unlikely` 로 본다.
- 세 TC의 수정은 이 run이 TC 커밋을 고른 뒤에 모두 병합되었다: [cubrid-testcases#5328](https://github.com/CUBRID/cubrid-testcases/pull/5328), [cubrid-testcases-private-ex#6080](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/6080), [#6048](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/6048).
- 다음 조치: 새 `/run all` 을 실행한다. `/run rerun 51249035995` 는 source run의 낡은 TC 커밋을 다시 쓰므로 같은 실패가 예상된다.

## CI 스냅샷

| Suite | CI 상태 | 수집 상태 | summary | 계획/실행 | 통과 | 실패 | 오류 | skip |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| `test_medium` | SUCCESS | completed | validated | 975/975 | 975 | 0 | 0 | 0 |
| `test_sql` | FAILURE | `collection_failed` | absent | – | – | – | – | – |
| `test_shell` | FAILURE | completed | validated | 4027/3997 | 3995 | 2 | 0 | 30 |
| `test_sql_by_cci` | FAILURE | completed | validated | 18297/18297 | 18296 | 1 | 0 | 0 |

PR head에 `gha-ci: test_sql_by_cci` status가 있어서 이 suite를 포함했다. debug와 release 빌드, `Check TC PRs` 는 모두 SUCCESS이다.

## 증거 범위와 한계

- 수집기 `cubrid-ci 0.2.0 (86a083ee9cb2, release)`. `collect` exit 4, `verify` exit 3: `identity=established`, `observation=incomplete`, `manifest=validated`, `requested_summaries=partial`. 수집 시각은 2026-12-23T05:46:07Z이다.
- acquisition ledger: 요청한 shard 71개(`test_medium` 1, `test_shell` 50, `test_sql` 10, `test_sql_by_cci` 10)가 모두 `retained` 이다. `failed` 와 `not_attempted` 는 없다. binary budget은 536870912 bytes 중 0 bytes를 썼다.
- `test_sql` 진단: `result identity mismatch: shard 01 JUnit omits 18 testcases that summary_info reports (summary_info 3561/0/0, JUnit 3543/0/0 passed/failed/skipped)`. 빠진 18건은 모두 `sql/_05_plcsql/_01_testspec/_05_bug_fix/` 아래에 있다. [CUBRIDQA-1693](https://jira.cubrid.org/browse/CUBRIDQA-1693) 증상이며, 수정 PR [cubrid-testtools#793](https://github.com/CUBRID/cubrid-testtools/pull/793) 은 OPEN이다.
- 검증되지 않은 관찰: `test_sql` 의 raw `failed.list` 에는 `cbrd_28247.sql` (shard 03) 하나만 있다. raw JUnit의 바뀐 줄은 `test_sql_by_cci` 와 같다. suite 판정으로 쓰지 않는다.
- 테스트된 엔진: merge `4c7d7f8885` = head `ba41e7c96a` + develop `2de4ff14a9`.
- testcase: `cubrid-testcases` merge `8612664d81` = `603b49ade3` + `8e8bb504aa`, `cubrid-testcases-private-ex` merge `5bed04e920` = `c8b341920e` + `bb3733845f`. merge commit은 로컬에 없다. `cbrd_28247` 의 case와 answer, shell TC 두 디렉터리의 트리는 두 부모에서 같으므로 정확한 소스로 본다. testtools는 `6c35bb21a7` 이다.

## 실패 목록 (검증된 suite)

기준선이 없으므로 기준선 분류는 3건 모두 `uncomparable` 이다. head에만 있는 실패, 공통 실패, 기준선에만 있는 실패는 셀 수 없다.

| Suite | Testcase (shard) | 결과 | 관찰된 증상 | `cubrid-tcr` | PR 관계 | 신뢰도 |
| --- | --- | --- | --- | --- | --- | --- |
| `test_sql_by_cci` | `sql/_13_issues/_26_2h/cases/cbrd_28247.sql` (03) | failure | trace가 `groups (est.)` 대신 `hash merge: no (no leftovers)` 를 출력하고, 일부 SCAN 줄에 `(batch pages: ...)` 나 `(batch skipped: ...)` 가 붙는다 | `known_job` | `unlikely` | 높음 |
| `test_shell` | `shell/_06_issues/_26_2h/cbrd_29127/cases/cbrd_29127.sh` (16) | failure | check 1 NOK. 6개 행을 출력했고 trace는 `(batch skipped: no vectorizable filter term)` 이다 | `no_match` | `unlikely` | 높음 |
| `test_shell` | `shell/_06_issues/_26_2h/cbrd_27594/cases/cbrd_27594.sh` (40) | failure | 11개 확인 중 7개 NOK. `temp scan: serial`, answer는 `N workers` | `no_match` | `unlikely` | 높음 |

PR diff의 `+`/`-` 줄에는 batch, hash merge, temp scan, `parallel_scan` 관련 문구가 없다. 다만 이 PR은 `src/query`, `src/optimizer`, `src/storage` 의 9개 파일도 조금씩 고치므로, 관계를 `unlikely` 보다 강하게 말하지 않는다.

## 관찰과 가설

### 1. CBRD-28184의 새 trace 형식과 TC 기대값 불일치 (2건)

- 관찰: `1281bf66c3` ([#8630](https://github.com/CUBRID/cubrid/pull/8630), [CBRD-28184](https://jira.cubrid.org/browse/CBRD-28184))가 trace 형식을 바꿨다. merge base와 tested base에 모두 들어 있다.
- `cbrd_28247.sql`
  - 관찰: 옛 문구 `groups (est.)` 는 answer의 `381f707c16` 판에 0줄, `e2dbc5c4dd` ([#4951](https://github.com/CUBRID/cubrid-testcases/pull/4951), 2026-12-23T02:54Z) 판에 13줄 있다. 이 run은 13줄이 있는 판을 썼다.
  - 관찰: #5328이 answer에서 바꾼 줄의 종류와 개수는 이 run의 `test_sql_by_cci` 차이와 정확히 같다. raw `test_sql` 차이와도 같다.
  - 가설: #4951이 옛 형식의 기대값을 다시 넣었고, #5328이 이를 고쳤다.
- `cbrd_29127.sh`
  - 관찰: check 1은 trace에서 `(batch: no` 를 찾지만, 엔진은 `(batch skipped: ...` 를 출력한다. #6080이 이 grep과 `readrows_of` 를 고쳤다.
  - 관찰: 색인된 develop run 10개는 `1281bf66c3` 이 없으면 모두 PASS(5개), 있으면 모두 FAIL(5개)이다. `1281bf66c3` run의 증거에서 같은 문구를 확인했다.
  - 영향: check 1에서 끝나므로 CBRD-29127의 서버 중단을 확인하는 check 2~9는 이 PR에서 실행되지 않았다.
- 반증 조건: 수정된 TC를 쓴 새 run에서도 같은 TC가 실패한다.

### 2. `cbrd_27594.sh`: CTE temp scan이 serial (1건)

- 관찰: 색인된 develop run 35개는 `35539beeb5` ([#9218](https://github.com/CUBRID/cubrid/pull/9218), [CBRD-28842](https://jira.cubrid.org/browse/CBRD-28842))가 없으면 PASS(1개), 있으면 모두 FAIL(34개)이다. develop `811988815f` run의 증거에서 같은 증상을 확인했다.
- 가설: #6048의 설명대로, 엔진이 읽지 않는 CTE 컬럼을 계산하지 않게 되어 CTE 결과가 병렬 스캔 기준보다 작아졌다. #6048은 CTE에 `no_merge` 를 붙여 크기를 되돌린다. 이번 분석에서 재현하지는 않았다.
- 반증 조건: #6048이 들어간 새 run에서도 `temp scan: serial` 이 나온다.

### 중복 확인

`cubrid-jira-dup candidate-find --json` 을 세 증상으로 실행했다. 같은 TC 불일치를 다루는 별도 이슈는 상위 후보에 없었다. 원인으로 보이는 CBRD-28184(Resolved)와 TC의 원 이슈 CBRD-29127, CBRD-27594가 나왔다. 수정이 이미 병합되었으므로 새 이슈 후보로 올리지 않는다.

## 기준선

- PR head `ba41e7c96a`, target `develop` 과 merge base는 `0669e05cb1` 이다(2026-12-23T05:46:14Z 관측). `collect-base` exit 3, 네 suite 모두 `not_observed`, `baseline=unavailable`.
- tested base `2de4ff14a9` 는 merge base보다 한 커밋([#9300](https://github.com/CUBRID/cubrid/pull/9300)) 앞선다. `collect-commit` 도 네 suite 모두 `not_observed` 이다.
- exact-commit status와 check run만 찾았으므로, run이 전혀 없었다는 증명은 아니다.

## Testcase 이력

`cubrid-tcc 0.3.0`. run 51249035995의 `test_medium`, `test_shell`, `test_sql` 을 동기화한 뒤 `history` 로 조회했다. 세 TC 모두 `SEEN_BEFORE` 이다.

| Testcase | 이번 execution | 2026-12-21 이후 FAIL이 기록된 다른 PR 수 |
| --- | --- | --- |
| `cbrd_28247.sql` | 474035 | 14 |
| `cbrd_29127.sh` | 473998 | 33 |
| `cbrd_27594.sh` | 474022 | 104 |

- 한계: Chronicle은 `test_sql_by_cci` 를 수집하지 않는다. `cbrd_28247.sql` 의 이력은 별개의 실행인 `test_sql` 기록이다. 다른 PR의 이 기록에서 확인한 execution 3개(473264, 473335, 473396)에는 JUnit이 남아 있지 않아 증상이 같은지는 확인하지 못했다.
- `cubrid-tcr` 은 2026-12-11 ~ 2026-12-23 shell 구간의 추가 동기화를 권했다. 실행하지 않았다.
- `cubrid-tc-health` 캐시 스냅샷은 3건을 모두 PR과 무관하다고 본다. `cbrd_28247.sql` 과 `cbrd_27594.sh` 를 strict flaky로 분류하지만, 위 관찰은 엔진과 TC 커밋에 따라 결과가 갈리는 모양이므로 flaky로 보지 않는다.

## Rerun 판단

자동 rerun은 하지 않는다.

- `split.meta` 는 네 suite 모두 `rerun_short=0` 이고 `held` 파일은 없다. 모든 shard가 실행되었다.
- `gha-ci.yml` (`2de4ff14a9`)은 rerun에서 source run의 엔진 base, TC 커밋, CTP 커밋을 다시 쓴다. 이 run의 TC base `8e8bb504aa`, `bb3733845f` 에는 세 수정이 없다. tested base의 TC pin 행도 이 두 커밋에서 `final` 이다.
- `known` 규칙에 맞는 실패가 없다(shell 2건 `no_match`, `test_sql_by_cci` 1건 `known_job`).
- 새 `/run` 은 현재 develop을 merge한다. 관측 당시 develop `154f8f4736` 의 pin 행(`3f69b73d4e`, `25ec28e000`)에는 세 수정이 모두 들어 있다.

## cubrid-tcr 기록

- signature `cbrd28247-groupby-hash-merge-text` 와 link `cbrd_28247.sql` → CBRD-28184 (`suspected`)를 추가했다.
- note 3건을 추가했다. 실패 TC마다 병합된 수정과 rerun의 한계를 적었다.
- `check --ci-attempt --record` 로 shell 2건을 기존 signature와 연결했다. `test_sql_by_cci` 는 Chronicle suite가 없어 연결하지 못했다.
- 제안하는 `known` 규칙은 없다. 세 수정이 모두 병합되었다.
- `cubrid-tc-health refresh --wait` 는 90초 안에 끝나지 않았다. 대시보드 반영은 확인하지 않았다.

## 조치 (우선순위)

1. PR #9436에 새 `/run all` 을 실행하고 세 TC가 통과하는지 확인한다. 이때 `cbrd_29127.sh` 의 check 2~9도 처음으로 실행된다.
2. 새 run에서 셋 중 하나라도 실패하면 위 가설을 버리고 다시 분석한다.
3. 수집기의 `test_sql` 검증은 cubrid-testtools#793 반영 뒤에 가능하다.

기존 실패라는 사실이 PR의 CI 요구사항을 면제하지는 않는다.

## 증거 파일

- head: `~/.local/share/cubrid-ci-data/github-actions/CUBRID-cubrid/pr-9436/ba41e7c96a78a8932b544b80a36a169d134cfdb2/`, 관측 `observations/20261223T054551.710508567Z-291569-0`
- suite: 위 경로의 `providers/github-actions/runs/51249035995/attempts/1/{test_medium,test_shell,test_sql,test_sql_by_cci}/`
- merge base 시도: `~/.local/share/cubrid-ci-data/github-actions/CUBRID-cubrid/commits/0669e05cb19e23dfc9ef05b59f1c91d8c1c12ee6/observations/20261223T054729.176265399Z-320847-0`
- tested base 시도: `~/.local/share/cubrid-ci-data/github-actions/CUBRID-cubrid/commits/2de4ff14a9f07813e987ecb24be54d41c55be6f9/observations/20261223T054743.024750705Z-409833-0`
- Chronicle 증거: execution 469425 (`1281bf66c3`, `cbrd_29127.sh`), 470270 (`811988815f`, `cbrd_27594.sh`)의 `test-results/linux_shell_64bit_optdebug.xml`
