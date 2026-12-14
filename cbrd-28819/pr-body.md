https://jira.cubrid.org/browse/CBRD-28819

## Purpose

- OOS(Out-of-row Overflow Storage) 파일 조회나 회수 지연으로 vacuum log block이 interrupted 되어도, 다음 재실행에서 이미 끝난 B-tree와 다른 heap 작업은 반복하지 않게 합니다.
- AS-IS: 한 heap의 `ER_VACUUM_OOS_LOOKUP_DEFERRED` 또는 `RVOOS_NOTIFY_VACUUM` 지연(`ER_VACUUM_OOS_LOOKUP_DEFERRED`, `ER_VACUUM_OOS_RECLAIM_DEFERRED`)이 블록 전체를 interrupted 로 남겨, 재실행마다 같은 블록의 모든 B-tree, `RVES_NOTIFY_VACUUM`, 정상 heap 까지 처음부터 다시 처리합니다.
- TO-BE: 블록이 OOS 지연으로만 interrupted 된 경우 실패한 heap VFID 집합을 메모리에 기록해 두고, 다음 재실행은 해당 heap 의 heap/notification 레코드만 다시 처리합니다.

## Implementation

- `src/query/vacuum_oos_retry_filter.hpp` (신규): 블록별 지연 heap VFID 집합을 `std::mutex` 로 보호해 보관하는 메모리 전용 `vacuum_oos_retry_filter` 클래스를 추가했습니다(`MAX_TRACKED_BLOCKS = 4096`, `MAX_HEAPS_PER_BLOCK = 256`). 모든 상태 갱신·조회 메서드는 `noexcept` 이며 OOM 이나 상한 초과 시 전체 블록 재실행으로 안전하게 폴백합니다.
- `src/query/vacuum.c`:
  - `vacuum_process_log_block` 은 interrupted 블록 재실행 시 필터가 있으면 `vacuum_process_log_record` 에 전달해 지연된 heap 의 MVCC heap/RVOOS_NOTIFY_VACUUM 레코드만 남기고 B-tree, LOB, 정상 heap 레코드는 건너뜁니다.
  - 로그 루프 전체와 `vacuum_heap` 이 OOS 지연 외 오류 없이 끝났을 때만(`log_loop_complete && can_narrow`) 필터를 등록하거나 축소 교체하고, 블록 완료 시 `on_vacuumed`, `vacuum_boot`/`vacuum_finalize` 시 `clear` 로 정리합니다.
  - `vacuum_process_log_record` 에서 필터 검사 전에 `worker->drop_files_version` 동기화를 유지해, 지연된 heap 이 `DROP TABLE` 된 뒤 재실행해도 `vacuum_is_file_dropped` 로 블록이 정상 완료됩니다.
  - 디스크, WAL 레코드, `VACUUM_DATA_ENTRY`, 시스템 파라미터 변경은 없으며, 재시작 뒤에는 기존과 같이 전체 블록을 `was_interrupted = true` 로 다시 처리합니다.
- 시험(`unit_tests/oos/`):
  - `test_oos_vacuum_retry_filter.cpp`: 중복 제거, 상한 폴백, 부분 해소 축소(`{H1, H2} -> {H2}`), 무효 입력 무시 등 순수 로직 단위 테스트 7건을 추가했습니다.
  - `test_oos_real_vacuum_server.cpp`, `CMakeLists.txt`: 실제 `SERVER_MODE` vacuum 에서 heap 조회 지연과 `RVOOS_NOTIFY_VACUUM` 지연 시 B-tree vacuum 과 무관한 heap 이 첫 실행 1회만 수행되는지, 두 heap 중 하나 해소 시 1개로 줄어드는지, 지연 중 `DROP TABLE` 시 필터가 비워지는지 검증하는 4건을 추가했습니다.

## Remarks

- 검증(Debug 단위 테스트 포함 빌드): `ctest` 93개 테스트 모두 통과(`test_oos_vacuum_retry_filter` 7/7, `test_oos_real_vacuum_narrow_retry` 4/4 포함).
- shell 회귀 확인: `cbrd_27780`, `cbrd_27781`, `cbrd_27966`, `cbrd_27966_1` 모두 통과.
- 재실행 간격 back-off([CUBRID/cubrid#9124](https://github.com/CUBRID/cubrid/pull/9124)) 및 release 페이지 건너뛰기([CUBRID/cubrid#8533](https://github.com/CUBRID/cubrid/pull/8533))와 책임이 분리되어 있으며, `vacuum_heap` 은 OOS 지연 외 오류가 발생하면 필터를 갱신하지 않습니다.
