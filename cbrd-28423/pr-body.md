https://jira.cubrid.org/browse/CBRD-28423

## Purpose

- 온라인 백업(`backupdb -C`) 시 로그를 디스크에 먼저 기록한 뒤 vacuum(더 이상 필요 없는 이전 버전 데이터를 정리하는 백그라운드 작업)의 보존 로그 페이지 위치(`keep_from_log_pageid`)를 읽으면, 복구에 꼭 필요한 이전 아카이브 로그가 백업에서 빠질 수 있는 문제를 해결합니다.
- AS-IS: `logpb_backup ()` (`src/transaction/log_page_buffer.c`)가 `LOG_CS`를 잡은 상태에서 `logpb_flush_pages_direct ()`와 `logpb_flush_header ()`를 먼저 호출한 뒤 `vacuum_min_log_pageid_to_keep ()`를 읽습니다. `vacuum_master`는 `LOG_CS` 없이 로그 버퍼(`prior_list`)에 `RVVAC_DATA_*` 로그를 추가하고 `keep_from_log_pageid`를 아카이브 경계 너머로 앞당길 수 있어, 백업이 해당 `RVVAC_DATA_*` 레코드는 활성 로그에 포함하지 못하면서 새 `keep_from_log_pageid`만 반영해 이전 아카이브를 누락할 수 있습니다. 이렇게 만든 백업은 `restoredb` 후 서버 기동 시 `ER_LOG_NOTIN_ARCHIVE`(-97) 및 `LOG FATAL ERROR`(-644)로 중단됩니다.
- TO-BE: `logpb_backup ()`가 `LOG_CS` 진입 직후 `logpb_flush_pages_direct ()` 호출 **전**에 `vacuum_min_log_pageid_to_keep ()`를 스냅샷해 백업 아카이브 범위를 결정하므로, 활성 로그에 반영된 vacuum 상태에 대응하는 아카이브가 항상 함께 백업됩니다.

## Implementation

- `src/transaction/log_page_buffer.c`, `src/transaction/log_impl.h`:
  - `logpb_backup ()`에서 `vacuum_disable=no`일 때 `logpb_flush_pages_direct ()` 실행 전에 `vacuum_min_log_pageid_to_keep ()`를 읽어 `vacuum_first_pageid`에 저장하고, flush 이후 기존 `else` 분기에서 이 값을 사용합니다.
  - 충돌 복구 헤더 기준 아카이브(`first_arv_needed`)와 vacuum 보존 아카이브(`min_arv_required_for_vacuum`)를 합산하는 `logpb_backup_resolve_vacuum_first_arv ()` 헬퍼를 분리했습니다.
- `src/query/vacuum.c`, `src/query/vacuum.h`:
  - `vacuum_data::keep_from_log_pageid`를 `std::atomic<LOG_PAGEID>`로 바꾸고 `vacuum_min_log_pageid_to_keep ()`(acquire)와 `vacuum_update_keep_from_log_pageid ()`(release)의 스레드 간 가시성을 보장했습니다.
  - `vacuum_consume_buffer_log_blocks ()`에서 `vacuum_update_keep_from_log_pageid ()`를 `RVVAC_DATA_APPEND_BLOCKS` `log_sysop_commit ()` 이후로 옮겨, `prior_list`에 로그가 들어가기 전 `keep`이 먼저 앞당겨지지 않도록 맞췄습니다.
  - Debug 빌드 전용 결함 주입 포인트 `FI_TEST_LOG_MANAGER_BACKUP_VACUUM_KEEP_RACE` (`500003`, `src/base/fault_injection.h`)를 추가해 백업 flush 직후와 vacuum `keep` 전진 직전의 겹침을 결정적으로 재현합니다.
- `unit_tests/log_recovery/`: `logpb_backup_resolve_vacuum_first_arv ()` 경계값과 `keep_from_log_pageid` release/acquire 스레드 간 순서 보장을 검증하는 `test_backup_vacuum_keep.cpp`를 추가했습니다.

## Remarks

### Test Plan

- **Unit test (`ctest -R test_log_recovery`)**: `-DUNIT_TEST_LOG_RECOVERY=ON` 빌드에서 `test_backup_vacuum_keep` 포함 전체 1건 통과 확인.
- **Shell TC (debug / release)**: `shell/_06_issues/_26_2h/cbrd_28423/cases/cbrd_28423.sh` (CTP)
  - Debug 수정 전(FI `500003` 활성, pre-flush 스냅샷만 제외): `restored archives: 1 2 3 4`로 아카이브 0 누락, 복구 서버 기동 시 `ERROR CODE = -97` (`unable to find log page 1085 in log archives`), `ERROR CODE = -644` (`LOG FATAL ERROR: log_fetch_from_archive`) 발생(`NOK`).
  - Debug 수정 후: FI `500003` 레이스 랑데부 오버랩·아카이브 0 보존·복구 서버 정상 기동 및 `t_keep=100` 확인 2/2 통과(`OK`).
  - Release 수정 후(`RelWithDebInfo`, `-Werror`): 2/2 통과(`OK`).
  - 기존 회귀 TC `shell/_40_guava/cbrd_28142/cases/cbrd_28142.sh`: debug 1/1 통과(`OK`).

### Notes

- **후속 분리 항목**: 같은 패턴의 `logpb_remove_archive_logs*` 삭제 레이스(아카이브 삭제 전 `LOG_CS`·로그 flush 부재)와 `boot_sr.c`의 `xvacuum ()` 반환값 미확인 문제는 별도 이슈로 분리해 후속 진행합니다.
- **11.x 백포트 참고**: 본 수정은 `CBRD-25561`(#7197)로 도입된 `logpb_backup ()`의 아카이브 선택 전 `logpb_flush_pages_direct ()` 호출을 전제로 하므로, 해당 변경이 없는 11.4 등 유지보수 브랜치로 백포트할 때는 아카이브 선택 전 로그 flush 선행 여부를 함께 검토해야 합니다.
