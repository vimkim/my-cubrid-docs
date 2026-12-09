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
  - `oos_stats_find_page_in_bestspace ()` 는 호출자가 이미 구한 헤더 VPID를 인자로 받습니다. 같은 검색 안에서 `file_get_sticky_first_page` 를 다시 부르지 않으므로, 그 호출에서 잡힌 인터럽트가 오류를 남긴 채 검색이 계속되는 경로가 없어졌습니다. unit test용 `bridge_oos_stats_find_page_in_bestspace ()` 는 지금처럼 헤더 VPID를 직접 구해서 넘깁니다.
- 두 호출자(`oos_insert_within_page`, `oos_insert_single_page_batch`)는 이미 `nullptr` 이면 `er_errid ()` 를 돌려주므로 바꾸지 않았습니다.
- `unit_tests/oos/test_oos_growth_sweep.cpp`: 헤더 fix를 한 번 실패시키는 unit-test 전용 hook을 두었습니다. 처음 fix는 `ER_INTERRUPTED`, `ER_PAGE_LATCH_TIMEDOUT`, `ER_GENERIC_ERROR` 세 경우를, 동기화 뒤의 재fix는 `ER_INTERRUPTED`, `ER_PAGE_LATCH_TIMEDOUT` 두 경우를 시험합니다. INSERT가 주입한 오류를 돌려주고, 오류 영역이 그 오류를 유지하고, 파일이 커지지 않는지 확인합니다.

## Remarks

- 헤더는 파일의 sticky first page라서 파일이 있는 동안 늘 있습니다. 그래서 검색 단계(`oos_find_best_page`의 처음 헤더 접근과 동기화 뒤 재fix)의 헤더 접근 실패는 모두 실제 오류로 보고 전달합니다.
- 새 페이지 할당(`file_alloc`)은 OOS 헤더 페이지를 잡지 않습니다. 그래서 할당으로 넘어갔다면 latch timeout이나 I/O 오류에서도 INSERT는 성공했을 것입니다. 그래도 오류를 돌려주는 이유는 두 가지입니다. 인터럽트나 query timeout을 무시한 채 파일을 키우지 않기 위해서이고, 남은 오류가 다음 단계로 새지 않게 하기 위해서입니다.
- 반대로 성장 단계의 reclaim sweep(`oos_alloc_page_with_reclaim`) 실패는 `ER_INTERRUPTED`가 아니면 경고 로그를 남기고 `er_clear ()` 뒤 할당을 계속합니다. reclaim은 빈 페이지를 다시 쓰기 위한 최적화일 뿐이고, 회수하지 못한 페이지는 디스크에서 다시 찾을 수 있습니다. 검색 단계의 헤더 실패는 오류로 끝나고 성장 단계의 실패는 무시되는데, 이 차이는 의도한 것입니다.
- 리뷰어 결정 사항
  - 인터럽트뿐 아니라 latch timeout, I/O 오류도 전달합니다. 일시적 latch timeout에서 INSERT가 실패할 수 있습니다. 특히 `lock_timeout = 0` 세션에서는 다른 스레드가 헤더 latch를 쥐고 있으면 INSERT가 `ER_LK_PAGE_TIMEOUT` 으로 실패합니다. 기본 설정(무한 대기)에서는 latch를 기다립니다.
  - stats 레코드가 없는 헤더는 새 오류 코드 대신 `ER_HEAP_OOS_CORRUPTED_RECORD` 로 알립니다.
- 범위 밖: bestspace 동기화(`oos_stats_sync_bestspace`)의 반환값은 지금처럼 무시합니다(CBRD-27213에서 재설계).

### Test Plan

- 수정 전 코드에 새 테스트를 돌리면 INSERT가 `NO_ERROR` 를 돌려주며 실패했습니다(fall-through 재현). 재fix 분기만 수정 전 동작으로 되돌리면 재fix latch timeout 테스트가 같은 방식으로 실패합니다. 수정 후 다섯 테스트가 모두 통과합니다.
- debug 빌드(`-DUNIT_TEST_OOS=ON`)에서 OOS ctest 전체 73개가 통과했습니다(`ctest -R oos`).
- 헤더 VPID 전달 변경(`622de8c12c`) 뒤 debug 빌드에서 `ctest -R oos` 73개가 통과했습니다(`test_oos_bestspace`, `test_oos_growth_sweep` 포함). `test_oos_vacuum_server`, `test_oos_real_vacuum_server` 두 실행 파일의 테스트 7개는 실행하지 못했습니다. 두 파일은 `develop` 에서도 `heap_alloc_new_pages ()` 의 인자 수가 맞지 않아 컴파일되지 않습니다(이 PR과 무관).
- CI: `/run all`


