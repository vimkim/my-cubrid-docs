https://jira.cubrid.org/browse/CBRD-28017

## Purpose

- OOS(큰 컬럼 값을 행 밖 별도 파일에 저장하는 기능) INSERT는 `oos_find_best_page` 에서 값을 넣을 페이지를 고릅니다. 이때 먼저 OOS 파일의 헤더 페이지(빈 공간 힌트를 담은 첫 페이지)를 엽니다.
- AS-IS: 헤더 페이지 접근이 실패해도 오류를 보지 않고 새 페이지 할당으로 넘어갑니다. 그래서 사용자 인터럽트나 query timeout이 난 INSERT가 멈추지 않고 파일을 키울 수 있습니다. 뒤이은 `file_alloc` 이 실패하면 `assert (false)` 에 닿아 debug 서버가 abort합니다.
- TO-BE: 헤더 접근이 실패하면 새 페이지를 할당하지 않고 그 오류를 호출자에게 그대로 돌려줍니다. 평범한 할당 실패는 assert 없이 오류로 끝납니다.

## Implementation

- `src/storage/oos_file.cpp`
  - `oos_find_best_page_fix_header ()` 를 추가했습니다. 헤더 페이지를 WRITE latch로 fix하고 stats를 읽습니다. 실패하면 오류 코드를 돌려주고 페이지를 쥐지 않습니다. 헤더에 stats 레코드가 없으면 기존 오류 `ER_HEAP_OOS_CORRUPTED_RECORD` 를 설정합니다.
  - `oos_find_best_page ()` 의 처음 헤더 접근(`file_get_sticky_first_page`, fix, stats)과 bestspace 동기화 뒤의 재fix가 모두 이 규칙을 따릅니다. 실패하면 `nullptr` 을 돌려주고 오류는 그대로 남깁니다. 재fix가 `ER_INTERRUPTED` 만 전달하던 예외도 없앴습니다. release 빌드에서 `file_get_sticky_first_page` 가 오류를 남기지 않고 실패하면 `ER_HEAP_OOS_CORRUPTED_RECORD` 를 설정합니다.
  - `file_create`, `recdes_allocate_data_area`, `file_alloc` 실패 뒤의 `assert (false)` 세 개를 지웠습니다. `assert_release_error` 와 오류 반환은 그대로입니다.
- 두 호출자(`oos_insert_within_page`, `oos_insert_single_page_batch`)는 이미 `nullptr` 이면 `er_errid ()` 를 돌려주므로 바꾸지 않았습니다.
- `unit_tests/oos/test_oos_growth_sweep.cpp`: 헤더 fix를 한 번 실패시키는 unit-test 전용 hook을 두었습니다. 처음 fix는 `ER_INTERRUPTED`, `ER_PAGE_LATCH_TIMEDOUT`, `ER_GENERIC_ERROR` 세 경우를, 동기화 뒤의 재fix는 `ER_INTERRUPTED`, `ER_PAGE_LATCH_TIMEDOUT` 두 경우를 시험합니다. INSERT가 주입한 오류를 돌려주고, 오류 영역이 그 오류를 유지하고, 파일이 커지지 않는지 확인합니다.

## Remarks

- 헤더는 파일의 sticky first page라서 파일이 있는 동안 늘 있습니다. 그래서 헤더 접근 실패는 모두 실제 오류로 보고 전달합니다. 새 페이지 할당도 같은 헤더 latch를 다시 잡으므로 fallback으로 얻는 이점이 없습니다.
- 리뷰어 결정 사항
  - 인터럽트뿐 아니라 latch timeout, I/O 오류도 전달합니다. 일시적 latch timeout에서 INSERT가 실패할 수 있습니다. 특히 `lock_timeout = 0` 세션에서는 다른 스레드가 헤더 latch를 쥐고 있으면 INSERT가 `ER_LK_PAGE_TIMEOUT` 으로 실패합니다. 기본 설정(무한 대기)에서는 latch를 기다립니다.
  - stats 레코드가 없는 헤더는 새 오류 코드 대신 `ER_HEAP_OOS_CORRUPTED_RECORD` 로 알립니다.
- 범위 밖: bestspace 동기화(`oos_stats_sync_bestspace`)의 반환값은 지금처럼 무시합니다(CBRD-27213에서 재설계).

### Test Plan

- 수정 전 코드에 새 테스트를 돌리면 INSERT가 `NO_ERROR` 를 돌려주며 실패했습니다(fall-through 재현). 재fix 분기만 수정 전 동작으로 되돌리면 재fix latch timeout 테스트가 같은 방식으로 실패합니다. 수정 후 다섯 테스트가 모두 통과합니다.
- debug 빌드(`-DUNIT_TEST_OOS=ON`)에서 OOS ctest 전체 73개가 통과했습니다(`ctest -R oos`).
- CI: `/run all`
