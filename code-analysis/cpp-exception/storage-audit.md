# src/storage C++ 예외(uncaught exception) 전수조사와 예외 경계 설계안

- 분석일: 2026-12-17 (Asia/Seoul)
- 소스: `CUBRID/cubrid` `develop`, commit `ee957d8b63` (로컬 수정 없음, 읽기 전용 조사)
- 범위: `src/storage` 의 코드 파일 80개(약 22만 1천 줄) 전부. (정정: 실제 코드 파일은 86개다. 선언만 있는 헤더 7개가 빠졌다. 10절 참조.) 경계 판단에 필요한 `src/base`, `src/thread`, `src/transaction`, `src/query/parallel` 의 API 는 호출 지점 기준으로만 확인했다.
- 관련 JIRA: Epic CBRD-29093, 1차 storage Sub-task CBRD-29094 (2026-12-17 등록, 이 리포트 작성 후). 관련 기존 이슈는 CBRD-21803, CBRD-25692, CBRD-26412, CBRD-28399 다.
- 그룹별 근거(파일:라인 단위 전체 표): [storage-audit-evidence/](storage-audit-evidence/)

## 1. 질문과 결론

**질문**: `src/storage` 에서 C++ 예외(주로 `std::bad_alloc`)가 C 에러코드 경계를 넘어 새어 나갈 수 있는 곳은 어디인가? 그중 래치, 페이지 fix, 락, sysop, 복구 경로를 쥔 채 새어 나가는 곳은 어디인가? 고친다면 어떤 경계 설계가 맞는가?

**결론**

1. **서버에는 예외를 받는 안전망이 없다.** worker/daemon 진입점, `net_server_request`, 서버 부트, SA 유틸리티 어디에도 top-level `catch` 나 `std::set_terminate` 가 없다. 그래서 storage 를 빠져나간 예외는 항상 `std::terminate` → `abort` → core 와 `cub_master` 자동 재시작 → crash recovery 로 끝난다. 메모리 부족이 "문장 오류"가 아니라 "서버 재시작"이 된다. (근거 E-Q1)
2. **storage 는 대부분 깨끗하다.** 핫패스에는 예외를 던질 수 있는 구문이 없다. 확인한 핫패스는 page fix/unfix, LRU, flush/post-flush 데몬, DWB, disk 확장, 파일 할당, btree insert/delete/SMO/vacuum, 그리고 `rv*` 복구 함수 대부분이다. OOS(`oos_file.cpp`, `heap_oos.cpp`, `heap_pending_record.cpp`)는 모든 공개 진입점이 `bad_alloc` 을 `ER_OUT_OF_VIRTUAL_MEMORY` 로 바꾸고 RAII 로 페이지를 푸는 모범 사례다.
3. **위험은 C 스타일 코드에 나중에 들어온 C++ 조각에 모여 있다.** 함수 단위 finding 은 R1(래치/fix/락/sysop/복구/worker 진입점을 쥔 채 새어 나감) **16건**, R2(C 경계로 새어 나감) **7건**, R3(국소 처리됨 또는 부트 경로) **28건**, R4(논리 예외) **4건**이다. R1 의 대표 패턴은 셋이다.
   - 병렬 디스패치가 `new callable_task(std::bind(...))` 를 mutex 나 래치를 쥔 채 호출한다. `std::bind` 객체는 `std::function` 내부에서 항상 heap 에 할당되고, 이 할당은 throw 한다. 바깥 `new` 의 NULL 반환도 검사하지 않는다. (C-01~C-03, D-3)
   - 페이지 래치를 쥔 콜백이나 경로에서 STL 컨테이너가 커진다. (A-1, D-1, D-2, B-R1-1)
   - 복구 postpone 경로, 이미 일부 task 를 띄운 뒤의 디스패치, worker task 본체에서 할당한다. (B-R1-3, B-R1-2, C-04, C-05, C-08)
