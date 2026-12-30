https://jira.cubrid.org/browse/CBRD-28425

## Purpose

- 본문 전체가 `ENABLE_UNUSED_FUNCTION`으로 비활성화된 `src/transaction/wait_for_graph.c`·`wait_for_graph.h`와 정의가 없는 `src/storage/system_catalog.h`의 `catalog_destroy()` 선언을 정리해, 실제 교착 탐지 경로(`src/transaction/lock_manager.c`)와 카탈로그 진입점을 찾는 과정에서 잘못된 파일로 안내되지 않도록 합니다.

## Implementation

- `src/transaction/wait_for_graph.c`, `src/transaction/wait_for_graph.h` 삭제 및 `cubrid/CMakeLists.txt`, `sa/CMakeLists.txt` 빌드 목록에서 제거했습니다.
- `src/transaction/lock_manager.c`에서 `#include "wait_for_graph.h"`, `struct lk_deadlock_victim`의 미사용 `cycle_fun`·`args` 필드, `#if 0 /* NOT_USED */` 구간의 `lk_global_deadlock_detection()`을 제거했습니다.
- `src/transaction/log_tran_table.c`에서 `ENABLE_UNUSED_FUNCTION`으로 막힌 `wfg_alloc_nodes()`, `wfg_free_nodes()` 호출부를 제거했고, `src/transaction/AGENTS.md`의 `wait_for_graph.c/h` 안내 문구도 삭제했습니다.
- `src/thread/critical_section.h`의 `CSECT_WFG = 0`과 `src/thread/critical_section.c`의 `csect_Names[]` `"WFG"` 항목을 함께 제거해 `CSECT_LOG = 0`으로 시작하도록 맞췄고, `csect_Names` 크기와 `CRITICAL_SECTION_COUNT` 일치를 컴파일 시점에 검증하는 `static_assert`를 추가했습니다.
- `src/thread/critical_section.c`의 대기 스레드 모니터 4곳(`csect_enter_critical_section`, `csect_enter_critical_section_as_reader`, `csect_demote_critical_section`, `csect_promote_critical_section`)의 `csect->cs_index > 0` 조건을 `csect->cs_index >= 0`으로 수정해 `CSECT_LOG`(인덱스 `0`)에서도 `ER_MNT_WAITING_THREAD` (`-980`) 경고가 누락되지 않도록 하고, 동적 critical section(`cs_index == -1`)만 계속 제외했습니다.
- `src/query/query_manager.c`의 `QMGR_QUERY_TABLE` 및 `qmgr_create_new_temp_file()`에서 삭제된 `WFG`를 언급하던 오래된 주석 2곳을 정리했습니다.
- `src/storage/system_catalog.h`에서 정의·호출이 없는 `catalog_destroy()` 선언을 제거하고 직전 주석(`this routine ...`)을 단수형으로 정정했습니다(`src/storage/docs/catalog-statistics-maintenance.md`는 선행 PR #8765에서 이미 반영됨).
- `unit_tests/resource_tracker/test_restrack_main.cpp`에 `test_csect_names()`를 추가해 `CSECT_LOG == 0`, 대표·마지막 critical section 이름 매핑, `"WFG"` 미포함을 검증합니다.

## Remarks

- `SHOW CRITICAL SECTIONS` 출력(`csect_start_scan()`)의 `WFG` 행이나 `Index` 번호를 정답으로 고정한 테스트케이스는 `sql`/`shell` 저장소에 없음을 확인했습니다(`bug_bts_14037.sh`는 행 수와 권한 오류만 검증하며, `cbrd_27198`·`cbrd_27286`은 `Name` 컬럼으로 조회합니다).
- `debug` 및 `release`(`-Werror`) 빌드에서 `libcubrid`, `libcubridsa`, `libcubridcs`, `cub_server`, 유틸리티 전체 컴파일·링크 통과를 확인했습니다.
- `-DUNIT_TEST_RESOURCE_TRACKER=ON` 구성으로 `ctest --no-tests=error -R test_resource_tracker` 1/1 통과, `csql`에서 `SHOW CRITICAL SECTIONS`가 18행(`Index 0: 'WFG'`)에서 17행(`Index 0: 'LOG'` ~ `Index 16: 'ACCESS_STATUS'`)으로 바뀐 것과 `shell/_06_issues/_14_2h/bug_bts_14037` 통과를 확인했습니다.
- `monitor_waiting_thread=1`, `error_log_warning=yes` 설정으로 동시 `INSERT`/`COMMIT` 경합을 재현해 `CSECT_LOG`(`Index 0`) 대기 시 `CODE = -980` (`A thread is waiting in LOG ...`) 경고가 정상 기록됨을 확인했습니다.
- 동작 변경 없는 죽은 코드 정리이므로 신규 SQL/shell 테스트케이스는 추가하지 않았습니다.
