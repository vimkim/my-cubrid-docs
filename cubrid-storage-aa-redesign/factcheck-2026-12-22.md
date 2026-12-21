# 2026-12-22 코드 팩트체크 추록 (`develop` `ee957d8b63` 기준)

| 항목 | 내용 |
| --- | --- |
| 작성일 | 2026-12-22 (Asia/Seoul) |
| 확인 기준 `develop` HEAD | `ee957d8b6339d2fa2a641a089f873ec35f04a62e` (`2026-12-15 21:14:21 +0900`, `[CBRD-28335] Fail server start and createdb when the DWB volume cannot be created (#8984)`) |
| 원본 제안서 기준 커밋 | `dd84074ab80659cbc9300d01b36803c032a7a06c` (`2026-12-10`, [proposal.md](proposal.md) `2026-12-13` 작성) |
| 확인 방법 | 읽기 전용 코드 교차 확인 (빌드·실행·외부 게시 없음) |

이 추록은 [proposal.md](proposal.md) 본문(`dd84074ab8` 기준)을 보존한 채, `2026-12-22` 시점 `CUBRID/cubrid` `develop` (`ee957d8b6339d2fa2a641a089f873ec35f04a62e`) 코드와 대조하여 **이미 머지된 항목, Phase 0 심각도·회귀 리스크 재평가, `LOG_CS`·`pgbuf`·HA 현행 동작 차이**를 기록한다.

---

## 1. 이미 `develop`에 머지되어 해소된 항목

1. **커밋 가시성 및 `unique-stats`의 `complete_mvcc` 밖 이동 (`#9050`, `2026-12-14` 머지)**
   - 커밋: `3ccf8d3519b7f45785996275c6115f1bd293af8a` (`[CBRD-28303] [CBRD-28397] Make a commit visible only after its commit record is appended (#9050)`)
   - 확인 근거:
     - `src/transaction/log_manager.c:5673`에서 `logtb_tran_update_all_global_unique_stats(thread_p)`를 커밋 로그 기록 전에 먼저 호출하고, `log_append_commit_log(thread_p, tdes, &commit_lsa)`(`:5715`) 이후 `log_publish_commit(thread_p, tdes)`(`:5634, 5720`)로 MVCC 가시성을 공개한다.
     - `mvcctable::complete_mvcc()`(`src/transaction/mvcc_table.cpp:523`) 내부에서는 unique-stats 로깅을 호출하지 않는다.
   - **잔여 후속 후보(별도 비효율)**: `src/transaction/log_tran_table.c:4192, 4204, 4214, 4238, 6272, 6342, 6347` — `logtb_tran_update_delta_hash_func()`가 인덱스마다 `logtb_unique_stats_index_exists()`와 `logtb_update_global_unique_stats_by_delta()`로 2회 조회를 수행하고, `stats->mutex`를 잡은 채 인덱스별 `RVBT_LOG_GLOBAL_UNIQUE_STATS_COMMIT` WAL 레코드를 기록한다 (`RVBT_2PC_UNIQUE_STATS` 배치 패킹 패턴은 `:4411`에 존재).

2. **적응형 커밋 배칭 윈도우 (`#8731`, `2026-12-13` 머지)**
   - 커밋: `e858375ffc19b6f1e79b7b496665069537fb28b3` (`[CBRD-28367] Add an adaptive commit batching window to the log flush daemon (#8731)`)
   - 확인 근거: `src/transaction/log_manager.c:11319-11348` — `log_flush_execute()`가 `LOG_CS_ENTER` 이전에 `cublog::commit_batch.refresh()` 및 `cublog::commit_batch.wait_before_drain()`을 이미 수행한다.

---

## 2. Phase 0 결함 심각도·회귀 리스크 재평가 (`V23`, `AA-24`, `V13a`/`V14`/`V16`)

1. **`V23` 심각도 하향 (정합성 결함이 아닌 write-only 디버그 필드 오타)**
   - 근거: `src/transaction/mvcc_table.cpp:600-601`에 `m_last_completed_mvccid = mvccid;` 직후 `m_last_completed_mvccid = mvcc_trans_status::SUBTRAN;` 덮어쓰기 오타(`m_event_type` 의도)가 실존한다.
   - 재평가: `src/transaction/mvcc_table.hpp:54-55`에 `// just for info`로 명시되어 있으며 `src/` 전체 검색 결과 생성자(`mvcc_table.cpp:118-119`), 상태 복사(`:517-518`), 갱신(`:536-537, 600-601`) 외 **어디에서도 읽지 않는 write-only 디버그 필드**다. 치명 정합성 오류가 아니라 경량 정리 대상으로 분류한다.