4. **"예외"와 "NULL 반환"이라는 두 실패 모델이 섞여 있다.** 서버(SERVER_MODE, non-ASan)에서 `.c/.cpp` 의 `new T` 는 `memory_wrapper.hpp` 매크로 때문에 noexcept 이고 NULL 을 돌려준다. 반면 STL, 헤더/템플릿 안의 `new`, SA_MODE, ASan 빌드는 `bad_alloc` 을 던진다. 그 결과 같은 호출이 모드에 따라 다르게 실패한다. 검사하지 않은 NULL 반환은 catch 로도 막을 수 없는 SIGSEGV 다(약 15개 지점, 5절). CBRD-28399 가 이 혼재로 실제로 난 결함이다.
5. **권장 방향**: 디스패처나 worker 루프에 catch-all 을 두는 방식을 **택하지 않는다**. 그 지점에서는 이미 C 프레임이 래치, fix, 락, sysop 을 풀지 않은 채 unwind 되었기 때문이다. 대신 다음 네 가지를 조합한다.
   - **R1:** 래치를 잡기 전에 할당을 끝내거나(pre-allocate/reserve), 할당 자체를 없앤다.
   - **R2:** 에러 채널을 가진 가장 안쪽 함수에서 공통 helper 로 catch 해 `er_set` 과 에러코드로 바꾼다.
   - **dual-mode `new`:** NULL 검사와 catch 를 둘 다 적용한다.
   - **cross-module 공급원:** `er_stack_push`, cubthread `push_task`, `px_sort.h` dispatch, 로그 postpone cache 같은 공급원을 해당 모듈에서 nothrow 로 만든다.
   - 이 방향은 `src/AGENTS.md:49-51` 과 `src/storage/AGENTS.md:100` 의 기존 규칙("C 경계를 넘기지 말고 호출 지점에서 `er_set` 과 에러코드로 바꾼다")과 같다.

## 2. 배경: 현재 예외 모델

| 사실 | 근거 (`ee957d8b63`) |
|---|---|
| `.c` 파일도 C++ 로 컴파일된다(exceptions on, `-fno-exceptions` 없음). 예외는 `.c` 프레임을 그대로 통과한다. `.c` 코드는 RAII 가 없어 unwind 할 때 `pgbuf_unfix`, 락/래치/csect 해제, `log_sysop_*` 종료를 건너뛴다. | `cubrid/CMakeLists.txt:688`, `sa/CMakeLists.txt:736`, `cs/CMakeLists.txt:488,565` (`LANGUAGE CXX`) |
| 서버의 전역 `operator new(size)` 는 대체되어 있지만 실패하면 표준대로 `std::bad_alloc` 을 던진다. aligned 형태도 같다. STL 컨테이너는 이 경로로 할당한다. | `src/base/memory_wrapper.cpp:66-140` |
| `memory_wrapper.hpp` 를 include 한 TU 에서 `new` 는 `new(__FILE__, __LINE__)` 로 바뀐다. 이 형태는 **noexcept** 이고 NULL 을 돌려준다. 조건은 SERVER_MODE 이면서 non-Windows, non-ASan 인 경우뿐이다. 이 헤더는 마지막에 include 해야 하므로 헤더와 템플릿 안의 `new` 는 throwing 형태로 남는다. | `src/base/memory_wrapper.hpp:57-82`, CBRD-25692 |
| storage 의 `.c/.cpp` 는 `statistics_cl.c` 를 빼고 모두 `memory_wrapper.hpp` 를 include 한다. storage 코드는 libcubrid(서버)와 libcubridsa(SA) 양쪽에 들어가므로 같은 `new` 가 SA 에서는 throw 한다. | `grep -L memory_wrapper.hpp src/storage/*.c*` |
| 예외가 빠져나가면 받는 곳이 없다. worker 진입점(`thread_worker_pool_impl.hpp:1768`), 요청 처리(`network_sr.c:1028`), 데몬 루프(`thread_daemon.cpp:209-273`), 부트, SA 유틸 main(`util_admin.c:1229`) 모두 같다. SIGABRT 핸들러(`server.c:208`)가 콜스택 파일을 남기고 `auto_restart_server`(기본 true)가 재시작한다. | 근거 E-Q1 |
| 규칙은 문서화되어 있다. "Do not let C++ exceptions escape across C-style engine interfaces", 그리고 storage 는 "catch ... at the call site". CBRD-27539 에서 과거의 "예외/RAII 금지" 규칙을 이 경계 규칙으로 바꿨다. | `src/AGENTS.md:49-51`, `src/storage/AGENTS.md:100-101` |
| storage 밖의 기존 관용구는 `catch` 81곳(그중 `bad_alloc` 56)이다. 대부분 STL 호출 하나를 감싸 `er_set (ER_OUT_OF_VIRTUAL_MEMORY)` 를 하고 에러를 반환한다. **공통 helper 는 없다.** | 근거 E-Q2 |

### 위험 등급

| 등급 | 정의 |
|---|---|
| R1-critical | 페이지 fix/래치, 락, csect, mutex, sysop 을 쥔 채, 또는 복구/postpone/vacuum/소멸자/noexcept/worker task 진입점에서 throw 할 수 있다. 결과는 래치 누수(hang), use-after-free, 또는 실패하면 안 되는 경로의 terminate 다. |
| R2-boundary | 에러코드 계약 함수에서 throw 할 수 있는데 catch 가 없다. 쥔 자원은 없다. |
| R3-local | 이미 국소 catch 되거나, C++ 컴포넌트의 공개 진입점이 변환하거나, 부트처럼 차가운 경로다. |
| R4-logic | 할당이 아닌 예외다(`bad_function_call`, `std::mutex` 의 `system_error` 등). 불변식이 깨졌다는 뜻이다. |

