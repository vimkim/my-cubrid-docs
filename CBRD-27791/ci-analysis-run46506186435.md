# CBRD-27791 PR #8848 test_shell 실패 분석 (run 46506186435)

관측: 2026-12-02 (UTC 13:00). 대상: [PR #8848](https://github.com/CUBRID/cubrid/pull/8848) head `372a66a9785cb09cc9432b7fa0300926f670f37f`, [run 46506186435](https://github.com/CUBRID/cubrid/actions/runs/46506186435) attempt 1.

## 1. 결론

| 실패 | PR 관련성 | 신뢰도 | 판정 |
| --- | --- | --- | --- |
| `shell/_10_plcsql/cbrd_25619/cases/cbrd_25619.sh` | `direct` | 높음 | PR 결함. 이 PR이 heap scan 시작마다 heap header 페이지를 1회 더 fix한다. rerun으로 해결되지 않는다. |
| `shell/_05_addition/bug_xdbms_sus1468/cases/bug_xdbms_sus1468.sh` | `unlikely` | 높음 | 기존 결함. 같은 시그니처가 다른 PR 10개 이상과 PR 없는 run에서도 실패한다. |

- 코어 덤프는 관측되지 않았다. 두 실패 모두 결과 비교 `NOK`이다.
- cbrd_25619가 PR 직접 원인이므로 `/run rerun 46506186435`을 실행하지 않았다. rerun은 같은 엔진으로 같은 fetch 수를 다시 만든다.
- 다음 조치: 엔진 수정(권장) 또는 TC 답안 갱신 중 하나를 사람이 결정한다 (5절).

## 2. CI 스냅샷

| 스위트 | Actions 상태 | 수집/검증 | 계획 / 실행 | 통과 | 실패 | 에러 | 스킵 |
| --- | --- | --- | ---: | ---: | ---: | ---: | ---: |
| `test_shell` | `FAILURE` | `completed` / `validated` | 3,741 / 3,711 | 3,709 | 2 | 0 | 30 |
| `test_medium` | `SUCCESS` | `completed` / `validated` | 975 / 975 | 975 | 0 | 0 | 0 |
| `test_sql` | `SUCCESS` | `collection_failed` (수집기 무결성 오류) | — | — | — | — | — |
| `test_sql_by_cci` | `SUCCESS` | 수집하지 않음 | — | — | — | — | — |

- `github-actions: Check TC PRs` = `FAILURE`. TC Merge Gate가 TC PR 미병합 상태에서 의도대로 막는 것이다. 회귀 실패가 아니며 최종 병합 핸드오프에서 처리한다.
- `test_sql` 수집 실패는 수집기 쪽 문제이다. shard 01 JUnit이 `summary_info`보다 PL/CSQL 19건을 적게 보고했다 (`summary_info 3557`, JUnit `3538`). CI 상태 자체는 `SUCCESS`이다.

## 3. 증거 범위

| 항목 | 값 |
| --- | --- |
| 수집기 | `cubrid-ci 0.2.0 (fd05d75dc8ab, release)` |
| 전체 수집 | `COLLECT_EXIT=4`, `VERIFY_EXIT=3`, `report_mode=warning` (`test_sql` 무결성 오류) |
| `test_shell` subset 수집 | `COLLECT_EXIT=0`, `VERIFY_EXIT=0`, `report_mode=full`, `regression_conclusions_allowed=false` |
| 관측 디렉터리 | `~/.local/share/cubrid-ci-data/github-actions/CUBRID-cubrid/pr-8848/372a66a9785cb09cc9432b7fa0300926f670f37f/observations/20261202T130009.345029004Z-266946-0` |
| 빌드 | debug (`linux_shell_64bit_optdebug.xml`) |
| TC 리비전 | `cubrid-testcases-private-ex` `7881e179204af508b71d175028e3d77a342d328a` (`tc/pr-8848`) |
| 엔진 소스 | 로컬 worktree `CBRD-27791` HEAD = `372a66a978` (manifest 커밋과 같음), merge base `a28b0c55f3` |
| Baseline | `unavailable`. `collect-base`가 merge base `a28b0c55f3`의 `test_shell`을 `not_observed`로 보고했다 (exit 3). |

요청 범위는 `test_shell` 두 실패이다. 전체 수집이 `test_sql` 수집기 오류로 `warning`이 되어, `test_shell`만 다시 수집해 `full` 판정을 얻었다.

## 4. 실패 목록

| 스위트 | 테스트케이스 | 관측 시그니처 | Baseline | 분류 | PR 관련성 | 신뢰도 |
| --- | --- | --- | --- | --- | --- | --- |
| `test_shell` | `shell/_10_plcsql/cbrd_25619/cases/cbrd_25619.sh` (shard 03) | test1, test2: `s`(varchar)를 읽는 SELECT 2개만 `SELECT fetch: 16`, 답안 `12`. `SCAN heap fetch: 8`은 같다. `id`만 읽는 3번째 SELECT는 `12`로 같다. | `uncomparable` | PR 결함 | `direct` | 높음 |
| `test_shell` | `shell/_05_addition/bug_xdbms_sus1468/cases/bug_xdbms_sus1468.sh` (shard 20) | `NOK rows_1=10000 rows_2=2000 idx_1=1 idx_2=1` (case 2 삽입이 정확히 2,000행에서 멈춤) | `uncomparable` | 기존 TC/환경 결함 | `unlikely` | 높음 |

head 실패 2, `also_observed_on_base` 0, `additional_on_head` 0, `uncomparable` 2, `base_only` 0.

## 5. 원인 분석

### 5.1 cbrd_25619: OOS read-ahead 초기화가 heap header를 fix한다

**관측**

- PR이 추가한 `scan_heap_init_oos_read_ahead()` (`src/query/scan_manager.c`)는 `scan_start_scan()`의 `S_HEAP_SCAN`에서 호출된다.
- 이 함수는 scan이 읽는 속성 중 가변 길이 속성이 있으면 (`scan_heap_has_oos_attr_candidate()`), `heap_oos_find_vfid()`를 호출한다. 다른 조건: `oos_read_ahead_pages > 0` (기본값 16), forward `S_SELECT`, sector-order, `page_list->npages > 1`.
- `heap_oos_find_vfid()` → `heap_oos_find_vfid_internal()` (`src/storage/heap_file.c:14558`)은 heap header 페이지를 `pgbuf_fix`한다. 테이블에 OOS 파일이 없어도 fix한다.
- 실패 패턴이 이 조건과 일치한다. `char_length(s)`, `my_length(s)`는 varchar `s`를 읽어 +4 fetch가 생긴다. `my_get_int(id)`는 고정 길이 `id`만 읽어 차이가 없다. 증가분은 `SCAN` 통계 밖, `SELECT` 수준에만 있다.
- debug 답안의 fetch 수는 release의 4배이다 (TC 설명: "3 more in release and 12 more in debug"). 따라서 debug +4는 페이지 fix 1회와 맞다.
- 이력: 이 시그니처(`SELECT 16 vs 12`, `SCAN 8` 같음)는 PR #8848의 두 run에서만 나왔다. run 46430814766 (head `2f355d66ec`)과 이번 run 46506186435이다. 같은 기간 다른 PR의 cbrd_25619 실패는 시그니처가 다르다. #8864, #8774는 `SELECT 8/SCAN 4 vs 12/8`, #8754는 반대 방향, #8815, #8740, #8725, #8635는 test6/test7의 `FUNC` fetch이다.

**추론**: 이 PR은 가변 길이 컬럼을 읽는 직렬 heap scan마다 heap header 페이지 fix를 1회 더한다. OOS가 없는 테이블도 포함된다. 결정적이므로 rerun해도 같은 결과가 나온다. trace 답안 문제와 별개로, 작은 테이블 scan에 고정 비용이 추가된다.

**미확인**: 로컬에서 `oos_read_ahead_pages=0`으로 재현하지 않았다. release 빌드에서 +1 fetch인지 확인하지 않았다.

**반증 조건**: PR 빌드에서 `oos_read_ahead_pages=0`으로 실행해도 fetch가 16이면 이 추론은 틀리다. 또는 merge base `a28b0c55f3` 빌드에서도 16이 나오면 틀리다.

**다음 조치 (사람 결정)**:

1. 엔진 수정 (권장). OOS 파일 조회를 scan 시작에서 빼고 지연한다. 예: 첫 페이지에서 OOS 플래그가 있는 레코드를 볼 때 조회한다. 또는 이미 알려진 OOS VFID 정보를 재사용한다. 이렇게 하면 OOS가 없는 테이블은 추가 fix가 없다.
2. 추가 fetch를 의도된 비용으로 받아들인다면, `tc/pr-8848`에서 `test1`/`test2`(다른 test도 해당 시) `.answer`와 `.answer_debug`를 갱신한다.
3. `cubrid-test-shell-run`으로 `cbrd_25619`를 로컬에서 재현하고 수정 전후를 확인한다.

### 5.2 bug_xdbms_sus1468: case 2의 ss_int 삽입이 2,000행에서 멈춘다

**관측**

- TC(`7881e179`)의 case 2는 `background_archiving=yes`로 서버를 다시 시작한 뒤 `java ss_int`로 10,000행을 넣는다. `rows_2=2000`이다.
- `ss_int.java`는 루프마다 `conn.prepareStatement()`를 새로 만들고 닫지 않는다. 예외를 출력 없이 삼키고 30초 sleep한다. 따라서 실패 원인이 로그에 남지 않는다.
- 이력: 같은 `rows_2=2000` 시그니처가 2026-11-30T19:37Z부터 다른 PR 10개 이상에서 나왔다. #8776, #8255, #8863, #8404, #8731, #8795, #8855, #8856, #8677이고, PR 없는 run 46449869022도 포함된다. 첫 실패는 TC 커밋 `d18fb37d5` ([CUBRIDQA-1136] 20개 shell TC 수정) 이후이다. 이 커밋이 행 수 판정을 추가했다.
- `cubrid-tcr`: 규칙, 시그니처, 이슈 없음 (`no_match`).

**추론**: TC 수정 이후 develop 전반에서 결정적으로 실패하는 기존 결함이다. 정확히 2,000에서 멈추는 것은 닫지 않은 prepared statement 수 제한(broker `MAX_PREPARED_STMT_COUNT` 기본값 2000으로 추정)과 맞는다. 이 PR의 heap scan read-ahead와는 관계없다.

**미확인**: case 1이 같은 코드로 10,000행을 넣는 이유를 확인하지 않았다. broker 기본값을 소스에서 확인하지 않았다.

**반증 조건**: merge base 또는 develop 빌드에서 이 TC가 같은 TC 리비전으로 통과하면 기존 결함 판정이 틀리다.

**다음 조치**: PR #8848과 별도로, TC 담당자가 `ss_int.java`가 statement를 닫고 예외를 출력하도록 고치게 한다. PR CI 요구 조건이 면제되지는 않는다.

## 6. Baseline 비교

- head `372a66a978`, target `develop` `a28b0c55f3cd5cafdc9b9ba67860cb06ee5e6500`, merge base `a28b0c55f3cd5cafdc9b9ba67860cb06ee5e6500`. 관측 시각 `2026-12-02T13:03:42Z`.
- merge base에 `test_shell` 결과가 없어 (`not_observed`) baseline은 `unavailable`이다. 두 실패 모두 `uncomparable`이다. 위 PR 관련성 판정은 소스 분석과 이력에 근거하며, baseline 비교에 근거하지 않는다.

## 7. 테스트케이스 이력 (`cubrid-tcc`, 데이터 FRESH, 2026-12-02T12:05Z 동기화)

| 테스트케이스 | 14일 창 | 전체 인덱스 | 시그니처 비교 |
| --- | --- | --- | --- |
| `cbrd_25619.sh` | PASS 773 / FAIL 15 | FAIL 47 / PASS 1,497 (첫 실패 2026-10-16) | `SELECT 16 vs 12, SCAN 8 같음`은 PR #8848 run 2개에서만 나온다. 다른 실패는 다른 원인이다. |
| `bug_xdbms_sus1468.sh` | PASS 786 / FAIL 14 | FAIL 14 / PASS 1,671 (첫 실패 2026-11-30T19:37Z) | 모든 실패가 `rows_2=2000`으로 같다. |

`cubrid-tcc`의 flakiness 판정은 두 TC 모두 `UNKNOWN`이다 (비교 가능한 context 0). 커버리지는 부분적이다.

## 8. 기록과 증거 파일

- `cubrid-tcr check --ci-attempt …/test_shell`: 2건 모두 `no_match`.
- `cubrid-tcr` 기록 (actor `claude-cbrd-27791`):
  - `bug_xdbms_sus1468.sh`: 시그니처 `sus1468-rows2-2000` (`--text "rows_2=2000"`)와 노트를 추가했다.
  - `cbrd_25619.sh`: 시그니처 `cbrd25619-select-fetch-16-vs-12` (`--text "fetch: 16, fetch_time"`)와 PR #8848 원인 노트를 추가했다.
  - `cubrid-tcr check --ci-attempt … --record`: 두 실패 모두 `no_match`로 기록했다. 규칙은 사용자 승인 없이 추가하지 않는다.
- 규칙 제안 (승인 필요): `bug_xdbms_sus1468.sh`의 `rows_2=2000` 시그니처를 known 규칙으로 등록한다. TC 수정 이슈가 생긴 뒤에 연결한다.
- 증거: 관측 디렉터리의 `providers/github-actions/runs/46506186435/attempts/1/test_shell/summary.json`, `failures/*/message.txt`, `failures/*/diff.txt`.