2. **`AA-24` 회귀 리스크 주의 (단순 한 줄 수정 금지 — 드레인 경합 감사 선행)**
   - 근거: `src/connection/server_support.c:1631-1647` (`css_check_ha_log_applier_working()`)의 `!= HA_LOG_APPLIER_STATE_WORKING || != HA_LOG_APPLIER_STATE_DONE` 항진식으로 인해 항상 `false`를 반환하는 버그는 실존한다.
   - 재평가: `||`를 `&&`로 수정하면 `TO_BE_STANDBY -> STANDBY` 전환(`:1471-1493, 1743, 1910-1918`)과 `logtb_disable_update()` 호출 경로가 수년 만에 다시 활성화된다. 단순 한 줄 패치로 취급하지 말고 `:1561-1588` (`css_check_ha_server_state_for_client`)의 활성 클라이언트 드레인 경합을 감사한 뒤 수정해야 한다.

3. **`V13a`, `V14`, `V16` 실존 재확인**
   - `V13a` (release `vacuum_heap` 무한 재시도): `src/query/vacuum.c:1645-1665` — `#if defined (NDEBUG)` 내부의 `er_clear (); error_code = NO_ERROR; continue;`가 `page_ptr = obj_ptr;` 전진 이전에 실행된다.
   - `V14` (release `vacuum_Block_data_buffer` 유실): `src/query/vacuum.c:477, 3353` — `VACUUM_BLOCK_DATA_BUFFER_CAPACITY 1024`, `vacuum_Block_data_buffer->produce (block_data)` 실패 시 release 빌드에서 블록을 건너뛴다.
   - `V16` (server mode `dropped_files` 미정리): `src/query/vacuum.c:1124, 7400` — `vacuum_cleanup_dropped_files()` 호출부가 SA_MODE 경로(`:1124`)에만 존재한다.

---

## 3. `LOG_CS`·WAL·MVCC·`pgbuf` 현재 구조 및 잔여 병목 정정

1. **`LOG_CS` 현행 메커니즘과 분리 시 선행 요건**
   - 일반 쓰기 워커는 `src/transaction/log_append.cpp:1420-1582`에서 `prior_lsa_mutex`로 로그를 적재한 뒤 `src/transaction/log_page_buffer.c:4163` (`logpb_flush_pages()`)에서 flush daemon 완료를 대기하며 `LOG_CS`를 직접 잡지 않는다.
   - `logpb_flush_all_append_pages()`(`src/transaction/log_page_buffer.c:3352`)는 HA 활성 시 `:3602`에서 `LOG_CS_DEMOTE`를 호출한 뒤 백그라운드 아카이빙(`:2950`, 호출 `:3857`)과 HA LWT 대기(`:4019` `flush_end_cond`)를 수행하고 `:4042`에서 `LOG_CS_PROMOTE`한다.
   - 실제 병목은 단일 `log_Flush_daemon` 파이프라인 정체, `src/transaction/log_append.cpp:302, 443, 527, 558, 598, 643, 872, 1104, 1150, 1184, 1221, 1333`의 레코드당 다중 `malloc` 및 `logpb_append_prior_lsa_list()`(`log_page_buffer.c:3155`) 교차-스레드 해제, `:1610`의 `thread_sleep (1)`, 동기 아카이빙에 있다.
   - `LOG_CS` 본체를 분리할 경우 `log_Pb.partial_append`(`log_page_buffer.c:241, 3518-3571`) 4상태 머신과 `nxio_lsa`-last 순서를 지키는 슬랩/복사 설계가 필요하다.

