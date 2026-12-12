[~hikwon] CBRD-28379는 CTP TC를 추가하지 않습니다. 사유와 수정 검증 내용을 남깁니다.

**1. 왜 CTP TC로 판정할 수 없는가**

- 결함은 두 스레드가 이 순서로 겹쳐야 생깁니다. (1) 한 스레드가 막 할당하거나 디스크에서 읽은 페이지의 latch를 쥐고 있습니다. 이 프레임은 아직 LRU 목록 밖(VOID 영역)에 있습니다. (2) 그동안 다른 스레드의 조건부 latch 요청(`PGBUF_CONDITIONAL_LATCH`)이 그 페이지에서 거절됩니다. 두 스레드의 순서는 실행할 때마다 달라 SQL이나 유틸리티로 고정할 수 없습니다.
- develop(`6ec6ac955c`)의 page buffer latch 경로에는 이 순서를 고정할 fault injection 지점이 없습니다. `page_buffer.c`의 FI는 flush 쓰기를 붙잡는 `FI_TEST_BTREE_LOAD_NO_LOGGING_GATE_WRITE_HOLD` 하나뿐입니다.
- 결과도 질의 결과로 드러나지 않습니다. LRU 목록 밖에 남은 프레임은 서버 메모리 안의 버퍼 상태입니다. 수정 전후 비교에서도 라운드마다 gdb로 버퍼 프레임 표를 훑어 LRU 밖에 남은 프레임을 셌습니다. 눈에 보이는 증상(빈 버퍼를 기다리던 INSERT가 300초 뒤 실패)은 이런 프레임이 수백 개 쌓여야 나타납니다. 같은 재현을 debug 빌드로 돌렸을 때는 라운드마다 프레임이 버려졌지만 INSERT가 멈출 만큼 쌓이지는 않았습니다.
- 그래서 TC를 만들어도 수정이 빠진 빌드에서 결정적으로 실패하게 만들 수 없어 회귀 판정에 쓸 수 없습니다.

**2. 수정은 무엇으로 검증했는가**

- 수정 PR [cubrid#8753](https://github.com/CUBRID/cubrid/pull/8753)(develop 머지 2026-11-30, `18607263cc`).
- 단위 테스트 4개 `unit_tests/oos/test_pgbuf_conditional_latch_server.cpp`를 추가했습니다. 서버를 프로세스 안에서 부팅해 조건부 요청이 거절되는 순서를 직접 만들고, 페이지를 놓은 뒤 프레임이 LRU 목록에 들어가는지와 READ 요청이 막히지 않는지 확인합니다.
  - `PgbufConditionalLatch.RefusedWriteRequestLetsNewPageEnterLru`, `RefusedReadRequestLetsNewPageEnterLru`, `RefusedWriteRequestDoesNotBlockReaders`, `RefusedPromotionDoesNotBlockReaders`
  - 수정 전 develop(`ca39c2c6a4`)에서 4개 모두 실패하고, 수정 후 모두 통과했습니다.
- 재현 비교: 버퍼 16MB에서 10개 세션이 200KB OOS 값을 40건씩 INSERT했습니다. 수정 전 debug 빌드는 라운드마다 1024개 프레임 중 57–167개를 LRU 밖에 남겼고, 수정 후에는 10라운드 모두 0개였습니다.
- 제한: 수정의 두 번째 부분(기다리던 스레드가 모두 시간 초과로 포기한 경우의 LRU 배치)은 대기 중인 스레드를 멈출 hook이 없어 단위 테스트가 닿지 않습니다.

**3. 회귀 감시**

- 위 단위 테스트는 엔진 저장소에 남아 있어 OOS 단위 테스트(`-DUNIT_TEST_OOS=ON`) 실행 시 함께 돕니다. gha-ci는 ctest를 돌리지 않으므로 CI 회귀 감시는 아닙니다.
- 증상 쪽은 QA 표의 기존 TC `longcase/shell/other/bug_3627`(동시 OOS INSERT)이 확률적으로 다룹니다.