## 3. 정량 요약

| 그룹 | 파일 | 줄 수 | R1 | R2 | R3 | R4 | try 블록 | noexcept |
|---|---:|---:|---:|---:|---:|---:|---:|---:|
| A. bestspace (`bestspace*.cpp/hpp`) | 4 | 6,310 | 2 | 0 | 0 | 1 | 0 | 14 |
| B. heap/OOS (`heap_*`, `oos_*`, `record_descriptor*`) | 16 | 48,693 | 3 | 3 | 21 | 1 | 31 | 35 |
| C. btree/sort/catalog/statistics | 19 | 91,959 | 8 | 3 | 2 | 0 | 0 | 0 |
| D. page buffer/file/disk/DWB/IO/es/tde 외 나머지 | 41 | 74,381 | 3 | 1 | 5 | 2 | 0 | 2 |
| **합계** | **80** (정정: 79, 10절) | **221,343** | **16** | **7** | **28** | **4** | **31** | **51** |

- 카운트는 함수 단위 finding 이다. 같은 함수 안의 반복 지점은 한 건으로 묶었다. 파일별 지점 수(STL 할당, `new`, `throw`, `try`, `noexcept`)는 각 그룹 근거 파일의 A 표에 있다.
- try/catch 31개는 모두 heap/OOS 에 있고 전부 `bad_alloc` 계열만 잡는다. 나머지 64개 파일에는 실제 try/catch 가 없다.
- 80개 파일 중 throw 가능 구문이 아예 없는 파일이 절반을 넘는다. D 그룹은 41개 중 31개, C 그룹은 19개 중 9개(statistics 3개, `catalog_class.c`, `compactdb_sr.c`, `extendible_hash.c`, `btree_lock.cpp`, `btree_sort_merge.cpp`, `btree_sort_radix.cpp`)다.
- `.at()`, `std::sto*`, `std::regex` 사용은 storage 전체에 0건이다.

## 4. R1 / R2 목록

라인은 `ee957d8b63` 기준이다. 모든 경로에 catch 가 없다(R3 는 근거 파일 참조).

### R1-critical (16)

