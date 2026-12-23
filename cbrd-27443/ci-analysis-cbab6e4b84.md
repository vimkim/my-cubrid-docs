# CBRD-27443 / PR #8094 CI 분석 (head `cbab6e4b84`, run 51252138788)

> **이 스냅샷으로는 회귀 여부나 근본 원인을 결론 내릴 수 없다.** `test_sql` 수집이 testtools 결함(CUBRIDQA-1693 증상)으로 `collection_failed` 가 되어 `report_mode` 는 `warning` 이다. 실패 목록은 검증된 `test_shell`, `test_sql_by_cci` summary에서 읽었다. 원인 설명은 모두 가설이다.

## 요약

- 대상: [CUBRID/cubrid#8094](https://github.com/CUBRID/cubrid/pull/8094) `[CBRD-27443] Fix inherited descriptors in background service lifecycles` (Draft). head `cbab6e4b841ba3bf9840c701b6c89c2ecca686c3`, run [51252138788](https://github.com/CUBRID/cubrid/actions/runs/51252138788) attempt 1, cubrid-ci-watch 요청 322. 분석일 2026-12-23 (Asia/Seoul).
- 검증된 실패는 3건이다(`test_shell` 2, `test_sql_by_cci` 1). 셋 다 TC 기대값이 develop 엔진보다 낡은 상태와 맞는다. PR과의 관계는 모두 `unlikely` 로 본다.
- 세 TC의 수정은 이 run이 TC base를 고른 뒤에 모두 병합되었다: [cubrid-testcases#5328](https://github.com/CUBRID/cubrid-testcases/pull/5328), [cubrid-testcases-private-ex#6080](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/6080), [#6048](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/6048).
- 다음 조치: 새 `/run all` 을 실행한다. `/run rerun 51252138788` 은 낡은 TC base를 다시 쓰므로 같은 실패가 예상된다.
- 이 PR이 추가하거나 고친 shell TC 7개는 이 run에서 모두 통과했다.

## CI 스냅샷

| Suite | CI 상태 | 수집 상태 | summary | 계획/실행 | 통과 | 실패 | 오류 | skip |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| `test_medium` | SUCCESS | completed | validated | 975/975 | 975 | 0 | 0 | 0 |
| `test_sql` | FAILURE | `collection_failed` | absent | – | – | – | – | – |
| `test_shell` | FAILURE | completed | validated | 4033/4003 | 4001 | 2 | 0 | 30 |
| `test_sql_by_cci` | FAILURE | completed | validated | 18298/18298 | 18297 | 1 | 0 | 0 |

PR head에 `gha-ci: test_sql_by_cci` status가 있어서 이 suite를 포함했다. debug와 release 빌드, `Check TC PRs`, `code-style`, `cppcheck` 는 SUCCESS이다.

## 증거 범위와 한계

- 수집기 `cubrid-ci 0.2.0 (86a083ee9cb2, release)`. `collect` exit 4, `verify` exit 3: `identity=established`, `observation=incomplete`, `manifest=validated`, `requested_summaries=partial`. 수집 시각은 2026-12-23T05:49:54Z이다.
- acquisition: 요청한 shard 71개(`test_medium` 1, `test_shell` 50, `test_sql` 10, `test_sql_by_cci` 10)의 원본과 `shard.done` 이 모두 남아 있다. binary budget은 536870912 bytes 중 0 bytes를 썼다.
- `test_sql` 진단: `result identity mismatch: shard 01 JUnit omits 18 testcases that summary_info reports (summary_info 3561/0/0, JUnit 3543/0/0 passed/failed/skipped)`. 빠진 18건은 모두 `sql/_05_plcsql/_01_testspec/_05_bug_fix/` 아래에 있다. [CUBRIDQA-1693](https://jira.cubrid.org/browse/CUBRIDQA-1693) 증상이다.
- 검증되지 않은 관찰: `test_sql` 의 raw `failed.list` 와 raw JUnit에는 실패가 `cbrd_28247.sql` (shard 03) 하나만 있다. suite 판정으로 쓰지 않는다.
- 테스트된 엔진: merge `e5c3d862f8` = head `cbab6e4b84` + develop `286f64cb23`.
- testcase: `cubrid-testcases` merge `b7c0b95d75` = `e340c46147` + `772057dc8f`, `cubrid-testcases-private-ex` merge `58a7eb9c5b` = `f900c494c3` + `a527022140`. testtools는 `6c35bb21a7` 이다.
- merge commit 두 개는 로컬에 없다. `cbrd_27594` 디렉터리는 두 부모에서 트리가 같다(`a04568fb05`). `cbrd_29127` 은 TC base에만 있고, `cbrd_28247` 의 case와 answer는 TC base 쪽에서만 바뀌었다. 뒤의 둘은 merge가 base 판을 쓴 것으로 추론했다. `cbrd_28247` 의 차이 줄 수가 base 판과 맞는다.

## 실패 목록 (검증된 suite)

| Suite | Testcase (shard) | 관찰된 증상 | 기준선 | `cubrid-tcr` | PR 관계 | 신뢰도 |
| --- | --- | --- | --- | --- | --- | --- |
| `test_shell` | `shell/_06_issues/_26_2h/cbrd_27594/cases/cbrd_27594.sh` (37) | 11개 확인 중 7개 NOK. `temp scan: serial`, answer는 `N workers` | `also_observed_on_base` | `no_match` | `unlikely` | 높음 |
| `test_shell` | `shell/_06_issues/_26_2h/cbrd_29127/cases/cbrd_29127.sh` (33) | check 1 NOK. 6개 행은 기대값과 같고 trace는 `(batch skipped: no vectorizable filter term)` 이다 | `uncomparable` | `no_match` | `unlikely` | 높음 |
| `test_sql_by_cci` | `sql/_13_issues/_26_2h/cases/cbrd_28247.sql` (03) | trace가 `groups (est.)` 대신 `hash merge: no (no leftovers)` 를 출력하고, 일부 SCAN 줄에 `(batch pages: ...)` 나 `(batch skipped: ...)` 가 붙는다 | `uncomparable` | `known_job` | `unlikely` | 높음 |

집계: head 실패 3건 = 공통 1 + head 추가 0 + 비교 불가 2. 기준선에만 있는 실패는 2건이다.

PR의 엔진 변경은 `src/base`, `src/broker`, `src/executables`, `src/sp/pl_sr.cpp` 와 CMake 파일에 있다. `src/query`, `src/optimizer`, `src/parser` 는 바꾸지 않는다. PR head `cbab6e4b84` 의 소스에는 `batch skipped` 와 `hash merge:` 문구가 없고, tested base `286f64cb23` 에는 있다.

## 관찰과 가설

### 1. CBRD-28184의 새 trace 형식과 TC 기대값 불일치 (2건)

- 관찰: develop `1281bf66c3` ([#8630](https://github.com/CUBRID/cubrid/pull/8630), [CBRD-28184](https://jira.cubrid.org/browse/CBRD-28184))에서 `(batch: no` 와 `groups (est` 문구가 사라지고 `batch skipped` 와 `hash merge:` 문구가 생겼다. 이 커밋은 merge base 뒤, tested base 앞에 있다.
- `cbrd_29127.sh`
  - 관찰: check 1은 trace에서 `(batch: no` 를 찾는다. #6080이 이 grep을 `(batch skipped: ` 로 고쳤다.
  - 관찰: 색인된 develop run 10개는 `1281bf66c3` 이 없으면 모두 PASS(5개), 있으면 모두 FAIL(5개)이다. `1281bf66c3` run의 증거에서 같은 문구를 확인했다.
  - 영향: check 1에서 끝나므로 서버 중단을 확인하는 check 2~9는 이 run에서 실행되지 않았다.
- `cbrd_28247.sql`
  - 관찰: 이 run의 TC base에 있는 answer에는 `groups (est.)` 가 13줄 있다. #5328이 바꾼 줄의 종류와 개수는 이 run의 `test_sql_by_cci` 차이와 정확히 같다.
  - 가설: `e2dbc5c4dd` ([#4951](https://github.com/CUBRID/cubrid-testcases/pull/4951))가 옛 형식의 기대값을 다시 넣었고, #5328이 이를 고쳤다.
- 반증 조건: 수정된 TC를 쓴 새 run에서도 같은 TC가 실패한다.

### 2. `cbrd_27594.sh`: CTE temp scan이 serial (1건)

- 관찰: merge base의 검증된 run에서도 같은 7개 확인이 같은 내용으로 실패했다. NOK 부분은 호스트 이름과 시각만 다르다. 두 run의 TC 디렉터리 트리도 같다.
- 관찰: 색인된 develop 커밋 31개는 `35539beeb5` ([#9218](https://github.com/CUBRID/cubrid/pull/9218), [CBRD-28842](https://jira.cubrid.org/browse/CBRD-28842))가 없으면 PASS(1개), 있으면 모두 FAIL(30개)이다.
- 가설: #6048의 설명대로, 엔진이 읽지 않는 CTE 컬럼을 계산하지 않게 되어 CTE 결과가 병렬 스캔 기준보다 작아졌다. #6048은 CTE에 `no_merge` 를 붙여 크기를 되돌린다. 이번 분석에서 재현하지는 않았다.
- 반증 조건: #6048이 들어간 새 run에서도 `temp scan: serial` 이 나온다.

### 이전 head의 PR 관련 실패

`cubrid-tc-health` 캐시 스냅샷은 `cbrd_28047.sh` 와 `cbrd_28140_execv.sh` 를 `likely_new` 로 표시한다. 둘 다 이전 run 50911943717의 실패이다. 이 run에서는 두 TC가 모두 통과했다. `cbrd_27443` 의 TC 4개(`cbrd_27443.sh`, `broker.sh`, `ha.sh`, `logging.sh`)와 `bug_bts_5244.sh` 도 통과했다. TC 쪽 파일도 함께 바뀌었으므로, 이 통과만으로 엔진 원인이 해결되었다고 보지는 않는다.

### 중복 확인

`cubrid-jira-dup candidate-find --json` 을 세 증상으로 실행했다. 같은 TC 불일치를 다루는 별도 이슈는 상위 8개 후보에 없었다. 원인으로 보이는 CBRD-28184(Resolved)와 TC의 원 이슈 CBRD-27594(Tested)가 나왔다. 수정이 이미 병합되었으므로 새 이슈 후보로 올리지 않는다.

## 기준선

- target `develop` tip과 merge base는 모두 `ee53a5045e4403395d4519684768dab6fc8c9447` 이다(2026-12-23T05:49:55Z 관측). run [50833363737](https://github.com/CUBRID/cubrid/actions/runs/50833363737) attempt 1, `baseline=partial_exact`. `test_sql` 은 기준선에서도 `collection_failed` 이다.
- head gate가 `warning` 이므로 `comparison_scope` 는 `none` 이다. 위 기준선 분류는 증상 관찰이며 회귀 판정이 아니다.

| Suite | 기준선 결과 | head 결과 |
| --- | --- | --- |
| `test_medium` | 975 통과 | 975 통과 |
| `test_shell` | 3956 통과, 2 실패, 30 skip | 4001 통과, 2 실패, 30 skip |
| `test_sql_by_cci` | 18277 통과, 1 실패 | 18297 통과, 1 실패 |

- 기준선에만 있는 실패: `shell/_39_fig_cake/cbrd_25282/check_option/cases/check_option.sh` (check 62), `sql/_13_issues/_26_2h/cases/cbrd_28792.sql` (`_db_trigger` 출력 형식). 이 PR의 후속 작업이 아니다.
- 기준선 TC commit은 `f56130ae39`, `ad97ff6be6` 이고 testtools는 `01c8d8f613` 이다. `cbrd_29127` 은 이 TC commit에 없고, `cbrd_28247` 의 case와 answer는 그 뒤에 바뀌었다. 그래서 두 TC는 `uncomparable` 이다.
- tested base `286f64cb23` 은 `collect-commit` 에서 네 suite 모두 `not_observed` 이다. exact-commit status와 check run만 찾았으므로, run이 전혀 없었다는 증명은 아니다.

## Testcase 이력

`cubrid-tcc 0.3.0`. run 51252138788의 `test_shell` 과 `test_sql` 을 동기화한 뒤 `history` 로 조회했다.

| Testcase | 이번 execution | FAIL이 기록된 다른 PR 수 |
| --- | --- | --- |
| `cbrd_29127.sh` | 474085 | 34 |
| `cbrd_27594.sh` | 474089 | 105 |

- `cbrd_28247.sql`: Chronicle은 `test_sql_by_cci` 를 수집하지 않으므로 이 suite의 이력은 알 수 없다. 별개의 실행인 `test_sql` 기록에는 2026-12-23에 다른 PR의 실패가 여러 건 있다.
- `cubrid-tcr` 은 2026-12-11 ~ 2026-12-23 shell 구간의 추가 동기화를 권했다. 실행하지 않았다.
- `cubrid-tc-health` 는 `cbrd_27594.sh` 를 strict flaky로 분류한다. 위 관찰은 엔진과 TC 커밋에 따라 결과가 갈리는 모양이므로 flaky로 보지 않는다.

## Rerun 판단

자동 rerun은 하지 않는다.

- `known` 규칙에 맞는 실패가 없다(shell 2건 `no_match`, `test_sql_by_cci` 1건 `known_job`). `test_sql` 은 검증되지 않았다.
- `gha-ci.yml` (`286f64cb23`, 716행)은 rerun이 source run의 엔진 base, TC base, CTP 커밋을 다시 쓴다고 적는다. TC base `772057dc8f`, `a527022140` 에는 세 수정이 없다.
- 새 `/run` 은 현재 develop을 merge한다. develop `154f8f4736` 의 TC pin 행(`3f69b73d4e`, `25ec28e000`)에는 세 수정이 모두 들어 있다.
- `split.meta` 는 네 suite 모두 `rerun_short=0`, `rerun_gone=0` 이다. 수집된 증거에 `held` 파일은 없고, 죽은 shard도 없다.

## cubrid-tcr 기록

- `check --ci-attempt --record` 로 shell 2건을 기존 signature(`cbrd29127-check1-batch-skipped-text`, `cbrd27594-cte-temp-scan-serial`)와 연결했다.
- signature, link, note는 새로 추가하지 않았다. 세 TC의 원인과 병합된 수정은 이미 등록되어 있다(note 786, 787, 788).
- 제안하는 `known` 규칙은 없다. 세 수정이 모두 병합되었다.
- `cubrid-tc-health refresh --wait` 는 55초 안에 끝나지 않았다. 대시보드 반영은 확인하지 않았다.

## 조치 (우선순위)

1. PR #8094에 새 `/run all` 을 실행하고 세 TC가 통과하는지 확인한다. 이때 `cbrd_29127.sh` 의 check 2~9도 이 PR에서 실행된다.
2. 새 run에서 셋 중 하나라도 실패하면 위 가설을 버리고 다시 분석한다.
3. `test_sql` 의 검증된 판정은 CUBRIDQA-1693의 수집 문제가 해결된 뒤에 가능하다.

기존 실패라는 사실이 PR의 CI 요구사항을 면제하지는 않는다.

## 증거 파일

- head: `~/.local/share/cubrid-ci-data/github-actions/CUBRID-cubrid/pr-8094/cbab6e4b841ba3bf9840c701b6c89c2ecca686c3/`, 관측 `observations/20261223T054941.955682307Z-567342-0`
- suite: 위 경로의 `providers/github-actions/runs/51252138788/attempts/1/{test_medium,test_shell,test_sql,test_sql_by_cci}/`
- merge base: `~/.local/share/cubrid-ci-data/github-actions/CUBRID-cubrid/commits/ee53a5045e4403395d4519684768dab6fc8c9447/`, 관측 `observations/20261223T055238.063360498Z-584857-0`
- tested base 시도: `~/.local/share/cubrid-ci-data/github-actions/CUBRID-cubrid/commits/286f64cb2345276f2456c0e5ab00f37977cd360d/observations/20261223T055322.201677575Z-759744-0`
- Chronicle 증거: execution 469425 (`1281bf66c3`, `cbrd_29127.sh`)의 `test-results/linux_shell_64bit_optdebug.xml`
