[~hikwon] CBRD-27860은 CTP TC를 추가하지 않습니다. 사유와 수정 검증 내용을 남깁니다.

**1. 왜 CTP TC로 판정할 수 없는가**

- 결함은 두 스레드가 같은 테이블의 두 페이지를 반대 순서로 잡을 때만 생깁니다. vacuum 작업자가 마지막 힙 페이지를 쥔 채 힙 헤더를 기다리고, 같은 순간 새 힙 페이지를 할당하는 INSERT가 힙 헤더를 쥔 채 그 마지막 페이지를 기다려야 합니다. 이 구간은 마이크로초 단위이고, SQL로는 vacuum이 언제 어느 페이지를 처리할지 정할 수 없습니다.
- 이 순서를 고정할 기존 fault injection 지점이 없습니다(develop `dd84074ab8`의 `fault_injection.h` 전체 확인). `heap_alloc_new_pages`나 vacuum의 힙 페이지 처리 중에 멈추는 지점이 없고, `FI_TEST_VACUUM_OOS_HEADER_WAIT_TIMEOUT`(800000)은 대기를 timeout으로 바꿀 뿐 순환을 만들지 않습니다. 새 FI 지점은 엔진 변경이라 TC 범위를 벗어납니다.
- SQL 부하로는 확률적으로만 재현됩니다. 8세션 동시 INSERT(1,500행 × 3라운드)를 10회 돌린 결과, 수정 전 엔진에서 4회 멈췄고 수정 후 0회였습니다. 한 번 재현될 때마다 page latch timeout(기본 300초)만큼 멈추고, debug 빌드는 assert로 종료됩니다. 재현율 40%의 TC는 수정이 빠져도 통과할 수 있어 회귀 판정에 쓸 수 없습니다.

**2. 수정은 무엇으로 검증했는가**

- 결정적 단위 테스트 `OosRealVacuum.VacuumWaitsForHeapHeaderWithoutHoldingLastPage`(`unit_tests/oos/test_oos_real_vacuum_server.cpp`). 테스트 스레드가 힙 헤더를 쥐고 vacuum 작업자가 헤더에서 기다리게 만든 뒤, 마지막 힙 페이지가 비어 있고 `heap_alloc_new_pages`가 끝나는지 확인합니다. 수정 전 실패(1.31초), 수정 후 통과(215 ms).
- 수정 전 순서에서 실제 할당자를 부른 일회성 실험: 약 316초 대기 후 `ER_PAGE_LATCH_TIMEDOUT`, debug assert.
- 수정 debug 빌드의 OOS CTest 44개 전체 통과, 동시 INSERT 부하 10회 반복 정지 0회(수정 전 4회, 멈춘 4회 모두 GDB로 같은 순환 확인).
- 근거: PR https://github.com/CUBRID/cubrid/pull/8350, 분석 문서 https://github.com/vimkim/my-cubrid-docs/blob/main/cbrd-27827/concurrent-insert-debug-stall.md

**3. 회귀 감시**

- 위 단위 테스트는 엔진 저장소에 남아 있어 OOS 단위 테스트(`-DUNIT_TEST_OOS=ON`) 실행 시 함께 돕니다. gha-ci는 ctest를 돌리지 않으므로 CI 회귀 감시는 아닙니다.
