# CBRD-28187: OOS 읽기 sector 예약 확인 제거/경량화 안전성 평가 및 영구 볼륨 bitmap 캐시

- 대상 티켓: [CBRD-28187](https://jira.cubrid.org/browse/CBRD-28187)
- 관련 티켓/PR: [CBRD-26950](https://jira.cubrid.org/browse/CBRD-26950), [CBRD-27981](https://jira.cubrid.org/browse/CBRD-27981) ([CUBRID/cubrid#8954](https://github.com/CUBRID/cubrid/pull/8954)), `CBRD-27237` / `CBRD-27781` (PR #8434), `CBRD-27579` (PR #8182), `CBRD-26939` (PR #8913)
- 분석 일자: 2026-12-08 (Asia/Seoul)
- 기준 베이스: `CUBRID/cubrid` `develop` (`e228a2a9d0`)
- 구현 커밋: `vimkim/cubrid:CBRD-28187` (`e4c3c1ccb708ed7684ab0ef68b93d5116a1155a1`)

## Purpose

- **핵심 질문**: PR #8434(`CBRD-27237`/`CBRD-27781`)와 PR #8182(`CBRD-27579`)가 `develop`에 반영된 뒤, OOS(Out-of-row Overflow Storage) 읽기 함수 `oos_fix_page_if_oos`에서 사용하는 `pgbuf_fix_if_not_deallocated`의 sector 예약 확인(`disk_is_page_sector_reserved`)을 **단순 제거**할 수 있는지, 아니면 **경량화**해야 하는지 평가하고 검증합니다.
- **결론 요약**:
  1. **단순 제거는 불가(UNSAFE)**: `CBRD-26950`, `CBRD-27981`(PR #8954), 그리고 현재 `develop`의 CDC·flashback 로그 이미지 디코딩 경로가 파일 파괴(`file_destroy`)·해제 페이지에 대한 sector 확인에 의존하므로, 단순 제거 시 Debug 빌드에서는 assert 실패가, Release 빌드에서는 파괴된 파일 페이지 바이트를 읽을 위험이 있습니다.
  2. **영구 볼륨 sector bitmap 인메모리 캐시로 경량화(SAFE, 채택)**: `disk_Cache`에 볼륨별 `std::atomic<DISK_STAB_SNAPSHOT *> stab_snapshot`을 도입해 restart recovery 이후 `disk_is_page_sector_reserved_with_debug_crash`가 volume header 페이지(`DISK_VOLHEADER_PAGE`)와 sector table 페이지(`PAGE_VOLBITMAP`) 2회 `pgbuf_fix` 없이 락-프리 원자적 읽기로 sector 예약 여부를 판정하도록 바꿨습니다. 제거와 동일한 OOS 페이지 fetch 감소(-50.0% ~ -66.7%)를 달성하면서 해제/크래시/동시성 안전성을 그대로 유지합니다.
- AS-IS: `oos_fix_page_if_oos`가 `pgbuf_fix_if_not_deallocated`를 호출할 때마다 `disk_is_page_sector_reserved_with_debug_crash`가 매번 volume header 페이지와 `PAGE_VOLBITMAP` 페이지를 추가로 `pgbuf_fix`/`pgbuf_unfix`하고 인터럽트/대기 설정을 왕복 변경합니다.
- TO-BE: restart recovery 완료 시(`boot_restart_server`) 영구 볼륨의 sector allocation bitmap을 `disk_Cache->vols[volid].stab_snapshot`에 적재하고 모든 bitmap 변경·복구·볼륨 확장/해제 경로와 동기화하여, 이후 OOS/page_buffer 확인이 추가 page fix 없이 인메모리 캐시에서 처리됩니다.

### 단순 제거가 불가능한 근거 (`CBRD-26950`, `CBRD-27981`, `develop` 코드 재검증)

1. **`CBRD-26950` 및 OOS 명세 계약**: OOS 읽기와 reclaimer의 page fix는 해제되거나 파괴된 페이지(`file_destroy`로 sector가 반납된 페이지)를 만나도 debug page validation assert로 비정상 종료하지 않고 `ER_HEAP_OOS_CORRUPTED_RECORD` 등 오류로 정리되도록 계약되어 있습니다. `file_destroy` 경로는 해당 sector의 버퍼 풀 페이지만 폐기(`pgbuf_discard_pages_of_sectors`)하고 디스크 페이지 타입을 `PAGE_UNKNOWN`으로 덮어쓰지 않으므로, sector 예약 확인을 제거하면 체크포인트된 구 페이지 바이트가 Release 빌드(`-DNDEBUG`)에서 그대로 반환되거나 Debug 빌드에서 페이지 검증 assert에 걸립니다.
2. **`CBRD-27981` (PR #8954) continuation chunk 확장**: tail-first reclaim과 snapshot 없는 reader가 겹칠 때 head chunk뿐만 아니라 continuation chunk도 재사용·해제될 수 있어, PR #8954는 continuation chunk에도 `oos_fix_page_if_oos`를 적용합니다. 따라서 `disk_is_page_sector_reserved` 자체를 캐시로 경량화하면 현재 head 경로는 물론 PR #8954의 continuation chunk와 reclaimer 호출까지 추가 수정 없이 동일한 비용 절감 효과를 얻습니다.
3. **현재 `develop`의 무잠금(snapshot-less) reader**: PR #8913(`CBRD-26939`) 병합 전 기준으로 CDC(`cdc_make_dml_loginfo`, `src/transaction/log_manager.c`)와 flashback(`src/transaction/flashback.c`)이 class lock이나 MVCC snapshot 없이 로그 이미지의 `heap_attrinfo_read_dbvalues`를 통해 OOS 값을 디코딩하므로, 동시 `DROP TABLE`(`file_destroy`)과 겹칠 수 있습니다.
4. **기각 후보 3개 경로(`develop` `e228a2a9d0` 재확인)**:
   - 병렬 스캔 중 stored procedure `COMMIT`: `sp_check_statement_allowed` 및 `xtran_end_is_refused_or_aborted` / `lock_group_has_open_section`(`src/transaction/transaction_sr.c`)에 의해 차단됨을 확인.
   - `_db_ha_apply_info` / `_db_serial` 무잠금 조회: 시스템 카탈로그 테이블이라 `DROP TABLE` 대상이 아님(단일 페이지 해제는 sector를 유지하고 `PAGE_UNKNOWN`으로 마킹).
   - Standalone(SA) stored function 내부 DML: PR #8182 Rules 1–3(`src/sp/sp_context_rules.cpp`)과 `crsr28187_bench` 실행 확인(`Cannot perform COMMIT inside a query or DML statement.`)으로 차단됨을 확인.
   - 또한 `crsr28187_bench`에서 `UPDATE` 후 `ROLLBACK` / `ROLLBACK TO SAVEPOINT` 및 WAL 전진 + vacuum 대기로 `CBRD-27237` 보호가 20,000B 행에서 정상 동작함을 재확인.

## Implementation

### 1. 인메모리 sector bitmap 스냅샷 (`src/storage/disk_manager.h`, `src/storage/disk_manager.c`)

- **자료 구조**:
  - `DISK_STAB_SNAPSHOT`: `sys_lastpage`, `nsect_max`, `n_units`, `std::atomic<DKNSECTS> nsect_total`, `std::atomic<DISK_STAB_UNIT> *units`, `retired_next`를 보관합니다.
  - `DISK_CACHE_VOLINFO::stab_snapshot`: `std::atomic<DISK_STAB_SNAPSHOT *>` 포인터로 각 볼륨의 스냅샷을 가리킵니다.
  - `DISK_CACHE::stab_retired` + `mutex_stab_retire`: 스냅샷 교체/무효화 시 기존 스냅샷을 즉시 `free`하지 않고 은퇴 리스트에 적재했다가 서버 종료 시(`disk_cache_final`) 일괄 해제하여, 동시 락-프리 reader가 참조 중 UAF(Use-After-Free)를 겪지 않도록 설계했습니다.
- **적재 시점 (`src/transaction/boot_sr.c`)**:
  - `boot_restart_server`에서 `log_initialize (...)` 직후(크래시 복구·로그 재생이 끝난 시점) `disk_stab_cache_load_all_volumes (thread_p)`를 호출해 모든 영구 볼륨(`DB_PERMANENT_VOLTYPE`)의 sector bitmap을 캐시에 올립니다.
  - 복구 중이나 캐시가 아직 준비되지 않았을 때, 혹은 임시 볼륨(`DB_TEMPORARY_VOLTYPE`)과 같이 캐시 대상이 아닌 볼륨은 `snap == NULL`이므로 기존 `disk_is_page_sector_reserved_uncached` 경로로 안전하게 폴백합니다. (임시 볼륨은 `boot_remove_temp_volume` 등이 `disk_unformat` 대신 `fileio_unformat`으로 제거할 수 있어 의도적으로 캐시 대상에서 제외했습니다.)
- **동시성 및 변경 동기화 경로**:
  - `disk_is_page_sector_reserved_with_debug_crash`: `pageid < 0` 검사 후 `snap != NULL`이면 `std::memory_order_acquire`로 `snap`, `nsect_total`, `units[unit_index]`를 읽어 page fix와 인터럽트/대기 상태 변경 없이 `DISK_VALID` / `DISK_INVALID`를 판정합니다.
  - 모든 영구 볼륨 생성·삭제·확장·sector 예약/해제 및 로그 복구 경로에 캐시 반영 훅을 추가했습니다:
    - 볼륨 생성/초기화: `disk_format` (`DB_PERMANENT_VOLTYPE` → `disk_stab_cache_init_vol`)
    - 볼륨 제거/복구 무효화: `disk_unformat`, `disk_rv_undo_format`, `disk_rv_redo_init_map` (`disk_stab_cache_invalidate_vol`)
    - 볼륨 확장/축소: `disk_volume_expand`, `disk_rv_volhead_extend_redo`, `disk_rv_volhead_extend_undo` (`disk_stab_cache_set_nsect_total`)
    - Sector 예약/해제: `disk_stab_unit_reserve`, `disk_rv_reserve_sectors`, `disk_rv_unreserve_sectors`, `disk_stab_unit_unreserve` (`disk_stab_cache_store_unit`)
  - 무결성 검증/복구(`disk_check_volume`): `DISK_VALID` 영구 볼륨에 대해 캐시의 헤더(`sys_lastpage`, `nsect_total`, `nsect_max`)와 모든 sector unit을 디스크 bitmap과 대조하고, `repair == true` 시 복구하며 불일치 시 오류를 보고합니다.
- **단위 테스트 브리지 및 주석 정리 (`src/storage/oos_file.cpp`, `src/storage/page_buffer.c`)**:
  - `CUBRID_UNIT_TEST_ENABLED` 빌드용 브리지 `bridge_disk_stab_cache_is_ready`, `bridge_disk_is_page_sector_reserved_uncached`를 추가했습니다.
  - `oos_fix_page_if_oos`, `oos_read_many`, `pgbuf_fix_if_not_deallocated_with_caller`의 구 주석을 캐시 동작에 맞게 갱신했습니다.

### 2. 추가 단위/회귀 테스트

- `unit_tests/oos/test_oos_identity_stamp.cpp`:
  - `StaleReadOfDestroyedFileAfterFlushFailsCleanlyWithZeroSectorFetches`: OOS 파일 파괴 + 더티 페이지 flush + 트랜잭션 종료 후 stale 참조로 `oos_read` 시 sector check page fetch 0회로 `ER_HEAP_OOS_CORRUPTED_RECORD`를 반환하는지 검증.
  - `OosReadCostsZeroExtraSectorCheckPageFetches`: `oos_read` 및 2건 그룹 `oos_read_many`가 sector check용 추가 page fetch 없이 동작하는지 검증.
  - `SectorCacheMatchesDiskAcrossReserveUndoDestroyAndCheck`: sector 예약, undo, 파일 파괴, `disk_check` 전 구간에서 캐시 판정과 uncached 디스크 판정이 일치하는지 검증.
- `unit_tests/oos/test_oos_server_crash_recovery.cpp`:
  - 서버 크래시 복구 및 `xheap_destroy` + commit + 읽기 불가 검증 전후로 `bridge_disk_stab_cache_is_ready (0)`와 `disk_check (thread_p, false) == DISK_VALID`를 검증.
- `unit_tests/oos/test_oos_server.cpp`:
  - `ConcurrentSectorReserveUnreserveAndOosReadsStayConsistent`: 2개 reader 스레드가 락-프리 sector 확인과 `oos_read`를 반복하는 동안 writer 스레드가 OOS 파일 생성/삽입/커밋/파괴(sector 예약·해제) 15회 반복 시 오류 0건 및 최종 `disk_check == DISK_VALID` 확인.

## Remarks

### Release 빌드 성능 측정 (Before vs After)

- 측정 환경: `release_gcc` (`RelWithDebInfo`, `-O2 -DNDEBUG`), DB `cbrd28187_bench` (`data_buffer_size=512M`, `enable_string_compression=no`), 버퍼 풀 예열 후 `SET TRACE ON` 단일 스캔 + 10회 스캔 블록 x 5회 `perf stat -e instructions:u,cycles:u` (`cub_server` PID 대상) 중앙값 비교.

| 워크로드 | 지표 | Before (`e228a2a9d0`) | After (`CBRD-28187`) | 변화 |
| --- | --- | --- | --- | --- |
| `t200` (200행 x 20KB, 5회 평균 `SHOW TRACE`) | `SELECT fetch` / `oos fetch` | `802` / `800` | `402` / `400` | **-50.0%** |
| `t2000_20k` (2,000행 x 20KB, 2-chunk chain) | `SELECT fetch` / `oos fetch` | `8010` / `8000` | `4010` / `4000` | **-50.0%** (`oos`) |
| `t2000_20k` (10회 스캔/iter, 5 iter 중앙값) | Wall time (`ms`) | `224.50` | `187.99` | **-16.3%** |
| `t2000_20k` (10회 스캔/iter, 5 iter 중앙값) | `instructions:u` | `156,782,978` | `120,677,181` | **-23.0%** |
| `t2000_20k` (10회 스캔/iter, 5 iter 중앙값) | `cycles:u` | `397,460,700` | `331,407,662` | **-16.6%** |
| `t4000_4col` (4,000행 x 4 OOS 컬럼 x 5KB) | `SELECT fetch` / `oos fetch` | `24042` / `24000` | `8042` / `8000` | **-66.7%** (`oos`) |
| `t4000_4col` (10회 스캔/iter, 5 iter 중앙값) | Wall time (`ms`) | `460.20` | `416.99` | **-9.4%** |
| `t4000_4col` (10회 스캔/iter, 5 iter 중앙값) | `instructions:u` | `830,316,235` | `686,788,464` | **-17.3%** |
| `t4000_4col` (10회 스캔/iter, 5 iter 중앙값) | `cycles:u` | `993,587,157` | `870,436,376` | **-12.4%** |

### Test Plan

- 스타일 검사: `.github/workflows/codestyle.sh` (GNU indent 2.2.11 + astyle 3.1) 및 `git diff --check` 기준 수정된 8개 파일 전체 무결점.
- `debug_gcc` 빌드/테스트:
  - 컴파일 가능한 전체 OOS·`pgbuf` CTest 74건(core 14건 + SQL/workspace/reuse/concurrent 등 53건 + fixture/trigger threshold 5건, 일부 setup/cleanup 중복 포함 3회 실행) 모두 통과(0건 실패).
  - 최종 스타일 편집 이후 재빌드·재실행한 핵심 테스트(`test_oos_identity_stamp`, `test_oos_server`, `test_oos_server_crash_recovery` + DB fixture 포함 7/7) 100% 통과.
  - 참고: `develop`에 이미 존재하던 `test_oos_vacuum_server`, `test_oos_real_vacuum_server` 2개 타깃(CTest 8건)은 `heap_alloc_new_pages` 인자 수 불일치로 컴파일되지 않아 제외했습니다.
- `release_gcc_unit` (`RelWithDebInfo`, `-O2 -NDEBUG`) 빌드/테스트:
  - 위 `develop` 기존 vacuum 테스트 2개 타깃을 제외한 1799/1801 타깃 컴파일 성공.
  - `ctest --no-tests=error -R '^(oos_setup_db|oos_cleanup_db|oos_setup_server_crash_db|oos_cleanup_server_crash_db|test_oos_identity_stamp|test_oos_server|test_oos_server_crash_recovery|test_oos_remove_file|test_oos_remove_file_server|test_oos|test_oos_delete|test_oos_delete_server|test_pgbuf_conditional_latch_server)$'`: 13/13 (100%) 통과.
  - 참고: `release_gcc` 최종 스타일 반영 빌드에서는 본 변경 3줄(들여쓰기)만 수정된 뒤 `release_gcc`와 `debug_gcc`를 재빌드해 핵심 7/7 CTest를 재통과시켰습니다.
