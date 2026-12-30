https://jira.cubrid.org/browse/CBRD-27266

## Purpose

페이지 버퍼(메모리 캐시) 관련 통계에서 논리 페이지 플러시(디스크 반영 요청), 물리 디스크 I/O(실제 읽기·쓰기), 교체 후보 페이지 집계 의미를 코드와 일치시킵니다.

- AS-IS: `pgbuf_claim_bcb_for_fix()`와 `pgbuf_bcb_flush_with_wal()`가 디스크 I/O나 TDE 복호화가 실패한 경우까지 `Num_data_page_ioreads`·`Num_data_page_iowrites`를 올리고, `Num_data_page_writes`(`PSTAT_PB_FLUSH_PAGE_FLUSHED`)는 `PB_VICTIMIZATION` 추적 플래그가 켜진 경우에만 집계됩니다. 또한 `SHOW PAGE BUFFER STATUS`의 `Victim_candidate_pages`가 `PGBUF_BCB_DIRTY_FLAG`만 검사해 실제 교체 후보 마스크(`PGBUF_BCB_INVALID_VICTIM_CANDIDATE_MASK`)와 어긋납니다.
- TO-BE: `Num_data_page_ioreads`·`Num_data_page_iowrites`는 성공한 I/O(DWB 메모리 히트 포함, 실패한 I/O·복호화 제외)만 집계하고, `Num_data_page_writes`는 추적 플래그와 무관하게 논리 페이지 플러시 시 항상 집계합니다. `Victim_candidate_pages`는 실제 교체 후보 마스크를 기준으로 집계하며, `Free_pages`/`Clean_pages` 중첩은 하위 호환을 위해 유지하고 코드 주석에 명시합니다.

## Implementation

- `src/storage/page_buffer.c`:
  - `pgbuf_claim_bcb_for_fix()`에서 `PSTAT_PB_NUM_IOREADS` 증가를 `read_failed` 및 `tde_decrypt_data_page()` 실패 분기 이후로 이동했습니다(DWB 메모리 사본 읽기는 기존과 같이 버퍼 미스 기준으로 유지).
  - `pgbuf_bcb_flush_with_wal()`에서 `PSTAT_PB_NUM_IOWRITES`는 `fileio_write()` 성공 분기에서만 증가시키고, `PSTAT_PB_FLUSH_PAGE_FLUSHED`의 `PERFMON_ACTIVATION_FLAG_PB_VICTIMIZATION` 가드를 제거해 DWB·비DWB 플러시 모두 논리 플러시 건수를 집계합니다.
  - `pgbuf_scan_bcb_table()`의 `Victim_candidate_pages` 조건을 `(flags & PGBUF_BCB_INVALID_VICTIM_CANDIDATE_MASK) == 0`으로 변경하고, `Free_pages`와 `Clean_pages` 중첩 유지 의도를 주석으로 남겼습니다.
  - `CUBRID_UNIT_TEST_ENABLED` 빌드용 테스트 브리지(`bridge_pgbuf_flush_unlatched_page()`, `bridge_pgbuf_scan_victim_candidate_pages()`, `bridge_pgbuf_test_toggle_lru3_victim_flags()`)를 정리·추가했습니다.
- `src/storage/double_write_buffer.cpp`:
  - `dwb_write_block()`에서 `count_writes > 0`일 때만 `PSTAT_PB_NUM_IOWRITES`를 더하고, 블록 중간 `fileio_write()` 실패 시 직전까지 성공한 쓰기 건수를 통계에 반영한 뒤 에러를 반환합니다.
- `src/parser/show_meta.c`, `src/storage/page_buffer.c` (`pgbuf_start_scan()`):
  - `SHOW PAGE BUFFER STATUS` 메타데이터·주석에 `Num_data_page_writes`(논리 플러시)와 `Num_data_page_iowrites`(물리 I/O) 구분 및 `Free_pages`/`Clean_pages` 중첩을 명시했습니다.
- `unit_tests/oos/CMakeLists.txt`, `unit_tests/oos/test_pgbuf_stats.cpp`, `unit_tests/oos/test_pgbuf_stats_server.cpp`:
  - `SA_MODE`/`SERVER_MODE`(DWB/Non-DWB)에서 실패 I/O 미집계, 논리·물리 쓰기 구분, `Victim_candidate_pages` 플래그 일치를 검증하는 단위 테스트 3종을 추가했습니다.

## Remarks

- 검증 결과:
  - `.github/workflows/codestyle.sh`: 수정 대상 파일 포맷 차이 없음.
  - `ctest --no-tests=error -R "^(test_pgbuf_stats|test_pgbuf_oldest_unflush_lsa_server|test_pgbuf_conditional_latch_server)"`: 7/7 통과(`test_pgbuf_stats`, `test_pgbuf_conditional_latch_server`, `test_pgbuf_oldest_unflush_lsa_server`, `test_pgbuf_stats_server_dwb`, `test_pgbuf_stats_server_nodwb` 및 DB setup/cleanup).
  - CTP `shell` 스위트(Release/Debug 빌드): 신규 `shell/_40_guava/cbrd_27266` 및 기존 회귀 `cbrd_22803`, `cbrd_20145_2` 모두 통과.
- 후속 작업: 엔진 PR 머지 후 `cubrid-manual`에 `SHOW PAGE BUFFER STATUS`(`Free_pages`/`Clean_pages` 중첩, `Page_size`, deprecated 컬럼) 및 `statdump`(`Num_data_page_writes`·`Num_data_page_iowrites`) 문서 반영 예정.
