https://jira.cubrid.org/browse/CBRD-28820

## Purpose

- vacuum은 삭제된 행을 치울 때, 그 행이 쓰던 OOS 값(행 밖에 따로 저장한 큰 값)을 지우겠다는 "회수 의도"를 로그에 남깁니다. 이 기록이 실패하면 vacuum은 행 제거를 취소하고 행을 원래 자리에 되돌립니다.
- AS-IS: 페이지를 옮긴 행(relocated 행)에서 이 취소 경로를 확인하는 테스트가 없습니다. [CBRD-27858](https://jira.cubrid.org/browse/CBRD-27858) 이전에는 취소가 끝나기 전에 다른 INSERT가 그 자리를 차지할 수 있었습니다.
- TO-BE: 취소가 끝날 때까지 INSERT가 기다리고, 원래 행과 새 행이 모두 남는지 unit test로 확인합니다.
- 제품 동작은 바뀌지 않습니다. 새 엔진 결함도 찾지 못했습니다.

## Implementation

- `src/base/fault_injection.h`, `.c`: 장애 주입 코드 800002(`FI_TEST_VACUUM_OOS_RECLAIM_INTENT_FAIL`)을 추가합니다. 회수 의도 기록을 메모리 부족으로 스레드마다 한 번 실패시킵니다. debug 빌드에서 코드를 켰을 때만 동작합니다.
- `src/query/vacuum_oos.cpp`, `.hpp`: `vacuum_heap_oos_log_reclaim_intent` 가 의도를 기록하기 직전에 위 코드와 unit test 전용 hook을 둡니다.
- `unit_tests/oos/`: `OosRealVacuumIntentFail` 테스트를 추가하고 ctest에 `test_oos_real_vacuum_intent_fail` 로 등록합니다. hook이 vacuum을 멈춘 동안 INSERT가 같은 페이지를 요청하므로 실행 순서가 항상 같습니다.
- shell TC `cbrd_28820` (TC PR): unique 위반으로 실패한 여러 행 UPDATE 뒤의 COMMIT(client-server, standalone)과 relocated 행 UPDATE의 ROLLBACK(client-server, standalone)을 확인합니다. vacuum 뒤 OOS 레코드 수와 행 값을 같은 UPDATE를 커밋한 테이블과 비교합니다.

## Remarks

- 검증
  - 새 unit test: debug 빌드에서 30회 연속 통과. release 빌드에는 장애 주입이 없어 건너뜁니다.
  - 수정 전 순서 확인: 행을 치운 직후 페이지를 놓도록 엔진을 임시로 바꾸면 테스트가 실패합니다. INSERT가 그 자리를 차지하고, 취소가 `slotted_page.c:2200` assert에서 멈춥니다.
  - shell TC: debug와 release 빌드에서 통과.
- 이 변경과 관계없이 develop에서 이미 실패하는 것 (이 PR에서 고치지 않음)
  - `test_oos_vacuum_server`: debug 빌드에서 매번 실패합니다(`test_oos_vacuum_server.cpp:362`, 기대 -1396, 실제 -1).
  - `test_oos_real_vacuum_latch_timeout_backoff`: 재실행 간격이 기준보다 짧게 측정되어 가끔 실패합니다.
  - `test_oos_sql_visible_version.cpp:567`: unit test를 켠 release 빌드가 `-Werror=sign-compare` 로 멈춥니다.
- 범위 밖: 이슈가 언급한 기존 rollback/savepoint 테스트 2개(`OosRealVacuumUpdateNotify`)는 #8493이 ctest에 등록했습니다.
