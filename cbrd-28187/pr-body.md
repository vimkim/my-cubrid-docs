https://jira.cubrid.org/browse/CBRD-28187

## Purpose

- OOS(Out-of-row Overflow Storage) 값을 읽을 때마다 `pgbuf_fix_if_not_deallocated`가 호출하는 sector 예약 확인(`disk_is_page_sector_reserved`)을 제거할 수 있는지, 아니면 비용을 줄여야 하는지 평가하고 개선합니다.
- 단순 제거는 안전하지 않습니다. `CBRD-26950`, continuation chunk에도 해제 허용 fix를 쓰는 `CBRD-27981`, 그리고 `develop`의 CDC·flashback 로그 디코딩 경로는 파일 파괴(`file_destroy`) 후 stale 페이지 읽기를 sector 확인으로 막아야 하기 때문입니다.
- AS-IS: `oos_fix_page_if_oos` 호출마다 `disk_is_page_sector_reserved_with_debug_crash`가 volume header와 `PAGE_VOLBITMAP` 페이지를 추가로 2번 `pgbuf_fix`/`pgbuf_unfix`합니다.
- TO-BE: 영구 볼륨의 sector allocation bitmap을 `disk_Cache`에 락-프리 원자적 스냅샷으로 캐시하여, 제거와 같은 page fetch 감소 효과를 내면서 해제/크래시/동시성 안전성을 유지합니다.

## Implementation

- `src/storage/disk_manager.h`, `src/storage/disk_manager.c`, `src/transaction/boot_sr.c`
  - `DISK_STAB_SNAPSHOT`과 `std::atomic<DISK_STAB_SNAPSHOT *> stab_snapshot`을 추가하고 `boot_restart_server`의 `log_initialize` 직후 `disk_stab_cache_load_all_volumes`로 영구 볼륨 bitmap을 적재합니다.
  - `disk_is_page_sector_reserved_with_debug_crash`가 캐시 준비 후에는 page fix 없이 스냅샷에서 `DISK_VALID`/`DISK_INVALID`를 반환하고, 교체·무효화된 이전 스냅샷은 `disk_cache_final`에서 일괄 해제해 동시 reader를 보호합니다.
  - `disk_format`, `disk_unformat`, `disk_volume_expand`, `disk_stab_unit_reserve`, `disk_stab_unit_unreserve` 및 redo/undo 복구 함수들과 `disk_check_volume` 검증/복구 경로를 캐시와 동기화했습니다(임시 볼륨과 복구 완료 전 경로는 기존 uncached 경로로 폴백).
- `src/storage/oos_file.cpp`, `src/storage/page_buffer.c`: 주석을 인메모리 sector 캐시 동작에 맞게 정리했습니다.
- `unit_tests/oos/test_oos_identity_stamp.cpp`, `unit_tests/oos/test_oos_server.cpp`, `unit_tests/oos/test_oos_server_crash_recovery.cpp`
  - 파괴된 파일 stale 읽기 시 sector fetch 0회 및 `ER_HEAP_OOS_CORRUPTED_RECORD` 반환, `oos_read`/`oos_read_many` sector fetch 0회, 예약·undo·파괴·`disk_check` 일치성, 크래시 복구, 동시 reader/writer 스레드 안전성 테스트를 추가했습니다.

## Remarks

- `release_gcc` 실측에서 200행 x 20KB `SELECT`의 OOS `fetch`는 800 → 400(-50.0%), 2,000행 x 20KB(10회 x 5회 중앙값)는 8000 → 4000(-50.0%, 실행시간 224.50 ms → 187.99 ms, `-16.3%`, server `instructions:u` `-23.0%`), 4,000행 x 4컬럼 x 5KB는 24000 → 8000(-66.7%, 실행시간 460.20 ms → 416.99 ms, `-9.4%`, server `instructions:u` `-17.3%`)로 개선되었습니다.
- 본 수정은 `disk_is_page_sector_reserved_with_debug_crash` 내부에 구현되어 PR #8954(`CBRD-27981`)의 continuation chunk와 reclaimer 경로에도 추가 변경 없이 그대로 적용됩니다.

### Test Plan

- `debug_gcc`: 컴파일 가능한 OOS·`pgbuf` 테스트 전체 74/74 통과, 최종 스타일 정리 후 핵심 테스트(`test_oos_identity_stamp`, `test_oos_server`, `test_oos_server_crash_recovery` + DB fixture) 7/7 통과(`develop` 기존 `heap_alloc_new_pages` 시그니처 불일치로 컴파일되지 않는 `test_oos_vacuum_server`, `test_oos_real_vacuum_server` 제외).
- `release_gcc_unit` (`RelWithDebInfo`, `-O2 -DNDEBUG`): `test_oos_identity_stamp`, `test_oos_server`, `test_oos_server_crash_recovery`, `test_oos_remove_file` 등 핵심 suite 13/13 통과.
- 상세 분석 및 안전성 증명 보고서: https://github.com/vimkim/my-cubrid-docs/blob/main/cbrd-28187/report.md