| ID | 위치 | 구문 / 예외 | 쥔 자원 · 실패 결과 | 권장 처리 |
|---|---|---|---|---|
| A-1 | `bestspace.cpp:1452,1487` (`bestspace_registry::create` 2061 → `heap_build_bestspace` `heap_file.c:5051`) | `std::deque<shard>` 의 aligned node 할당 → `bad_alloc` (모든 빌드) | heap header 페이지 WRITE 래치(update/relocation 은 home/forward 도 쥠). 래치와 map/area 가 누수된다. | deque 를 malloc 배열과 placement_new 로 바꾼다(최소안은 `create()` 에서 catch 후 `nullptr`). |
| A-2 | `bestspace.cpp:2455` (`find_from_global`) | TLS 캐시용 `new registry_entry` → SA/ASan 에서는 `bad_alloc`, 서버에서는 NULL 역참조 | 데이터/헤더 페이지 래치, vacuum sysop(`heap_file.c:4570-4717`), rollback undo hook | malloc 을 쓰고 실패하면 캐시 없이 반환한다(캐시는 최적화일 뿐이다). |
| B-R1-1 | `heap_file.c:36207-36234` (`heap_scancache::alloc_area`, 호출 8866/8886/28250/35365) | `single_block_allocator` 생성자의 `std::function(std::bind)` → `bad_alloc`. `new` 의 NULL 은 검사하지 않는다. | 첫 COPY read 때 lazy 로 할당하는데, 이때 페이지가 이미 fix 되어 있다. | `heap_scancache_start` 에서 미리 할당한다. `alloc_area` 가 에러를 반환하게 한다(호출자는 이미 int 를 검사한다). |
| B-R1-2 | `heap_file.c:11654-11716` (`heap_get_capacity_parallel`) | `ftab_set`/vector 할당, `push_task` 의 deque | 예약한 worker, 이미 돈 task 가 쓰는 stack vector → use-after-free 와 worker 누수 | worker 를 예약하기 전에 vector 를 만든다. push 실패 시 이미 push 한 task 를 기다린 뒤 에러를 반환한다. |
| B-R1-3 | `heap_file.c:36579,36586` (`heap_unpack_append_pages_log_data`) | `std::vector<VPID>` reserve/push_back | 커밋 run-postpone과 restart recovery 의 `heap_rv_postpone_*` 경로. 커밋이나 재시작이 중간에 죽는다. | 할당을 없앤다. `recv->data` 에서 VPID 를 직접 순회한다. |
| C-01 | `external_sort.c:7949` (`sort_merge_queue_try_dispatch`) | `new callable_task(std::bind)` → `bad_alloc`. NULL 은 검사하지 않는다. | `qctx->mtx` 를 쥔 상태(7848, 8000). worker 콜백에서 호출되면 terminate, main 에서는 mutex 누수와 데드락. | 포인터 하나를 캡처한 lambda(in-place `std::function`)와 NULL 검사로 바꾼다. 실패하면 in_flight 와 runs 를 되돌린다. |
| C-02 | `btree_sort.c:119-127` 매크로, 사용 1215/4732 | 위와 같다. | 이미 띄운 worker 가 stack mutex/cond 와 `px_sort_param` 을 쓴다. backup gate(no-logging 빌드 등록)와 예약 worker 가 누수된다. 4732 는 shard worker 가 영구히 대기한다. | 공통 dispatch helper 를 쓰고, 실패해도 push 된 task 는 반드시 WAIT 한다. |
| C-03 | `external_sort.c:4147,8063` (`px_sort.h:41-50` `SORT_EXECUTE_PARALLEL`) | 위와 같다. | 위와 같다(예약 worker, 임시 파일). | 같은 helper 를 쓴다. 매크로는 `src/query/parallel` 소유다. |
| C-04 | `btree_load.c:7982-8101` (`online_index_builder`), `btree.c:42403` | worker pool 생성, `emplace_back`, `push_task`. `new index_builder_loader_task` 의 NULL 은 검사하지 않는다. | 실행 중인 worker 가 stack `load_context` 를 쓴다. 반드시 해야 하는 SCH_M 승격(7832-7880)을 건너뛴다. | NULL 검사를 하고, 루프 전체에 catch 를 둔 뒤 `break` 로 기존 wait/destroy 경로를 탄다. |
| C-05 | `btree.c:42488-42491` (`prepare_list`, worker `execute`) | `push_back` → `bad_alloc` | worker task 진입점이므로 `std::terminate` 다. | main 쪽에서 미리 reserve 한다. execute 안에서 catch 하면 에러 플래그를 세우고 `m_tasks_executed++` 한다. |
| C-06 | `btree_load.c:2802` (`bt_load_log_page`) | `er_stack_push()` → `std::stack<er_message>` deque node(매 push 마다 약 320B) | 페이지 WRITE 래치 | `er_stack_push` 를 nothrow 로 만든다(base 모듈, 아래 X-1). |
| C-07 | `btree_load.c:7844` (`xbtree_load_online_index`) | `er_stack_push()` | 반드시 해야 하는 SCH_M 승격을 건너뛰고, wait/interrupt 설정이 복구되지 않는다. | X-1 |
| C-08 | `btree.c:10447` (`btree_capacity_run_workers`) | `push_task` 의 deque → `bad_alloc` | root 페이지 READ 래치. 실행 중인 worker 가 stack atomic 을 쓴다. | X-2(cubthread 쪽 nothrow submit), 국소적으로는 catch 후 wait 한다. |
| D-1 | `file_manager.c:11796,11800` (`file_tracker_item_dump_file`) | `unordered_set::insert` | file header fix, tracker 페이지 READ 래치 | 콜백 안에서 catch 해 에러를 반환한다(그러면 `file_tracker_map` 이 정리한다). |
| D-2 | `file_manager.c:11972,11976,11985` (`file_tracker_item_collect_invalid_file`) | `unordered_set::insert`, `unordered_map::emplace` | tracker 페이지 **WRITE** 래치(12116). 누수되면 이후 모든 파일 생성/삭제가 영구히 막힌다. | 위와 같다. |
| D-3 | `file_io_backup.c:2080-2081` (`fileio_start_backup_thread`) | `std::bind` → `std::function`, `push_task`. `new` 의 NULL 은 검사하지 않는다. | ~~log volume 백업 중 **LOG_CS**~~ (정정: LOG_CS 구간에서는 reader task 를 만들지 않는다. 10절). 데이터 볼륨 백업 중 이미 띄운 reader task 가 고립된다. | task 를 미리 모두 할당하고 NULL 을 검사한 뒤 push 한다. 실패하면 `FILEIO_ERROR_INTERRUPT` 프로토콜을 탄다. |

### R2-boundary (7)

