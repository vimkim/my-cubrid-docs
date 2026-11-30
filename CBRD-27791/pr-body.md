https://jira.cubrid.org/browse/CBRD-27791

## Purpose

AS-IS:
OOS(Out-of-row Overflow Storage) 컬럼을 포함한 대용량 테이블을 순차 스캔할 때 각 레코드를 평가하는 시점마다 OOS 청크 페이지를 개별적으로 고정(fix)하여 읽기 요청이 분산되고 I/O 대기 및 문맥 전환 비용이 커집니다.

TO-BE:
sector 순서 순차 heap scan(`S_HEAP_SCAN`, `hsidp->sector_order == true`)에서 이후 소비될 heap 페이지의 OOS VPID를 미리 수집하고 `pgbuf_read_ahead` 기반 슬라이딩 윈도우 read-ahead를 발행해 디스크 읽기 대기 시간을 숨깁니다.

## Implementation

- `src/base/system_parameter.h`, `src/base/system_parameter.c`: 런타임 제어 파라미터 `oos_read_ahead_pages` (`PRM_ID_OOS_READ_AHEAD_PAGES`, 기본값 `16`, 범위 `0..256`)를 `prm_Def[]` 말미에 추가해 Java PL 파라미터 서수를 유지하고 런타임 비활성화 및 윈도우 조정을 지원합니다.
- `src/storage/heap_oos.hpp`, `src/storage/heap_oos.cpp`: record 단위로 slot/cache 기반 OOS VPID를 zero-copy로 수집(`heap_oos_collect_page_vpids`)하고 중복·유효성을 걸러 read-ahead를 발행(`heap_oos_read_ahead_vpids`)합니다.
- `src/query/scan_manager.h`, `src/query/scan_manager.c`, `src/query/query_executor.c`: `SCAN_OOS_READ_AHEAD` 상태를 `HEAP_SCAN_ID`/`PARALLEL_HEAP_SCAN_ID`에 추가하고, non-OOS 테이블·`oos_read_ahead_pages=0`·고정 컬럼 우선 평가·단일 행 제한(`LIMIT 1`)은 건너뛰며 `scan_reset_scan_block` 재스캔 시 read-ahead 상태를 초기화합니다.
- `unit_tests/oos/sql/CMakeLists.txt`, `unit_tests/oos/sql/test_oos_sql_read_ahead.cpp`: 활성화 트리거, 비활성화, `LIMIT 1`, 고정 컬럼 단락 평가, non-OOS 테이블, `ALTER TABLE` 및 상관 서브쿼리 재스캔을 검증하는 GoogleTest SQL 스위트 6건을 추가했습니다.

## Remarks

- 본 PR은 직렬 sector-order `S_HEAP_SCAN`만 대상으로 하며 `S_PARALLEL_HEAP_SCAN` 및 `S_INDX_SCAN` 확장은 후속 과제로 남겼습니다.
- [OOS read-ahead 실측 평가 보고서](https://github.com/vimkim/my-cubrid-docs/blob/main/CBRD-27791/CBRD-27791-oos-read-ahead-eval_3d9a7b4.md)에 리팩터링 전 단계의 NVMe `file-evict` 비교 수치(OOS 조회 응답 시간 `7.220s -> 2.497s`)를 기록했습니다.

### Test Plan

- `RelWithDebInfo` (`-Werror`) 빌드 및 설치 확인 (`HEAD`: `2f355d66ec6a00f7b84163051b5c53d4b815b4b1`)
- `Debug` 빌드에서 `ctest -R test_oos_sql_read_ahead` 실행: `OosSqlReadAhead.*` 6/6 통과
