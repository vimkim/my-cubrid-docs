# CBRD-28850 / PR #9423 CI 분석 (head `17c457d980`, run 51105180450)

> **이 스냅샷으로는 회귀 여부나 근본 원인을 결론 내릴 수 없다.** `test_sql` 수집이 testtools 결함(CUBRIDQA-1693)으로 `collection_failed` 가 되었고, merge base에는 CI run이 없다. `report_mode` 는 `warning` 이다. 실패 목록은 검증된 `test_shell`, `test_sql_by_cci` summary에서 읽었다. 원인 설명은 모두 가설이다.

## 요약

- 대상: [CUBRID/cubrid#9423](https://github.com/CUBRID/cubrid/pull/9423) `[CBRD-28850] Stop 3rdparty builds from blocking the engine`. head `17c457d980905cb5118b837019fcd34ec1268401`, run [51105180450](https://github.com/CUBRID/cubrid/actions/runs/51105180450) attempt 1, cubrid-ci-watch 요청 319. 분석일 2026-12-23 (Asia/Seoul).
- 검증된 실패는 4건이다(`test_shell` 2, `test_sql_by_cci` 2). 4건 모두 merge base의 바로 앞 develop 커밋 `8b3df338a9` 에서 같은 증상으로 실패했다. PR과의 관계는 모두 `unlikely` 로 본다.
- 3건은 CBRD-28184 ([#8630](https://github.com/CUBRID/cubrid/pull/8630))가 기본 trace에 넣은 `(batch ...)` 문구를 TC 기대값이 모르는 상태와 맞는다. 이를 고치는 TC PR은 찾지 못했다.
- 1건(`cbrd_27594.sh`)은 TC 수정 PR [cubrid-testcases-private-ex#6048](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/6048) 이 OPEN이다.
- 다음 조치: CBRD-28184 담당자에게 TC 3건의 기대값 갱신을 요청한다. 지금 재실행해도 같은 실패가 예상된다.

## CI 스냅샷

| Suite | CI 상태 | 수집 상태 | summary | 계획/실행 | 통과 | 실패 | 오류 | skip |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| `test_medium` | SUCCESS | completed | validated | 975/975 | 975 | 0 | 0 | 0 |
| `test_sql` | FAILURE | `collection_failed` | absent | – | – | – | – | – |
| `test_shell` | FAILURE | completed | validated | 4018/3988 | 3986 | 2 | 0 | 30 |
| `test_sql_by_cci` | FAILURE | completed | validated | 18292/18292 | 18290 | 2 | 0 | 0 |

PR head에 `gha-ci: test_sql_by_cci` status가 있어서 이 suite를 포함했다. debug와 release 빌드, `Check TC PRs` 는 모두 SUCCESS이다.

## 증거 범위와 한계

- 수집기 `cubrid-ci 0.2.0 (86a083ee9cb2, release)`. head 수집은 2026-12-22T18:01:51Z에 시작했다. `collect` exit 4, `verify` exit 3: `identity=established`, `observation=incomplete`, `manifest=validated`, `requested_summaries=partial`.
- acquisition ledger: 요청한 shard 71개(`test_medium` 1, `test_shell` 50, `test_sql` 10, `test_sql_by_cci` 10)가 모두 `retained` 이다. `failed` 와 `not_attempted` 는 없다. binary budget은 536870912 bytes 중 0 bytes를 썼다.
- `test_sql` 진단: `result identity mismatch: shard 01 JUnit omits 18 testcases that summary_info reports (summary_info 3561/0/0, JUnit 3543/0/0)`. 빠진 18건은 모두 `sql/_05_plcsql/_01_testspec/_05_bug_fix/` 아래에 있다. [CUBRIDQA-1693](https://jira.cubrid.org/browse/CUBRIDQA-1693) 증상이며, 수정 PR [cubrid-testtools#793](https://github.com/CUBRID/cubrid-testtools/pull/793) 은 OPEN이다.
- 검증되지 않은 관찰: `test_sql` 의 raw `failed.list` 는 `cbrd_28149.sql`, `cbrd_28747.sql` (둘 다 shard 03)이다. `test_sql_by_cci` 의 2건과 같고 diff의 `+`/`-` 줄도 같다. suite 판정으로 쓰지 않는다.
- 테스트된 엔진: merge `20cc42cb51` = head `17c457d980` + develop `ce85906f29`.
- testcase: `cubrid-testcases` merge `2fe25cf04d` = `733effcddb` + `4553f2938e`, `cubrid-testcases-private-ex` merge `41d517ee13` = `e530d1e15f` + `44a0194243`. merge commit은 로컬에 없다. 실패한 TC의 case와 answer(shell은 디렉터리 트리)는 두 부모에서 blob이 같아서 정확한 소스로 본다. testtools는 `6c35bb21a7` 이다.

## 실패 목록 (검증된 suite)

정확한 merge base 기준선이 없으므로 기준선 분류는 4건 모두 `uncomparable` 이다. "직전 커밋" 열은 merge base의 부모 `8b3df338a9` 와 비교한 보조 관찰이다.

| Suite | Testcase (shard) | 결과 | 관찰된 증상 | 직전 커밋 | 묶음 | PR 관계 | 신뢰도 |
| --- | --- | --- | --- | --- | --- | --- | --- |
| `test_sql_by_cci` | `sql/_13_issues/_26_2h/cases/cbrd_28149.sql` (03) | failure | SCAN 줄 끝에 `(batch pages: ...)` 또는 `(batch skipped: interpreted data filter)` 가 더 있다 | 같은 증상 | 1 | `unlikely` | 높음 |
| `test_sql_by_cci` | `sql/_13_issues/_26_2h/cases/cbrd_28747.sql` (03) | failure | SCAN 줄 끝에 `(batch skipped: unsupported column type)` 가 더 있다 | 같은 증상 | 1 | `unlikely` | 높음 |
| `test_shell` | `shell/_06_issues/_26_2h/cbrd_29127/cases/cbrd_29127.sh` (45) | failure | check 1 NOK. 6개 행은 맞고 trace는 `(batch skipped: no vectorizable filter term)` 이다 | 같은 증상 | 1 | `unlikely` | 높음 |
| `test_shell` | `shell/_06_issues/_26_2h/cbrd_27594/cases/cbrd_27594.sh` (00) | failure | 11개 확인 중 7개 NOK. `temp scan: serial`, answer는 `N workers` | 같은 증상 | 2 | `unlikely` | 높음 |

이 PR은 3rdparty CMake, `broker/CMakeLists.txt`, `build.sh`, 의존성 검사 스크립트와 그 ctest, Dockerfile, 문서만 바꾼다. 엔진 `src/` 변경은 없다.

## 묶음별 관찰과 가설

### 1. trace의 `(batch ...)` 문구와 TC 기대값 불일치 (3건, 새 후보)

- 관찰: `1281bf66c3` ([#8630](https://github.com/CUBRID/cubrid/pull/8630), [CBRD-28184](https://jira.cubrid.org/browse/CBRD-28184))는 heap scan의 batch 정보를 기본 trace에 넣고, 배치하지 않은 이유를 `batch skipped: ...` 로 출력한다. 커밋 설명은 trace 출력만 바뀐다고 적는다. tested base에 들어 있다.
- 관찰: develop 커밋별 run에서 `cbrd_29127.sh` 와 `cbrd_28149.sql` 은 `af60dc63b5` (run 51095235749)까지 PASS이고, 바로 다음 커밋 `1281bf66c3` (run 51095229403)부터 색인된 develop run이 모두 FAIL이다.
- 관찰: `cbrd_28747.sql` 은 `2593cf6297` 에서 추가되었고, 색인된 develop run 3개가 모두 FAIL이다. 이 TC([cubrid-testcases#5094](https://github.com/CUBRID/cubrid-testcases/pull/5094))는 #8630보다 87분 늦게 병합되었다.
- 관찰: 두 SQL TC에서 추가된 `(batch ...)` 접미사를 지우면 실제 출력과 answer가 같다. 결과 행 차이는 없다.
- 관찰: `cbrd_29127.sh` 의 check 1은 trace에서 `(batch: no` 를 찾는다. 새 출력은 `(batch skipped: ...` 이다.
- 가설: 엔진 결함이 아니라 TC 기대값이 낡았다. #8630의 TC PR([#4323](https://github.com/CUBRID/cubrid-testcases/pull/4323), [#5012](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/5012))에는 같은 날 추가된 이 TC들이 빠졌다.
- 영향: `cbrd_29127.sh` 는 check 1이 실패하면 `abort_test` 로 끝난다. 그래서 CBRD-29127의 서버 중단을 확인하는 check 2~9가 실행되지 않는다. 이 동안 그 회귀는 CI가 잡지 못한다.
- 반증 조건: 기대값을 새 문구로 고친 뒤에도 실패한다. 또는 `af60dc63b5` 엔진에서 같은 TC가 실패한다.
- 중복 확인: `cubrid-jira-dup candidate-find` 와 JQL에서 이 불일치를 다루는 이슈를 찾지 못했다. 가장 가까운 이슈는 원인으로 보이는 CBRD-28184 (Confirmed)이다.
- 다음 조치: CBRD-28184 담당자가 answer 2개와 check 1의 grep을 고치는 TC PR을 올린다.

### 2. `cbrd_27594.sh`: CTE temp scan이 serial

- 관찰: develop 커밋별 run에서 `a7810e0221` (run 50833394615)은 PASS, 바로 다음 커밋 `35539beeb5` ([#9218](https://github.com/CUBRID/cubrid/pull/9218), CBRD-28842, run 50833389268)는 FAIL이다. 다른 PR 91개에서도 실패 기록이 있다.
- 관찰: TC PR #6048의 설명에 따르면, 엔진이 바깥 쿼리가 읽지 않는 CTE 컬럼을 계산하지 않게 되어 CTE 결과가 병렬 스캔 기준보다 작아졌다. 이 PR은 CTE에 `no_merge` 를 붙인다. OPEN이고 리뷰 기록은 없다.
- 가설: 의도된 엔진 변경에 TC가 맞지 않는다. 이번 분석에서 재현하지는 않았다.
- 반증 조건: #6048 병합 뒤의 새 run에서도 `temp scan: serial` 이 나온다.
- 다음 조치: #6048의 리뷰와 병합을 요청한다. 새 이슈는 필요 없어 보인다.

## 기준선

- PR head `17c457d980`, target `develop` tip `ce85906f29`, merge base `ce85906f29` (2026-12-22T18:02:08Z 관측). tested base도 같은 커밋이다.
- `collect-base` exit 3. 네 suite 모두 `not_observed`, `baseline=unavailable`. exact-commit status와 check run만 찾았으므로 run이 전혀 없었다는 증명은 아니다.
- 보조 비교: 부모 커밋 `8b3df338a9` 의 run [51095204274](https://github.com/CUBRID/cubrid/actions/runs/51095204274) 을 `collect-commit` 으로 수집했다. `test_medium` 975건 통과, `test_shell` 4015건 중 실패 2건, `test_sql_by_cci` 18292건 중 실패 2건이 검증되었다. `test_sql` 은 같은 CUBRIDQA-1693 증상으로 `collection_failed` 이다.
- 실패한 4건의 이름과 증상이 head와 같다. 추가 실패(head에만 있음)와 부모에만 있는 실패는 각각 0건이다. 네 TC의 소스도 양쪽이 같다. `8b3df338a9` 와 `ce85906f29` 의 차이는 `checksumdb.c` 와 `util_common.c` 뿐이다.
- 이 비교는 정확한 merge base 기준선을 대신하지 않으며 `report_mode` 를 바꾸지 않는다.

## Testcase 이력

- `cubrid-tcc 0.3.0`. run 51105180450의 `test_medium`, `test_shell`, `test_sql` 을 동기화한 뒤 4건을 `history` 로 조회했다. 모두 `SEEN_BEFORE` 이다.

| Testcase | 이번 execution | FAIL이 기록된 다른 PR 수 | develop 커밋 run |
| --- | --- | --- | --- |
| `cbrd_28149.sql` | 469785 | 11 | `1281bf66c3` 부터 모두 FAIL |
| `cbrd_28747.sql` | 469785 | 7 | 3개 모두 FAIL |
| `cbrd_29127.sh` | 469837 | 11 | `1281bf66c3` 부터 모두 FAIL |
| `cbrd_27594.sh` | 469792 | 91 | `35539beeb5` 부터 색인된 run 모두 FAIL |

- `cbrd_29127.sh` 는 execution 469425 (`1281bf66c3`)의 증거에서 같은 trace 문구를 확인했다.
- `cbrd_27594.sh` 는 PR #9415 run 51100324586에서 PASS했다. 그 이유는 확인하지 않았다.
- 한계: Chronicle은 `test_sql_by_cci` 를 수집하지 않는다. SQL 2건의 이력은 같은 TC의 `test_sql` 기록이며 별개의 실행이다. 최근 기록은 `testcase_sha` 가 없다. `cubrid-tcr` 은 2026-12-11 ~ 2026-12-22 shell 구간의 추가 동기화를 권했고, 실행하지 않았다.
- `cubrid-tc-health` 캐시 스냅샷은 4건을 모두 PR과 무관하다고 본다. `cbrd_28149.sql` 은 lax flaky로 분류하지만, 커밋 경계에서 PASS가 FAIL로 바뀌므로 flaky로 보지 않는다.

## Rerun 판단

자동 rerun은 하지 않는다. `split.meta` 는 `rerun_short=0` 이고 `held` 표시가 없다. 그러나 4건은 develop에서 계속 실패하고 고친 TC가 아직 없다. `cubrid-tcr` 의 `known` 규칙에 맞는 실패도 없다(shell 2건 `no_match`, `test_sql_by_cci` 2건 `known_job`).

## cubrid-tcr 기록

- 추가한 signature: `cbrd28149-trace-batch-suffix`, `cbrd28747-trace-batch-suffix`, `cbrd29127-check1-batch-skipped-text`.
- 추가한 link: 위 TC 3건 → CBRD-28184 (`suspected`).
- 추가한 note: 실패 TC 4건(첫 실패 커밋, TC PR #6048).
- `check --ci-attempt --record` 로 shell 2건을 signature와 연결했다.
- 제안하는 `known` 규칙(승인 필요, 실행하지 않음): 새 signature 3개는 CBRD-28184로, `cbrd27594-cte-temp-scan-serial` 은 CBRD-28842로 추적한다.
- `cubrid-tc-health refresh --wait` 는 60초 안에 끝나지 않았다. 대시보드 반영은 확인하지 않았다.

## 조치 (우선순위)

1. CBRD-28184 담당자에게 `cbrd_29127.sh`, `cbrd_28149.sql`, `cbrd_28747.sql` 의 기대값 갱신을 요청한다. 서버 중단 확인이 멈춘 `cbrd_29127.sh` 를 먼저 고친다.
2. cubrid-testcases-private-ex#6048의 리뷰와 병합을 요청한다.
3. 두 수정이 병합되면 PR #9423에 새 `/run` 을 실행한다. `/run rerun` 은 source run의 TC 커밋을 유지하므로 쓰지 않는다.
4. `test_sql` 검증은 cubrid-testtools#793 반영 뒤에 가능하다.

기존 실패라는 사실이 PR의 CI 요구사항을 면제하지는 않는다.

## 증거 파일

- head: `~/.local/share/cubrid-ci-data/github-actions/CUBRID-cubrid/pr-9423/17c457d980905cb5118b837019fcd34ec1268401/`, 관측 `observations/20261222T180153.519411180Z-2999443-0`
- suite: 위 경로의 `providers/github-actions/runs/51105180450/attempts/1/{test_medium,test_shell,test_sql,test_sql_by_cci}/`
- 기준선 시도: `~/.local/share/cubrid-ci-data/github-actions/CUBRID-cubrid/commits/ce85906f29e362e82de332dec46141c354eecf86/observations/20261222T180317.515009884Z-3003240-0`
- 부모 커밋: `~/.local/share/cubrid-ci-data/github-actions/CUBRID-cubrid/commits/8b3df338a90ebef2494f9e4030f771f26e586048/observations/20261222T180659.296429932Z-3048551-0`
