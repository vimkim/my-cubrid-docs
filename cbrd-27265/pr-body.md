https://jira.cubrid.org/browse/CBRD-27265

## Purpose

- 페이지 버퍼(`src/storage/page_buffer.c`)의 `CUBRID_DEBUG` 추가 진단 빌드 오류와, 데이터 페이지 암호화(TDE)가 적용된 페이지의 할당 해제 보상 복구(`pgbuf_rv_dealloc_undo_compensate ()`)에서 초기화되지 않은 페이지 위치 식별자(`VPID`)를 로그로 출력하는 결함을 수정합니다.
- AS-IS: `CUBRID_DEBUG`를 정의하면 삭제된 풀 필드·버퍼 제어 블록(BCB) 필드 참조, 오타(`consistenet_str`), `const` 인자 불일치로 컴파일이 실패하고, 버퍼 가드 오프셋이 페이지 끝 워터마크와 겹치며, `pgbuf_rv_dealloc_undo_compensate ()`는 TDE 디버그 로그에 대입하지 않은 지역 `VPID` 값을 출력합니다.
- TO-BE: `SERVER_MODE`와 `SA_MODE`에서 `src/storage/page_buffer.c`의 `CUBRID_DEBUG` 진단 경로가 경고 없이 컴파일되며, 가드·덤프·미로그 경고 경로의 결함(워터마크 겹침, BCB mutex 재귀 잠금, 미초기화 LSA 되돌림, 부분 초기화 `bcb_locks` 역참조)이 제거되고, TDE 보상 복구 디버그 로그가 실제 복구 대상 페이지의 `VPID`를 출력합니다.

## Implementation

- `src/storage/page_buffer.c`
  - `pgbuf_dump ()`에서 제거된 `volinfo_*` 덤프 블록을 삭제하고, `get_fcnt (&bufptr->atomic_latch)`와 `pgbuf_zone_str (pgbuf_bcb_get_zone (bufptr))`로 갱신했으며, `pgbuf_unfix_all ()`과 `pgbuf_dump ()`의 `consistenet_str` 오타를 `consistent_str`로 수정했습니다.
  - 읽기 전용 원자 latch 접근자(`get_fcnt`, `get_waiter_exists`, `get_latch`, `get_impl`)의 매개변수를 `const PGBUF_ATOMIC_LATCH *`로 바꾸어 `pgbuf_is_consistent ()`와의 `const` 불일치를 해결했습니다.
  - `PGBUF_FIND_BUFFER_GUARD`와 `pgbuf_copy_buffer_alloc ()`의 가드 위치를 `IO_PAGESIZE` 뒤(`(char *) &(bufptr)->iopage_buffer->iopage + IO_PAGESIZE`)로 맞춰 페이지 끝 워터마크(`prv2`) 겹침을 없앴습니다.
  - `pgbuf_unfix ()`의 `CUBRID_DEBUG` 분기에서 미초기화 `restart_lsa` 중복 호출과 페이지 LSA/`oldest_unflush_lsa`를 재시작 LSA로 되돌리는 갱신을 제거하고 `pgbuf_dump ()` 호출 전후로 BCB mutex를 해제·재획득하도록 고쳤으며, `pgbuf_dump_if_any_fixed ()`에 `pgbuf_Pool.BCB_table == NULL` 및 `SERVER_MODE` `pgbuf_Monitor_locks && pgbuf_Pool.monitor.bcb_locks == NULL` 가드를 추가했습니다.
  - `pgbuf_rv_dealloc_undo_compensate ()`가 `#if !defined(NDEBUG)` TDE 로그 분기 안에서 `pgbuf_get_vpid (rcv->pgptr, &vpid)`로 실제 대상 페이지의 `VPID`를 읽어 출력하도록 수정했습니다.
- `src/storage/page_buffer.h`, `src/storage/page_buffer.c`, `unit_tests/page_buffer/`, `unit_tests/CMakeLists.txt`, `unit_tests/AGENTS.md`
  - `CUBRID_UNIT_TEST_ENABLED` 전용 테스트 헬퍼 `pgbuf_test_set_copy_buffer_vpid ()`와 Catch2 단위 테스트 `test_page_buffer` (`UNIT_TEST_PAGE_BUFFER`)를 추가해 TDE 암호화/비암호화 페이지 보상 복구, 저장 본문 복원, `CUBRID_DEBUG` 가드 비겹침, `$CUBRID` 미설정 단독 실행 폴백을 검증했습니다.

## Remarks

- 엔진 전체를 `-DCUBRID_DEBUG`로 빌드하면 이 이슈 범위 밖인 `src/object/work_space.c`의 기존 컴파일 오류(`WS_MAP_CONTINUE_ON_ERROR`, `stauts`)가 남아 있습니다. 또한 `CUBRID_DEBUG` 경로에는 기존 결함(예: `page_validation_level=all`에서의 `PGBUF_BCB_TO_VACUUM_FLAG` assert, 비기본 페이지 크기 DB의 `deletedb` 가드 오프셋, `pgbuf_is_consistent ()`의 TDE 디스크·메모리 직접 비교)이 별도 남아 있으므로, 이번 PR의 확인 범위는 `src/storage/page_buffer.c`의 `SERVER_MODE`/`SA_MODE` 컴파일과 수정된 가드·덤프·TDE 복구 로그 경로에 한정됩니다.
- SQL·Shell 테스트는 추가하지 않았습니다. `CUBRID_DEBUG` 빌드 경로와 `!NDEBUG`·hidden 파라미터(`er_log_tde=yes`) 조건의 보상 복구 디버그 로그는 SQL 질의나 비결정적 강제 종료 타이밍으로 안정적으로 재현할 수 없어 결정적 단위 테스트(`test_page_buffer`)로 검증했습니다.

### Test Plan

- `src/storage/page_buffer.c` `-DCUBRID_DEBUG -fsyntax-only` 및 `-DCUBRID_DEBUG -O2 -Wall -fsyntax-only` (`SERVER_MODE`, `SA_MODE`): 수정 전 `SERVER_MODE` 13건·`SA_MODE` 11건 실패, 수정 후 두 모드 모두 0 error / 0 warning 통과.
- `test_page_buffer` (Debug 빌드 `ctest --no-tests=error -R test_page_buffer`): 수정 전 스택 오염 상태에서 `VPID` 불일치로 실패, 수정 후 실제 대상 `VPID`(`7|12345`, `3|67890`)를 출력하며 `$CUBRID` 설정/미설정(`env -u CUBRID`) 모두 3개 테스트 케이스(21 assertions) 통과.
- `test_page_buffer` (Release 빌드 `RelWithDebInfo` `-Werror`, `cubrid`·`cubridsa`·`test_page_buffer` 빌드 및 `ctest`): 3개 테스트 케이스 통과.
- `test_page_buffer` (`page_buffer` 대상 `-DCUBRID_DEBUG` 빌드): 가드/워터마크 비겹침 검증 포함 `$CUBRID` 설정/미설정 모두 4개 테스트 케이스(30 assertions) 통과.