2. **MVCC 전역 락 및 `pgbuf` 잔여 병목 + 기존 TSan 데이터 레이스**
   - MVCC 잔여 병목: `src/transaction/mvcc_table.hpp:123, 125` 및 `src/transaction/mvcc_table.cpp:528, 592, 616, 627` — `m_new_mvccid_lock` 전역 mutex와 `m_active_trans_mutex` 내부의 `BITAREA_MAX_MEMSIZE`(4000B, `src/transaction/mvcc_active_tran.hpp:74-81`) 복사.
   - `pgbuf` 현행 및 잔여 병목: `src/storage/page_buffer.c:8417` (`pgbuf_search_hash_chain`), `:8542` (`pgbuf_lockfree_fix_ro`), `:8633` (`pgbuf_lockfree_unfix_ro`) 등 lock-free RO fast path가 이미 구현돼 있으나 `:8559`(`fcnt == 0`) 및 `:8641`(`fcnt == 1`)에서 fast path를 빠져나가 mutex 폴백이 발생한다. 또한 단일 `Aout_mutex`(`:642`), 미패딩 `struct pgbuf_buffer_hash`(`:564`)·`struct pgbuf_lru_list`(`:574`), 공유 `lru_victim_req_cnt`(`:691`), 단일 `pgbuf_page_flush_daemon_task` / `pgbuf_Flush_helper`(`:881, 18412, 18565`), 단일 `dwb_flush_block_daemon`(`src/storage/double_write_buffer.cpp:402`), `PGBUF_CHKPT_MAX_FLUSH_RATE 1200`(`page_buffer.c:334`)이 병목이다.
   - **기존 TSan 데이터 레이스**: `src/storage/page_buffer.c:8616-8630` (`pgbuf_search_hash_chain_no_bcb_lock`의 비원자적 `hash_next`/`vpid` 읽기) 및 `src/transaction/mvcc_active_tran.hpp:88-90` (`volatile MVCCID m_bit_area_start_mvccid`, `volatile size_t m_bit_area_length`). TSan 검증을 머지 게이트로 삼으려면 기존 레이스 베이스라인·억제 목록 정리가 먼저 필요하다.

---

## 4. HA·복제·브로커 정정 및 실무 고려사항

1. **`ping_hosts` 설정 가드 한계**
   - `src/executables/master_heartbeat.c:5065-5087`에서 `ha_ping_hosts`가 비어 있으면 `ha_tcp_ping_hosts`로 폴백하므로 설정 가드는 두 파라미터를 함께 검사해야 한다.
   - 또한 `:1052` 및 `:1554-1576`에서 주기 검사 실패 시 `is_ping_check_enabled = false`로 자동 해제되며 비대칭 네트워크 단절에서는 split-brain을 막지 못하므로, 근본 방어는 Quorum/Witness Lease 및 Epoch Fencing이 필요하다.

2. **`fail_counter` 노출 현황과 부족한 항목**
   - `src/transaction/log_applier.c:6023, 6051, 6178, 7237, 8409`에서 적용 실패 시 `fail_counter++` 후 건너뛰는 동작은 실존하나, 조회 자체는 이미 `_db_ha_apply_info`, `cubrid applyinfo`(`:9138`), JSON 출력(`:10973`)에 노출되어 있다.
   - 실제로 부족한 것은 `src/base/perf_monitor.h:439`(`PSTAT_HA_REPL_DELAY`만 존재)의 HA 지연·오류 지표와 silent skip을 막는 fail-fast 정책(`ha_apply_on_conflict`)이다.

3. **단일 스레드 `applylogdb` 및 PK·FK·Serial·브로커 제약**
   - `src/transaction/log_applier.c:466-472`에 `TODO(CBRD-26618)`가 명시된 대로 현재 `applylogdb`는 단일 스레드다.
   - `src/transaction/locator_sr.c:5719, 6160, 6561` (`LOG_CHECK_LOG_APPLIER`에서 FK 검사 스킵), `:11140, 11676` (PK 없는 테이블 `need_replication = false`), `:9635` (`serial_repl_prepare`) 제약을 그대로 둔 채 Partitioned-Write AA를 얹으면 정합성 공백이 발생한다.
   - `src/broker/shard_parser.c:224, 692, 874`는 `TT_SHARD_HINT` 렉서일 뿐 SQL 테이블 파서가 없으므로, 초기 Partitioned-Write AA에서는 브로커 SQL 파서 대신 서버 측 비소유 쓰기 차단 및 클라이언트/힌트 라우팅으로 범위를 제한해야 한다.