| ID | 위치 | 내용 | 권장 처리 |
|---|---|---|---|
| B-R2-1 | `heap_file.c:7975-7981` (`heap_scancache_start_modify`) | delete 한 뒤 바로 `new` 해서, 실패하면 dangling(이중 delete)이 된다. `std::map` insert 가 throw 하면 classrepr 이 누수된다. | delete 직후 NULL 대입, NULL 검사, catch |
| B-R2-2 | `heap_file.c:16341,16361,16379` (`heap_attrinfo_transform_to_disk*`) | catch 는 `heap_attrinfo_prepare_record` 에만 있다. locator/serial 경로의 래퍼 3개는 보호받지 못한다. | catch 를 `_internal` 로 옮긴다(function-try-block). |
| B-R2-3 | `record_descriptor.cpp` (resize/set_recdes/…) | void 반환이라 C 호출자에게 에러를 전할 채널이 없다. `bad_block_alloc`, 그리고 throw 하지 않는 allocator 의 조용한 실패가 섞여 있다. | `int` 를 반환하는 try_* API 를 둔다. |
| C-09 | `btree_sort.c:2050-2114` (`btsort_start_parallelism`) | `ftab_set`/vector. 예약 worker 와 backup gate 가 누수된다. | 본문 전체를 catch 하고, `partsect_ftab` 을 모든 경로에서 해제한다. |
| C-10 | `btree_sort.c:5098` | `er_stack_push()` | X-1 |
| C-11 | `btree_unique.cpp:171-243` (`multi_index_unique_stats`) | `std::map::operator[]` 에 에러 API 가 없다. 호출자(locator/query/log)가 무엇을 쥐고 있는지는 2차 조사 대상이다. | `add_empty` 로 미리 삽입하고 `find()` 를 쓴다. int 를 반환하는 진입점을 둔다. |
| D-4 | `file_io_backup.c:4385-4407` (`fileio_restore_volume`) | `std::map` 과 `std::string`. restoredb 가 일부만 복구된 볼륨을 남기고 종료한다. | catch 하고 `goto error`, 또는 volid 로 색인하는 C 배열을 쓴다. |

## 5. 예외가 아닌 OOM 결함 (같은 Epic 에서 함께 처리 권장)

catch 를 추가해도 막을 수 없는 메모리 부족 실패다. 예외 경계를 정비할 때 같이 고쳐야 결과가 일관된다.

- **noexcept `new` 의 NULL 을 검사하지 않는 곳**:
  - `page_buffer.c` 데몬 init 4곳(18552-18620)과 `double_write_buffer.cpp` 2곳(4104-4120)
  - `file_io_backup.c:2081`, `btree_load.c:8071`
  - `btree_sort.c` 매크로 사용 2곳, `external_sort.c` 3곳
  - `heap_file.c:7976, 36211, 24976-24977`
  - `bestspace.cpp:2455`
- **조용히 실패하는 allocator**:
  - `PRIVATE_BLOCK_ALLOCATOR`, `CSTYLE_BLOCK_ALLOCATOR`, `HEAP_SCANCACHE_BLOCK_ALLOCATOR` 는 실패하면 포인터는 NULL 이거나 예전 블록 그대로인데 크기만 요청값으로 기록한다. `record_descriptor` 는 그 위에 memcpy 한다(근거 B-D3, E-Q3).
- **실패 시 에러를 세우지 않는 경로**: `pgbuf_initialize` 는 NULL 분기에서 `ASSERT_ERROR()` 를 부르는데 `cub_alloc` 이 er 을 세우지 않는다. 그래서 debug 빌드에서 assert 가 실패한다.
- **실패 모드가 둘인 호출**: `lockfree::circular_queue` 와 `lockfree::hashmap::init` 은 헤더 안의 `new` 라 throw 한다. 그런데 바깥의 `new X(...)` 는 NULL 을 반환한다. 한 호출이 두 가지 방식으로 실패한다(D-5). D-7 은 재검증에서 정정되었다(10절).

## 6. 예외 경계 설계 권장안

### 6.1 원칙

1. **storage 함수의 C 에러코드 계약은 유지한다.** 에러코드를 반환하는 함수 밖으로 예외가 나가면 안 된다. CBRD-21803 이 제안한 "전면 예외 도입과 진입점 catch"는 현 코드베이스(RAII 없는 C 프레임)에서 래치와 sysop 을 보장할 수 없어 택하지 않는다. Epic 분석 단계에서 이 이슈를 정리(종결 또는 대체)한다.
2. **경계는 "에러 채널이 있는 가장 안쪽 함수"이면서 "자원을 잡기 전"에 둔다.** `net_server_request`, worker 루프, 데몬 루프에 catch-all 을 두는 것을 해결책으로 삼지 않는다. 그 지점에서는 crash 가 hang 이나 오염으로 바뀔 뿐이다(근거 E 설계 함의 2).
3. **래치/fix/락/sysop 구간(R1)에서는 catch 하지 말고 할당을 없앤다.** 할당을 구간 밖으로 미리 하거나(reserve, 사전 생성), C 배열이나 in-place 읽기로 바꾼다. 구간 안에서 catch 할 수밖에 없다면 OOS `oos_reclaim_*` 처럼 구간 안에서 잡고 불변식을 되돌린 뒤 정상 해제 경로를 탄다(CBRD-28276 F1 교훈: `map::emplace` 는 키가 있어도 먼저 할당한다).
4. **R4 논리 예외는 OOM 으로 삼키지 않는다.** generic `catch (std::exception &)` 를 쓰지 않는다. assert 와 `ER_GENERIC_ERROR` 를 쓰거나 그대로 둔다.

