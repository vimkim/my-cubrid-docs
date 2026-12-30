https://jira.cubrid.org/browse/CBRD-29494

## Purpose

- 서버 종료 중 요청 워커 풀이 이미 내려간 상태에서 외부 작업이 인라인 실행되더라도, 메인 스레드의 상태(`m_status`)가 `TS_FREE`로 바뀌지 않도록 하기 위함입니다.
- AS-IS: `css_init ()`이 요청 워커 풀을 해제한 뒤 `xboot_shutdown_server ()`가 `log_abort_all_active_transaction ()`을 통해 `css_push_external_task ()`를 호출하면, 메인 스레드(`Main_entry_p`)가 `css_server_external_task::execute ()`를 직접 실행하면서 `m_status`를 `TS_FREE`로 바꾸고 `tran_index`를 덮어씁니다. 이어지는 `log_final ()`의 데이터 페이지 플러시 중 Double Write Buffer(DWB, 페이지 이중 쓰기 버퍼) 블록 대기에 들어가면 `thread_prepare_suspension ()` assert가 실패해 코어가 발생합니다.
- TO-BE: 요청 워커 풀이 없을 때 `css_push_external_task ()`가 호출 스레드의 컨텍스트(`conn_entry`, `private_lru_index`, `tran_index`, `m_status`)를 보존한 채 작업을 인라인 실행하고 복원합니다.

## Implementation

- `src/connection/server_support.c`: `css_execute_external_task_inline ()`를 추가해 `css_Server_request_worker_pool == NULL`일 때 `css_push_external_task ()`가 `css_server_external_task`에 위임하지 않고 호출 스레드의 `conn_entry`, `private_lru_index`, `tran_index`, `m_status`를 저장·복원하며 인라인 실행하도록 수정했습니다. 호출자의 `m_status`가 `TS_RUN`이나 `TS_CHECK`가 아닐 때는 실행 동안만 `TS_RUN`으로 전환한 뒤 원래 상태로 되돌립니다.
- `unit_tests/thread/test_external_task.cpp`, `unit_tests/thread/CMakeLists.txt`: 워커 풀이 없는 상태에서 `css_push_external_task ()` 실행 후 `THREAD_DWB_QUEUE_SUSPENDED` 타임아웃·깨우기 대기, `TS_CHECK`/`TS_FREE` 호출자 복원, 연속 호출을 검증하는 `test_thread_external_task` 단위 테스트를 추가했습니다.

## Remarks

- 이 현상은 종료 중 `TRAN_ACTIVE` 트랜잭션 잔존과 `log_final ()`의 DWB 블록 대기 타이밍이 겹쳐야 발생해 셸 테스트에서는 결정적 재현이 어려우므로, `unit_tests/thread/test_external_task.cpp`로 재현·검증했습니다.

### Test Plan

- 수정 전 Debug 빌드(`cmake --preset debug -DUNIT_TEST_THREAD=ON`)에서 `test_thread_external_task`가 `src/thread/thread_entry.cpp:717` (`thread_prepare_suspension ()`) assert 실패(`SIGABRT`)로 재현됨을 확인했습니다.
- 수정 후 최종 커밋 `3629f7fbab` 기준 Debug 빌드(`cmake --preset debug -DUNIT_TEST_THREAD=ON`)에서 `ctest --no-tests=error`로 `test_thread` 4개 테스트(`test_thread_wakeup`, `test_thread_sleep`, `test_thread_external_task`, `test_thread`) 모두 통과를 확인했습니다.
- 리팩터링 전 동일 로직의 Release 빌드(`cmake --preset release -DUNIT_TEST_THREAD=ON`, `-Werror`, `NDEBUG`)에서도 경고 없이 빌드되고 4개 테스트 모두 통과함을 확인했습니다.
