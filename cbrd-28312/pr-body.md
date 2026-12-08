https://jira.cubrid.org/browse/CBRD-28312

## Purpose

- 서버 측 `INSERT`와 `UPDATE`에서 행마다 반복되는 `glibc malloc`/`free` 호출을 줄여 CPU 명령어와 할당기 부담을 낮춥니다.
- AS-IS: 행마다 `heap_pending_record` 레코드 버퍼, OOS(Out-of-row Overflow Storage) 직렬화 payload, OOS 계획/참조/정리용 `std::vector`를 힙에 새로 할당하고 해제합니다.
- TO-BE: 스레드별 재사용 스크래치(`cubthread::entry::m_pending_record_scratch`)와 고정 인라인 버퍼(`oos_small_vector`)를 사용해 일반 DML 경로의 행당 힙 할당을 제거합니다.

## Implementation

- `src/base/mem_block.hpp`: `extensible_block::freemem ()`과 소멸자에서 null 블록(`m_block.ptr == NULL`)에 대한 불필요한 allocator 호출을 생략하도록 가드합니다.
- `src/storage/oos_small_vector.hpp`: 스택 인라인 버퍼를 우선 사용하고 초과 시에만 힙으로 fallback하는 `oos_small_vector<T, InlineCapacity>`를 추가합니다.
- `src/thread/thread_entry.hpp`, `thread_entry.cpp`, `thread_entry_task.cpp`: 스레드별 `pending_record_scratch`(`record_buf`, `payload_buf`, `in_use`)를 추가하고 `clear_resources ()`에서 해제, 컨텍스트 회수/재사용 시 `!in_use`를 검증합니다.
- `src/storage/heap_pending_record.hpp`, `heap_pending_record.cpp`: `THREAD_ENTRY *`를 받는 생성자에서 비어 있는 `in_use == false` 스크래치 소유권을 획득해 소멸자/이동 시 반환하고, 중첩 호출 시에는 기존 동작처럼 독립 힙 버퍼로 fallback하며, payload 스크래치 예약·할당(`reserve_payload_scratch ()`, `try_alloc_payload ()`)과 mixed ownership(`m_values`)을 지원합니다.
- `src/transaction/locator_sr.c`, `src/query/query_executor.c`, `src/storage/heap_file.h`, `heap_file.c`: 서버 `INSERT`/`UPDATE`/중복키/파티션 재분배 경로의 `heap_pending_record`에 `thread_p`를 연결하고, `heap_attrinfo_transform_to_disk_internal ()`에서 payload 스크래치를 우선 사용하며, `OOS_REF_SMALL_VECTOR`/`heap_oos_plan_vector` 등 계획 벡터를 `oos_small_vector`로 전환합니다.
- `src/storage/heap_oos.cpp`, `oos_file.hpp`, `oos_file.cpp`, `oos_util.hpp`, `oos_util.cpp`: finalize 요청, OOS intent 로그 버퍼(`320`B), drop 참조 목록을 `oos_small_vector`/`span` 기반으로 전환하고, `oos_insert_record_in_fixed_page ()`에 `cubmem::stack_block<IO_MAX_PAGE_SIZE>` 빠른 경로를 추가하며, `heap_oos_publish_reused_in_order ()`가 `thread_p->oos_oids` capacity를 유지하도록 `clear ()`를 사용합니다.
- `unit_tests/oos/test_oos_reference_errors.cpp`, `unit_tests/oos/sql/test_oos_sql_deferred_write.cpp`: 인라인 경로 0-heap 할당, 정상/오류/롤백 간 스크래치 재사용, 중첩 `heap_pending_record` 독립성, FK cascade OOS 경로, inline→heap spillover 혼합 소유권 단위 테스트를 추가했습니다.

## Remarks

- Upstream `develop`(`f4c1a82107`)에서 `heap_alloc_new_pages`에 추가된 6번째 인자 `bestspace`가 `unit_tests/oos/test_oos_vacuum_server.cpp`와 `unit_tests/oos/test_oos_real_vacuum_server.cpp`에 아직 반영되지 않아, 이번 PR에서는 해당 무관한 파일을 수정하지 않도록 PR 범위를 `CBRD-28312`로 한정했습니다.

### Test Plan

- Debug CTest: 전체 `ctest` 82/82 통과(로컬 `UNIT_TEST_OOS` 빌드 확인용 임시 기본 인자 적용 상태), 임시 수정 원복 후 `cubrid`, `cubridsa`, `cubridcs`, `test_oos_sql_deferred_write`, `test_oos_reference_errors` 재빌드 및 `test_oos_reference_errors`, `test_oos_sql_deferred_write_*` 포함 7/7 통과.
- ASAN/LSAN: `test_oos_update_reuse_*` 6/6 통과(`detect_leaks=0:alloc_dealloc_mismatch=0`), `test_oos_reference_errors` 및 `test_oos_sql_deferred_write_{routing,duplicates,updates}` LSAN 통과, 전 OOS ASAN/LSAN 로그 감사에서 `CBRD-28312` 변경 경로 및 신규 테스트 메모리 오류/누수 0건 확인.
- Release (`RelWithDebInfo`, `-Werror`) 빌드 및 CI style/license/memory-monitor 검사 통과.
- A/B 성능 및 LBR 프로파일(6회 교차 측정, `Release` 빌드): 5개 워크로드 모두 명령어 수 감소(`ins_inline` -1.71%, `upd_inline` -0.97%, `ins_oos` -2.59%, `upd_oos_n` -4.60%, `upd_oos_big` -1.76%), `pending record buffer` 및 `OOS payload / pending values` 할당 샘플 `0.00%`로 제거, `OOS plan/finalize/ref vectors` `ins_oos`/`upd_oos_n` `0.00%`(`upd_oos_big` `2.09% -> 0.17%`), 4세션 동시 DML/ROLLBACK 정합성 통과.
- 상세 측정 결과 및 LBR 분석: [after-benchmark.md](https://github.com/vimkim/my-cubrid-docs/blob/main/cbrd-28312/after-benchmark.md)