### 6.2 도구 (구현 후보, ANALYSIS 단계에서 확정)

| 도구 | 용도 | 비고 |
|---|---|---|
| T1. 공통 변환 helper | R2 지점의 `try { ... } catch (const cubmem::bad_block_alloc &) / catch (const std::bad_alloc &)` → `er_set (ER_OUT_OF_VIRTUAL_MEMORY)` 와 반환. 예: `template <class F> int cub_try_alloc (F &&f, size_t hint)` | 지금은 helper 가 없어 81곳이 각자 try/catch 를 쓴다. cbrd-27089 Q2 의 "모듈당 checked helper 하나" 결정과 같은 방향이다. `.c` 에서는 `*INDENT-OFF*` 로 감싼다. |
| T2. dual-mode `new` helper | `new T` 를 NULL 검사와 catch 로 감싼 `cub_new_nothrow<T>(args...)`, 또는 `malloc` 과 `placement_new` (bestspace_map 방식) | 서버(NULL)와 SA/ASan(throw) 양쪽을 한 번에 처리한다. |
| T3. 병렬 dispatch helper | `std::bind` 대신 포인터 하나를 캡처한 lambda(in-place `std::function`), NULL 검사, push 실패 시 이미 push 한 task 를 WAIT | 참조 구현은 `btree.c:10411-10447` (`btree_capacity_run_workers`)다. C-01~C-03, C-08, D-3, B-R1-2 를 함께 해결한다. |
| T4. RAII page fix | 새 C++ 코드의 페이지 fix 는 `auto_unfix_page_ptr` (`page_buffer_util.hpp`, 현재 사용처 0)나 `scope_exit` 를 쓴다. | OOS 가 이 방식으로 예외 안전을 확보했다. |
| T5. 진단용 terminate 핸들러 (선택) | `std::set_terminate` 로 `std::current_exception` 의 타입을 server error log 에 남긴 뒤 abort 한다. | 복구용이 아니라 진단용이다. CBRD-23165 처럼 원인 스택이 가려지는 문제를 완화한다. |
| T6. 장애 주입 테스트 | 실패를 주입하는 `operator new` 와 기존 seam(`oos_test_throw_bad_alloc_*`, `bsmap_failing_allocations`, CBRD-28276 probe)을 재사용한다. | 경계마다 주입 테스트를 하나씩 둔다. |

### 6.3 storage 밖 선행/병행 수정 (X 항목, Epic 의 별도 Sub-task 후보)

storage 쪽 catch 로는 고칠 수 없고 공급원 모듈에서 고쳐야 하는 항목이다.

| ID | 공급원 | storage 영향 |
|---|---|---|
| X-1 | `er_stack_push` → `context::push_error_stack` 이 `std::stack<er_message>` 에 매 push 마다 할당한다(`src/base/error_context.cpp:280`). 엔진 전체 117곳 중 storage 35곳. | C-06, C-07, C-10 과 래치를 쥔 채 호출하는 모든 지점 |
| X-2 | cubthread `push_task` 의 `std::deque` enqueue(`thread_worker_pool_impl.hpp:1114-1163`), px `m_active_tasks` 미감소(`px_worker_manager.cpp:120-122`), worker `execute()` 에 catch 없음 | C-01~C-05, C-08, D-3, B-R1-2 |
| X-3 | `px_sort.h:41-50` `SORT_EXECUTE_PARALLEL` 매크로 | C-03 |
| X-4 | `log_append_postpone` → `log_postpone_cache::add_redo_data` (`log_manager.c:3151`), `log_add_to_modified_class_list`, `claim_system_worker` | 페이지 fix 와 sysop 을 쥔 storage 호출자 |
| X-5 | `cubmem` block allocator 의 조용한 실패, `std::function` 멤버 | B-R2-3, B-R1-1, 5절 |
| X-6 | debug 빌드 resource tracker 가 `pgbuf_fix` 래치 후 `std::map` 에 삽입(`page_buffer.c:2593`) | debug 빌드 OOM 테스트 전체 |

## 7. Sub-task / PR 분할안 (1차 storage)

1차 Sub-task 하나 아래에 PR 을 나눈다. 각 PR 은 독립 빌드와 테스트가 가능한 크기로 잡았다. 순서는 위험도와 선행 관계를 따른다.

