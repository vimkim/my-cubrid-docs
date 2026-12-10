# CBRD-27933 — shell TC 불가 근거 (2026-12-10)

결론: 수정 포함 빌드 PASS / 수정 되돌린 빌드 FAIL을 내는 shell TC를 안정적으로 만들 수 없다. FI 800000은 "heap header 페이지가 이미 다른 스레드에 잡혀 있을 때"만 동작하는데, SQL·유틸리티로 heap header를 초 단위로 잡아 둘 수 있는 경로가 develop에 없다. 결함 경로는 develop의 단위 시험(`OosRealVacuumHeaderHeld.*`)이 테스트 스레드로 header를 잡아 검증한다.

## 1. QA가 말한 FI 번호

- QA 요청은 "debug FI 700000". 수정 PR CUBRID/cubrid#8417(feature/oos-merge, `95ff126a84`)이 700000으로 추가했으나, develop에서는 `FI_TEST_VACUUM_OOS_HEADER_WAIT_TIMEOUT = 800000` 으로 바뀌었다(`src/base/fault_injection.h:116`). develop의 700000은 `FI_TEST_CONNECTION_WORKER_NEW_CLIENT_REGISTER_FAIL`(무관).
- 800000 동작(`src/query/vacuum_oos.cpp:103-112`, `src/storage/oos_file.cpp` 의 notify 경로 ~4802): 기다리는 조회 대신 `heap_oos_find_vfid_nowait ()`(조건부 latch)를 부르고, **그것이 실패할 때만** latch timeout(-836/-72)을 주입한다. 즉 header가 다른 스레드에 WRITE로 잡혀 있어야 한다. FI 혼자서는 결함 경로에 들어가지 않는다.

## 2. header를 잡아 둘 후보와 실측 결과

| 후보 | 결과 | 근거 |
|---|---|---|
| 첫 BIGONE(한 페이지보다 큰 행) insert가 overflow 파일을 만들며 header WRITE를 쥔 채 FI 100002(디스크 섹터 예약 3초 hold)에 걸림 | **불가** | OOS develop은 한 페이지를 넘는 행을 거부한다: `The record cannot be stored because its size (40068 bytes) exceeds the maximum record size (16236 bytes) after moving eligible variable-length columns to out-of-row storage (OOS). A record must fit in one page.` (attempt focused run 3) |
| heap 증가(`heap_alloc_new_pages`) + FI 100002 | **불가** | 실측: B가 12000바이트 행(FORCE_INLINE)을 넣어 섹터마다 3초 hold하는 동안 `show heap capacity of t` 는 3.04초 막혔지만(대조 테이블 0.04초), vacuum의 notify 경로 nowait 조회는 성공해 hold 중에 회수가 진행됐다(Oos_num_recs 120→69, -1402 0건). hold 동안 잡힌 것은 heap 파일 헤더이고 heap header 페이지는 아니다. DELETE 경로는 vacuum이 header 조회 전에 heap 파일 헤더를 무조건 latch(`vacuum.c:2953` `file_descriptor_get`)하므로 hold가 끝날 때까지 기다린 뒤 μs 단위 경쟁만 남는다. |
| `heap_oos_find_vfid (docreate=true)` (OOS 파일 생성) + FI 100002 | 불가 | header를 오래 잡는 것은 OOS 파일이 없을 때뿐인데, OOS 값을 가진 행이 있는 heap에는 이미 OOS 파일이 있다. |
| `heap_get_num_objects` 전체 페이지 순회(header WRITE) | 비결정적 | `unloaddb --enhanced-estimates` 등. 지속 시간이 테이블 크기에 비례, 수백 MB 이상 필요. CI pod(20M DB, 1200초)에 부적합. |
| 동시 insert 부하 | 비결정적 | header latch가 μs 단위라 두 번의 nowait를 모두 실패시킬 확률이 무시할 수준. |

- 추가로 확인한 함정: header 대기를 감지하려고 띄운 `show heap capacity` 나 B의 insert가 블로커 A가 살아 있을 때 snapshot을 잡으면 그 자체가 vacuum을 막는다. A를 MVCCID 없는 REPEATABLE READ 읽기 트랜잭션으로 바꿔 해결했지만(위 heap 증가 실측이 그 결과), header가 잡혀 있지 않아 결함 경로에 닿지 못했다.
- 코드 경로 조사(header를 잡는 함수 표)에서 1순위로 본 BIGONE 방법은 위 첫 행의 이유로 실패했다.

## 3. 시도 기록

| attempt | 빌드 | 결과 |
|---|---|---|
| focused run 1, 2 | develop `dd84074ab8` debug | setup 파싱 문제(무효) |
| focused run 3 | 같음 | BIGONE insert 거부(위 표 1행) |
| focused run 4, 수정 되돌린 빌드 run 1 | develop / `CBRD-27933-nofix` `9acff0a428` (LOCAL ONLY revert, never push) | 둘 다 `-1402` 없음 → NOK. 감지기 snapshot이 vacuum을 막음 |
| 수동 실측 서버 | develop debug | hold 실측, RR 블로커 실측(위 2절) |

- TC 초안: [tc-draft-cbrd_27933.sh](tc-draft-cbrd_27933.sh)(UPDATE notify 경로 + 디스크 debug 로그로 hold 감지). header가 잡히지 않아 판정할 수 없어 TC 저장소에 올리지 않았다.
- 되돌린 빌드 `CBRD-27933-nofix`: `1669029f44`(vacuum_heap 조회 실패를 er_clear 후 NO_ERROR, #8417 이전과 같음) + `9acff0a428`(UPDATE notify 조회 실패도 같은 방식). 둘 다 LOCAL ONLY.

## 4. 기존 검증 수단

- develop `unit_tests/oos/CMakeLists.txt:458-485`: `test_oos_real_vacuum_latch_timeout`(HOME/RELOCATION 행의 조회 실패 뒤 회수, 같은 블록·다른 heap은 진행), `_retry`(실행마다 1회 조회, 1초 간격), `_shutdown`, `_reclaim_hold`. 실제 vacuum worker와 테스트 스레드가 잡은 header로 결함 경로를 직접 지난다. 결과:
  - develop `dd84074ab8`, debug_gcc_unit: `test_oos_real_vacuum_latch_timeout` 19.45s, `_retry` 17.36s, `_shutdown` 2.51s, `_reclaim_hold` 10.35s 모두 Passed.
  - `CBRD-27933-nofix` (`9acff0a428`, LOCAL ONLY), debug_gcc_unit: 네 시험 모두 `Subprocess aborted` — `vacuum_oos.cpp:126: ... vacuum_oos_find_vfid_for_heap_record (...): Assertion 'false' failed.`.
  - 이 ctest들이 CUBRID CI(gha-ci)에서 도는지는 확인하지 않았다(unit preset 빌드가 필요).

## 5. JIRA 댓글 초안

[reason-comment.txt](reason-comment.txt)