| PR | 범위 | 포함 finding | 비고 |
|---|---|---|---|
| P0 | 공통 helper(T1, T2), 장애 주입 seam(T6), `src/storage/AGENTS.md` 경계 규칙 보강 | - | 이후 PR 의 기반 |
| P1 | file tracker 콜백과 backup/restore | D-1, D-2, D-3, D-4 | 래치 누수로 hang 이 나는 경로. 변경 범위가 작다. |
| P2 | heap 경로 | B-R1-1, B-R1-2, B-R1-3, B-R2-1, B-R2-2, B-R2-3 | B-R1-3 은 복구 경로다. |
| P3 | bestspace | A-1, A-2 | deque 를 배열로, TLS 캐시를 malloc 으로 |
| P4 | 병렬 정렬, index build dispatch | C-01~C-05, C-08, C-09 | T3 helper 를 쓴다. `px_sort.h`(query) 수정이 필요해 X-2/X-3 과 조율한다. |
| P5 | 잔여 R2/R3, NULL 미검사 `new`, 부트 경로 | C-11, D-5, D-6, D-8, B-R3-6, 5절 항목 | 우선순위 낮음. C-13 과 D-7 은 10절에서 제외했다. |

C-06, C-07, C-10 은 X-1(base)이 해결하므로 1차 storage Sub-task 에서는 X-1 에 의존 링크만 건다.

## 8. 남은 질문 (ANALYSIS 대상)

1. C-11 `multi_index_unique_stats` 의 호출자(`locator_sr.c`, `query_executor.c`, `log_tran_table.c`)가 페이지나 락을 쥔 채 `operator[]` 를 부르는지 확인한다. 2차(전체 모듈) 범위다.
2. T1 helper 의 위치(`src/base`)와 이름, `.c` 에서의 사용 형태(lambda 또는 매크로)를 정한다.
3. CBRD-21803 을 종결할지, 이 Epic 으로 대체할지 정한다.
4. 진단용 `set_terminate`(T5)를 도입할지 정한다(서버 abort 경로와 SIGABRT 핸들러와의 상호작용).
5. 회귀 테스트 수단을 정한다. ctest unit test 의 장애 주입으로 충분한지, shell TC 가 필요한지 판단한다.

## 9. 방법과 한계

- 방법: 그룹별로 throw 가능 구문을 grep 하고(`std::` 컨테이너/`function`/`bind`/`make_*`/`to_string`/`sto*`/`regex`/`.at(`/`throw`/`try`/`catch`/`noexcept`/`new`/`push_back`/`emplace`/`insert`/`resize`/`reserve`), 지점마다 둘러싼 함수와 호출자가 쥔 자원을 읽었다. 그룹 A~D 는 subagent 4개가 병렬로, 경계(E)는 별도 subagent 가 조사했다. 핵심 R1 4건은 리드가 소스에서 직접 다시 확인했다: D-2 의 WRITE 래치(`file_manager.c:12116`, `10733-10780`), B-R1-3 의 vector, C-01 의 `qctx->mtx` 구간(7848-7873, 8000-8026), X-1 의 `std::stack<er_message>` emplace.
- 한계:
  - 정적 읽기만 했다. 실행 재현과 장애 주입은 하지 않았다.
  - `heap_file.c`(3.7만 줄)와 `btree.c`(4.2만 줄)는 grep 결과를 중심으로 읽었다. 간접 호출(함수 포인터, 다른 모듈 API) 안의 throw 는 E 그룹이 찾은 주요 API 만 반영했다.
  - Windows 빌드(`memory_wrapper` 미적용)는 범위 밖이다.
  - 그룹 근거 파일의 라인은 `ee957d8b63` 에 고정되어 있다.

## 10. 재검증과 정정 (develop `b5d51de261`, 2026-12-17)

Sub-task 를 나누기 전에 이 리포트의 항목을 `b5d51de261` (조사 시점보다 51 커밋 뒤)에서 다시 확인했다. 항목별 새 라인은 [storage-audit-evidence/revalidation-b5d51de261.md](storage-audit-evidence/revalidation-b5d51de261.md) 에 있다.

- 45개 항목 중 42개는 그대로 있다. 1개(B-R2-2)는 위치가 바뀌었지만 위험은 남아 있다. catch 가 새 함수 `heap_attrinfo_prepare_record_internal` 로 옮겨졌을 뿐, 공개 래퍼 3개는 여전히 보호받지 못한다.
- **정정: C-13 과 D-7 은 결함이 아니다.** `lockfree::hashmap::init` 은 조사 시점에도 이미 `new freelist_type` 을 try/catch 로 감싸 `ER_OUT_OF_VIRTUAL_MEMORY` 를 반환했다(`lockfree_hashmap.hpp:273-281`). 그룹 C 와 D 의 조사가 이것을 놓쳤다. 두 항목은 R3(부트 경로)였으므로 R1 16건과 R2 7건은 바뀌지 않는다. 실제 R3 는 26건이다.
- **새로 생긴 위험:** `entry::pair_oos_oids` (`thread_entry.hpp:394-398`) 가 `vector::resize` 를 호출한다. `heap_attrinfo_insert_to_oos` 는 이 함수를 try 밖에서 부른다(`heap_file.c:17263`). OOS chain 을 기록한 뒤 공개 transform 래퍼로 들어오면 예외가 빠져나간다. CBRD-29116 에 넣었다.
- **정정: 조사 범위의 파일 수.** `ee957d8b63` 의 `src/storage` 코드 파일은 86개다(`.c` 27, `.cpp` 14, `.h` 26, `.hpp` 19, 합계 221,955 줄).
  - 그룹 A~D 의 파일별 표는 이 중 79개(221,343 줄)를 다뤘다. 3절 표의 파일 수 합계 80 은 79 의 오기다. 줄 수 합계는 79개 파일의 합과 일치한다.
  - 나머지 7개 헤더(612 줄)는 어느 그룹에도 배정되지 않았다: `btree_lock.hpp`, `btree_sort_radix.hpp`, `catalog_class.h`, `extendible_hash.h`, `heap_show_scan_context.hpp`, `statistics_sr.h`, `system_catalog.h`.
  - 이 7개를 리드가 직접 확인했다. 모두 C 함수 선언과 구조체 정의만 있고, `std::` 컨테이너, `new`, `throw`, `try`, inline 함수, template 이 없다. 따라서 finding 과 R1~R4 건수는 바뀌지 않는다.
  - 다룬 헤더 38개 중 throw 가능 구문이 있는 26개는 그룹 표에 있다. 헤더 안 코드의 finding 은 `bestspace.hpp` (A-1), `ftab_set.hpp` (D-9), `record_descriptor.hpp` (B-R2-3), `btree_unique.hpp` (C-11) 등이다.
  - `.h` 도 C++ 로 컴파일되므로 헤더의 inline 코드와 template 은 그 헤더를 include 하는 모든 번역 단위(SERVER, SA, CS)에서 같은 예외 경로를 만든다. `memory_wrapper.hpp` 의 `new` 매크로는 헤더 안 코드에 적용되지 않으므로, 헤더의 `new` 는 서버 모드에서도 throw 한다(1절 결론 4).
- **정정: D-3 은 LOG_CS 를 쥐지 않는다.** 그룹 D 근거는 log 볼륨 백업이 LOG_CS 아래에서 `fileio_start_backup_thread` 를 거친다고 보았다. 그러나 `logpb_backup` 은 LOG_CS 에 들어가기 직전에 `num_threads` 를 1 로 고정한다(`log_page_buffer.c:8916`, LOG_CS_ENTER 8920). 그러면 `fileio_backup_volume` 의 `act_r_threads` 가 0 이 되어 reader task 를 만들지 않는다(`file_io_backup.c:2308-2309`). reader task 는 Step 7 의 데이터 볼륨 복사에서만, LOG_CS 밖에서 만들어진다(LOG_CS_EXIT 8569). 그때 쥔 것은 `backup_in_progress` 와 체크포인트 차단이다. D-3 은 여전히 R1 이다(이미 띄운 reader 고립, NULL 역참조). PR #9305 self-review(M6)가 찾았다. Epic, CBRD-29094, PR 본문의 같은 문장도 고쳤다.
- **조사하지 않은 새 파일:** `src/storage/internal_lob_*` 5개 파일(약 3.3k 줄)이 추가되었다. CBRD-29119 에 넣었다.

이 리포트의 PR 분할안(7절)은 다음 Sub-task 로 바뀌었다(모두 Epic CBRD-29093 아래).

| 7절 | Sub-task |
|---|---|
| P0, P1 | CBRD-29094 (helper 와 D-1~D-4) |
| P2 | CBRD-29116 heap. B-R1-2 는 CBRD-29118 로, B-R2-3 은 CBRD-29123 으로 옮겼다. |
| P3 | CBRD-29117 bestspace (B-R3-6 포함) |
| P4 | CBRD-29118 병렬 dispatch (C-01~C-05, C-08, C-09, B-R1-2, `px_sort.h`) |
| P5 | CBRD-29119 잔여 |
| X-1 | CBRD-29120 `er_stack_push` (C-06, C-07, C-10 포함) |
| X-2, X-3 | CBRD-29121 cubthread/px task 제출. X-3 매크로 수정은 CBRD-29118 이 맡는다. |
| X-4 | CBRD-29122 log |
| X-5 | CBRD-29123 cubmem allocator 와 `record_descriptor` |
| X-6 | CBRD-29119 (debug resource tracker) |
| 2차 | CBRD-29124 |
