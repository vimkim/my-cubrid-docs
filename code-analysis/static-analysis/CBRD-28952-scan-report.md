# CBRD-28952 `src/` 전체 정적 분석 스캔 및 트리아지 보고서

- **작성일**: 2026-12-15 (`Asia/Seoul`)
- **대상 독자**: CUBRID 엔진·브로커·유틸리티 개발자 및 정적 분석 트리아지 담당자
- **기준 저장소 및 커밋**: `CUBRID/CUBRID` `develop` (`b6b1a0b827`, 2026-12-15 기준)
- **연관 JIRA**:
  - EPIC: [CBRD-28952](https://jira.cubrid.org/browse/CBRD-28952) (`[EPIC] CUBRID Static Analysis`)
  - Survey: [CBRD-28953](https://jira.cubrid.org/browse/CBRD-28953)
  - Scan Sub-tasks: [CBRD-28954](https://jira.cubrid.org/browse/CBRD-28954) (CodeQL), [CBRD-28955](https://jira.cubrid.org/browse/CBRD-28955) (Clang-SA), [CBRD-28956](https://jira.cubrid.org/browse/CBRD-28956) (Clang-Tidy), [CBRD-28957](https://jira.cubrid.org/browse/CBRD-28957) (Cppcheck)
  - CI 강화 제안: [CBRD-29001](https://jira.cubrid.org/browse/CBRD-29001) (GHA CI 다중 정적 분석 도입·강화 및 로컬 실행 스크립트 검토)
- **성격 구분**: 본 문서의 스캔 수치·검증 판정·소스 위치는 `b6b1a0b827` 실측 사실이며, 후속 JIRA 분할(Wave 1 / Wave 2)은 실측 결과를 바탕으로 정리한 이슈화 계획이다.

---

## 요약 (Principal Finding)

`CUBRID/CUBRID` `develop` (`b6b1a0b827`)의 `src/` 인스코프 560개 번역 단위(TU)에 대해 **CodeQL 2.27.4**, **Clang Static Analyzer 23.1.5**, **Clang-Tidy 23.1.5**, **Cppcheck 2.22.0** 4종 스캔을 완주하고, 트리아지 우선 후보 **700건**(CodeQL 50 + Clang-SA 비-DeadStores 470 + Clang-Tidy 고신뢰 114 + Cppcheck 고신뢰 66)을 소스 컨텍스트로 직접 검증했다.

- **유효 결함 검출(도구별 검증 결과)**:
  - **CodeQL (`cubrid-bugs.qls`, traced DB)**: 50건 중 **10건 Tier 1**(기존 등록 2건 `CBRD-28083`·`CBRD-28084` 포함, **신규 8건**), **16건 Tier 2**, 24건 FP
  - **Clang Static Analyzer (`clang++ --analyze`)**: 비-DeadStores 470건 중 **35건 Tier 1**, **86건 Tier 2**, 21건 Suspicious, 328건 FP
  - **Clang-Tidy (선별 `bugprone-*`)**: 우선 검증 114건 중 **4건 Tier 1**, **18건 Tier 2**, 1건 Suspicious, 91건 FP
  - **Cppcheck 2.22.0 (필터링 XML)**: 우선 검증 66건 중 **12건 Tier 1**, **36건 Tier 2**, 18건 FP
- **도구 간 중복 제거 및 기존 JIRA 대조 후 최종 집계**:
  - **신규 `Confirmed Tier 1`**: 46개 개별 위치 → 파일·메커니즘 기준 클러스터링 시 37건(`CBRD-28083`, `CBRD-28084` 제외) 중 `cubrid-jira-dup` 추가 대조에서 확인된 기존 이슈 3건(`CBRD-28511`, `CBRD-28080`, `CBRD-28433`)을 제외해 **순신규 34건** 확정
  - **Wave 1 실제 발행 (`CBRD-28952` 직속 Sub-task 16건)**: 단독 핵심 **10건**([CBRD-28966](https://jira.cubrid.org/browse/CBRD-28966)~[CBRD-28975](https://jira.cubrid.org/browse/CBRD-28975)) + PR 단위 모듈·패턴 묶음 **6건**([CBRD-28976](https://jira.cubrid.org/browse/CBRD-28976)~[CBRD-28981](https://jira.cubrid.org/browse/CBRD-28981), 24개 결함 통합)으로 발행 완료
  - **`Confirmed Tier 2`**: ~135개 개별 위치(중복 제거) → 모듈·패턴 묶음 기준 **Wave 2 백로그(7개 묶음 후보)**로 유지
- **트리아지 핵심 교훈**: 서로 다른 도구 간 교차 검출(`area_alloc.c:347` CodeQL+Clang-Tidy, `memory_monitor_sr.cpp:315` Cppcheck+Clang-SA, `method_query_util.cpp:473` Cppcheck+Clang-SA, `broker_access_list.c:90` Cppcheck+Clang-Tidy+Clang-SA)은 매우 높은 정밀도를 보였으나, 대다수 핵심 결함은 각 도구가 **단독**으로 잡아내어 다중 도구 조합의 필요성이 확인되었다.

---

## 1. 스캔 대상 및 4종 도구 실행 통계 (`b6b1a0b827`)

### 1.1 컴파일 DB 및 스캔 범위

- 루트 편집기용 `compile_commands.json` 총 583개 엔트리 중 `src/` 외 경로(21건)와 `src/heaplayers/`, `src/win_tools/`(2건)를 제외한 **560개 TU**를 대상으로 삼았다.
- 모드 분포: `SERVER_MODE` 329, `SA_MODE` 128, `CS_MODE` 16, `OTHER` 87 (전 모듈의 `CS_MODE`/`SA_MODE` 분기를 전수 포함하려면 `build_preset_debug_gcc/compile_commands.json` 1,511개 엔트리가 필요하며, 본 1차 스캔은 파일당 대표 모드 560 TU 기준이다).

### 1.2 도구별 실행·검증 통계

| 도구 / 버전 | 실행 시간 | TU 완료 | Raw 경고 | `src/` 필터 후 | 검증 대상 | Tier 1 (기존) | Tier 2 | Suspicious | FP |
| --- | --- | --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| **CodeQL `2.27.4`** (traced, 59q) | DB 5m18.7s + 분석 6m03.7s | 560 / 560 | 50 | 50 | 50 | 10 (2) | 16 | 0 | 24 |
| **Clang-SA `23.1.5`** | 319.40s (32w) | 556 / 560 *(4 timeout)* | 1,681 | 470 *(DeadStores 1,181 제외)* | 470 | 35 (0) | 86 | 21 | 328 |
| **Clang-Tidy `23.1.5`** (`bugprone-*`) | 68.08s (32w) | 560 / 560 | 956 | 956 | 114 *(고신뢰)* | 4 (0) | 18 | 1 | 91 |
| **Cppcheck `2.22.0`** | 59.24s (`-j32`) | 560 / 560 | 1,638 | 98 *(규칙 필터)* | 66 *(고신뢰)* | 12 (0) | 36 | 0 | 18 |

- **Clang-SA 180s 타임아웃 4개 파일**: `src/parser/xasl_generation.c`, `src/query/query_executor.c`, `src/storage/btree.c`, `src/storage/heap_file.c` (대형 단일 C 파일).

### 1.3 교차 도구 중복 검출 (`Cross-tool Overlap`)

| 위치 | 검출 도구 | 결함 요약 |
| --- | --- | --- |
| `src/base/area_alloc.c:347` | CodeQL + Clang-Tidy | `memset` 크기 `sizeof(sizeof(...))`로 8바이트만 초기화 |
| `src/base/memory_monitor_sr.cpp:315-322` | Cppcheck + Clang-SA | `fopen("finalize_dump.txt", "w+")` NULL 미검사 후 `fprintf` |
| `src/method/method_query_util.cpp:473` | Cppcheck + Clang-SA | `val_str == NULL` 시 `std::string(val_str)` 크래시 |
| `src/broker/broker_access_list.c:90` | Cppcheck + Clang-Tidy + Clang-SA | `acl = realloc(acl, ...)` 실패 시 원본 포인터 누수 |
| `src/broker/cas_execute.c:8649` / `master_heartbeat.c:1452,6415` / `log_applier.c:3045,9671` | Clang-Tidy + Clang-SA | `realloc` 포인터 덮어쓰기 누수 |

---

## 2. Wave 1: `Confirmed Tier 1` 결함 클러스터 (37건) 및 발행 현황 (16건)

이미 추적 중인 CodeQL 2건(`CBRD-28083` `type_checking.c:21205`, `CBRD-28084` `schema_manager.c:724`)과 중복 점검으로 확인된 기존 이슈 3건(`CBRD-28511`, `CBRD-28080`, `CBRD-28433`)을 제외한 **순신규 34건**을 `CBRD-28952` 직속 `Sub-task` **16건**(단독 10건 + PR 묶음 6건)으로 발행했다.

### 2.0 Wave 1 발행 현황 (`CBRD-28966..28981`, 16개 직속 Sub-task)

| JIRA | 구분 | 모듈 | 포함 건수 | 요약 |
| --- | --- | --- | ---: | --- |
| [CBRD-28966](https://jira.cubrid.org/browse/CBRD-28966) | 단독 | `base` | 1 | `[Bug][base] area_alloc_blockset()에서 memset 크기 이중 sizeof로 items 배열이 8바이트만 초기화된다` |
| [CBRD-28967](https://jira.cubrid.org/browse/CBRD-28967) | 단독 | `storage` | 1 | `[Bug][storage] tde_validate_keys_file()이 sizeof(CUBRID_MAGIC_MAX_LENGTH)로 4바이트만 비교해 잘못된 키 파일을 허용한다` |
| [CBRD-28968](https://jira.cubrid.org/browse/CBRD-28968) | 단독 | `parser` | 1 | `[Bug][parser] pt_eval_function_type_aggregate()의 F_ELT 분기에서 switch break가 for 루프를 빠져나가지 못해 bad_types[4] 스택 버퍼를 넘어 쓴다` |
| [CBRD-28969](https://jira.cubrid.org/browse/CBRD-28969) | 단독 | `query` | 1 | `[Bug][query] xcache_find_xasl_id()에서 lock_object 실패로 *xcache_entry를 NULL로 비운 직후 로그 매크로가 역참조한다` |
| [CBRD-28970](https://jira.cubrid.org/browse/CBRD-28970) | 단독 | `transaction` | 1 | `[Bug][transaction] cdc_validate_lsa()의 er_set() 호출 3곳이 인자 개수 2를 빠뜨려 pageid 절단 및 가변인자 손상이 발생한다` |
| [CBRD-28971](https://jira.cubrid.org/browse/CBRD-28971) | 단독 | `transaction` | 1 | `[Bug][transaction] log_recovery.c의 last_checked_page_id가 32비트 int로 선언되어 48비트 log_lsa.pageid가 절단된다` |
| [CBRD-28972](https://jira.cubrid.org/browse/CBRD-28972) | 단독 | `transaction` | 1 | `[Bug][transaction] repl_log_insert_internal()이 LOG_REPLICATION_STATEMENT 경로에서 NULL인 class_name으로 strcmp()를 호출한다` |
| [CBRD-28973](https://jira.cubrid.org/browse/CBRD-28973) | 단독 | `broker` | 1 | `[Bug][broker] shard_proxy_handler.c에서 CAS 오류 응답 처리 시 event_p를 이중 해제(double-free)한다` |
| [CBRD-28974](https://jira.cubrid.org/browse/CBRD-28974) | 단독 | `broker` | 1 | `[Bug][broker] ux_execute_array()에서 srv_handle == NULL 오류 분기가 execute_array_error에서 NULL->prepare_flag를 역참조한다` |
| [CBRD-28975](https://jira.cubrid.org/browse/CBRD-28975) | 단독 | `loaddb` | 1 | `[Bug][loaddb] ldr_exec_query_from_file() 오류 종료 경로에서 periodic_commit == 0일 때 0으로 나눈다` |
| [CBRD-28976](https://jira.cubrid.org/browse/CBRD-28976) | 묶음 | `base` | 2 | `[Bug][base] snprintf 반환값 누적으로 인한 버퍼 초과 쓰기 2건 수정` |
| [CBRD-28977](https://jira.cubrid.org/browse/CBRD-28977) | 묶음 | `engine` | 6 | `[Bug][engine] 초기 할당·오류 경로의 미초기화 해제 및 realloc NULL 역참조 6건 수정` |
| [CBRD-28978](https://jira.cubrid.org/browse/CBRD-28978) | 묶음 | `parser` | 3 | `[Bug][parser] 쿼리 변환·타입 검사 경로 NULL 역참조 3건 수정` |
| [CBRD-28979](https://jira.cubrid.org/browse/CBRD-28979) | 묶음 | `engine` | 5 | `[Bug][engine] 경계 조건·미초기화 변수·NULL 역참조 위생 결함 5건 수정` |
| [CBRD-28980](https://jira.cubrid.org/browse/CBRD-28980) | 묶음 | `broker` | 4 | `[Bug][broker] 브로커·샤드·유틸 파일 핸들 누수·이중 fclose·미초기화 결함 4건 수정` |
| [CBRD-28981](https://jira.cubrid.org/browse/CBRD-28981) | 묶음 | `util/sp` | 4 | `[Bug][util/sp] cm_common·loaddb·sp 오류·경계 경로 UB 및 누락 반환 4건 수정` |

### 2.1 핵심 엔진·공통 계층 (`base`, `compat`, `method`, `object`, `parser`, `query`, `session`, `storage`, `transaction` — 26건)

| # | 모듈 | 위치 | 함수 | 도구 | 결함 요약 | JIRA |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `base` | `src/base/area_alloc.c:347` | `area_alloc_blockset` | CodeQL + Clang-Tidy | `memset` 크기에 `sizeof(sizeof(...))` 이중 적용으로 `items[1..255]` 미초기화 | [CBRD-28966](https://jira.cubrid.org/browse/CBRD-28966) |
| 2 | `base` | `src/base/hide_password.cpp:715, 716` | `hide_password::snprint_password` | CodeQL | `snprintf` 반환값 누적으로 절단 시 `size - length` 음수/`size_t` 언더플로 및 OOB 쓰기 | [CBRD-28976](https://jira.cubrid.org/browse/CBRD-28976) |
| 3 | `base` | `src/base/system_parameter.c:8381` | `prm_rewrite_int_list` | CodeQL | `snprintf` 반환값 누적(`s += n; len -= n`)으로 긴 정수 리스트 출력 시 버퍼 초과 쓰기 | [CBRD-28976](https://jira.cubrid.org/browse/CBRD-28976) |
| 4 | `base` | `src/base/memory_monitor_sr.cpp:315-322` | `memory_monitor::finalize_dump` | Cppcheck + Clang-SA | `fopen("finalize_dump.txt", "w+")` NULL 미검사 후 `fprintf`/`fflush`/`fclose` 호출 | [CBRD-28979](https://jira.cubrid.org/browse/CBRD-28979) |
| 5 | `base` | `src/base/databases_file.c:1528` | `cfg_create_host_list` | Clang-SA | `host_count == 0`일 때 `host_ptr--` 후 `full_host_list[-1]` 1바이트 OOB 읽기·쓰기 | [CBRD-28979](https://jira.cubrid.org/browse/CBRD-28979) |
| 6 | `base` | `src/base/object_representation_sr.c:1878, 4288` | `or_install_btids_filter_pred`, `or_install_btids_function_info` | Clang-SA | `malloc` 후 포인터 필드 미초기화 상태에서 `strdup` 실패 시 `free_and_init`로 쓰레기 포인터 해제 | [CBRD-28977](https://jira.cubrid.org/browse/CBRD-28977) |
| 7 | `base` | `src/base/packer.cpp:205, 765` | `unpack_bool`, `unpack_string_to_memblock` | Clang-SA | `check_range` 실패 후 `m_error_code` 미확인으로 미초기화 `int_val`/`len` 사용 및 `extend_to(len + 1)` | 기존 [CBRD-28511](https://jira.cubrid.org/browse/CBRD-28511) |
| 8 | `compat` | `src/compat/dbtype_function.i:1547-1550` | `db_make_error` (`db_method_static.cpp`) | Cppcheck | `API_ACTIVE_CHECKS` 미정의 인라인 경로에서 `!return_val` 분기가 `db_make_error(NULL, ...)` 호출 | [CBRD-28979](https://jira.cubrid.org/browse/CBRD-28979) |
| 9 | `method` | `src/method/method_query_util.cpp:473` | `convert_db_value_to_string` | Cppcheck + Clang-SA | `db_value_coerce` 실패 또는 `DB_NULL` 원소에서 `val_str == NULL`일 때 `std::string(NULL)` 호출 | 기존 [CBRD-28080](https://jira.cubrid.org/browse/CBRD-28080) |
| 10 | `object` | `src/object/class_object.c:8080, 8085` | `classobj_free_descriptor` | Clang-SA | `classobj_make_descriptor` 초기 할당 실패 시 미초기화 `desc->name`/`desc->valid` 해제 | [CBRD-28977](https://jira.cubrid.org/browse/CBRD-28977) |
| 11 | `parser` | `src/parser/func_type.cpp:1740` | `pt_eval_function_type_aggregate` | Cppcheck | `F_ELT` 분기 내 `if (num_bad == DIM(bad_types)) break;`가 `for`가 아닌 `switch`만 탈출해 `bad_types[4]` 스택 오버플로 | [CBRD-28968](https://jira.cubrid.org/browse/CBRD-28968) |
| 12 | `parser` | `src/parser/type_checking.c:24624, 24684` | `pt_check_recursive_expr_collation` | Clang-SA | `expr = arg2` 후 `expr != NULL` 검사 없이 `PT_IS_RECURSIVE_EXPRESSION(expr)` 역참조 | [CBRD-28978](https://jira.cubrid.org/browse/CBRD-28978) |
| 13 | `parser` | `src/parser/view_transform.c:8696` | `mq_translate_insert` | Clang-SA | `pt_check_odku_assignments`가 `NULL`을 반환할 수 있으나 검사 전 `insert_statement->info.insert.spec` 역참조 | [CBRD-28978](https://jira.cubrid.org/browse/CBRD-28978) |
| 14 | `parser` | `src/parser/view_transform.c:10184` | `mq_invert_assign_to_view` 루프 | Clang-SA | 첫 열 비가역 시 `column_prev == NULL`로 `else` 분기 탄 뒤 `(*column_prev)->next` 무조건 역참조 | [CBRD-28978](https://jira.cubrid.org/browse/CBRD-28978) |
| 15 | `query` | `src/query/execute_statement.c:10970` | `do_prepare_update` | Clang-SA | dblink `remote_server_name != NULL` 경로에서 `has_unique` 미설정 상태로 대입 | [CBRD-28979](https://jira.cubrid.org/browse/CBRD-28979) |
| 16 | `query` | `src/query/execute_statement.c:18807` | `do_replicate_statement` | Clang-SA | 호스트 변수 오류 `goto end` 시 미초기화 스택 `repl_stmt.sys_prm_context`를 `free()` | [CBRD-28977](https://jira.cubrid.org/browse/CBRD-28977) |
| 17 | `query` | `src/query/string_opfunc.c:16863` | `db_to_number` | Clang-SA | `TO_NUMBER` `N_END` 공백 스킵 후 미초기화 `next_fsp` 대입 및 역참조 | [CBRD-28979](https://jira.cubrid.org/browse/CBRD-28979) |
| 18 | `query` | `src/query/xasl_cache.c:1278` | `xcache_find_xasl_id` | Clang-SA | `lock_object` 실패 시 `*xcache_entry = NULL;` 직후 `XCACHE_LOG_ENTRY_ARGS(*xcache_entry)` 역참조 | [CBRD-28969](https://jira.cubrid.org/browse/CBRD-28969) |
| 19 | `session` | `src/session/session.c:1324` | `session_add_variable` | Clang-SA | `var->name` `malloc` 실패 후 `goto error`에서 미초기화 `var->value`에 `pr_clear_value()` 호출 | [CBRD-28977](https://jira.cubrid.org/browse/CBRD-28977) |
| 20 | `storage` | `src/storage/tde.c:394` | `tde_validate_keys_file` | Clang-Tidy | `sizeof(CUBRID_MAGIC_MAX_LENGTH)`(=4)만 비교해 임의의 `"CUBR..."` 파일을 마스터 키 파일로 통과 | [CBRD-28967](https://jira.cubrid.org/browse/CBRD-28967) |
| 21 | `storage` | `src/storage/btree_load.c:1867` | `btree_load_index` | Clang-SA | `line 1601` 이전 `goto error` 경로에서 미초기화 `load_args->ovf_dir_entries`를 `free_and_init` | [CBRD-28977](https://jira.cubrid.org/browse/CBRD-28977) |
| 22 | `transaction` | `src/transaction/log_applier.c:2942-2943` | `la_find_log_pagesize` | Clang-Tidy | `act_log->hdr_page = realloc(...)` 직후 NULL 검사 없이 `act_log->hdr_page->area` 역참조 | [CBRD-28977](https://jira.cubrid.org/browse/CBRD-28977) |
| 23 | `transaction` | `src/transaction/replication.c:650` | `repl_log_insert_internal` | Clang-SA | `LOG_REPLICATION_STATEMENT` 경로에서 `class_name == NULL` 상태로 `strcmp(class_name, CT_SERIAL_NAME)` 호출 | [CBRD-28972](https://jira.cubrid.org/browse/CBRD-28972) |
| 24 | `transaction` | `src/transaction/locator_sr.c:15808` | `redistribute_partition_data` | Clang-SA | 초기 `goto exit` 시 `is_part_scancache_started` 미확인으로 미초기화 `scan_cache.page_watcher.pgptr` 검사 | 기존 [CBRD-28433](https://jira.cubrid.org/browse/CBRD-28433) |
| 25 | `transaction` | `src/transaction/log_manager.c:17308, 17314, 17356` | `cdc_validate_lsa` | CodeQL | `er_set(..., ER_CDC_INVALID_LOG_LSA, LSA_AS_ARGS(lsa))` 3곳에서 인자 개수 `2` 누락으로 가변인자 손상 | [CBRD-28970](https://jira.cubrid.org/browse/CBRD-28970) |
| 26 | `transaction` | `src/transaction/log_recovery.c:2749, 2920` | `log_recovery_analysis` | CodeQL | 32비트 `int last_checked_page_id`에 48비트 `log_lsa.pageid` 대입으로 페이지 ID 절단 | [CBRD-28971](https://jira.cubrid.org/browse/CBRD-28971) |

### 2.2 브로커·공통 유틸·SP·적재기 계층 (`broker`, `cm_common`, `loaddb`, `sp` — 11건)

| # | 모듈 | 위치 | 함수 | 도구 | 결함 요약 | JIRA |
| --- | --- | --- | --- | --- | --- | --- |
| 27 | `broker` | `src/broker/shard_proxy_handler.c:433` | `proxy_handler_process_cas_response` | Clang-SA | `proxy_handler_process_cas_error`가 이미 `proxy_event_free(event_p)` 후 `-1` 반환 시 호출자가 이중 해제 | [CBRD-28973](https://jira.cubrid.org/browse/CBRD-28973) |
| 28 | `broker` | `src/broker/broker_log_replay.c:1687` | `close_file` | Clang-SA | `open_file` 실패 시 `PROC_ERR`가 포인터를 `NULL`로 비우지 않고 닫은 뒤 `log_replay` `end:`가 이중 `fclose` | [CBRD-28980](https://jira.cubrid.org/browse/CBRD-28980) |
| 29 | `broker` | `src/broker/shard_metadata.c:248, 337` | `shard_metadata_read_key`, `shard_metadata_read_conn` | Clang-SA | 두 함수 모두 정상 `return 0;` 경로에서 `fclose(file)` 호출 누락(매 호출 FD 누수) | [CBRD-28980](https://jira.cubrid.org/browse/CBRD-28980) |
| 30 | `broker` | `src/broker/cas_execute.c:3702` | `ux_execute_array` | Clang-SA | `srv_handle == NULL` 검사 후 `execute_array_error:`로 이동해 `srv_handle->prepare_flag` 역참조 | [CBRD-28974](https://jira.cubrid.org/browse/CBRD-28974) |
| 31 | `broker` | `src/broker/cas_runner.c:330, 340` | `main` | Clang-Tidy | `pthread_create(...) < 0` 체크로 생성 실패를 놓치고 미초기화 `thr_id[i]`로 `pthread_join` 호출 | [CBRD-28980](https://jira.cubrid.org/browse/CBRD-28980) |
| 32 | `broker` | `src/broker/broker.c:756, 1758` | `send_error_to_driver`, `restart_appl_server` | Clang-SA | `'X'` 패킷 시 미초기화 `driver_info` 바이트 OR 연산(`756`), 빈 PID 파일 시 미초기화 `old_pid` 사용(`1758`) | [CBRD-28980](https://jira.cubrid.org/browse/CBRD-28980) |
| 33 | `cm_common` | `src/cm_common/cm_mem_cpu_stat.c:828, 930` | `cm_get_proc_stat`, `cm_get_host_stat` | Clang-SA | `statm` 실패 시 미초기화 `vmem_pages`/`rmem_pages`, `/proc/meminfo` 누락 시 미초기화 `buffers`/`cached` 가산 | [CBRD-28981](https://jira.cubrid.org/browse/CBRD-28981) |
| 34 | `cm_common` | `src/cm_common/cm_nameval.c:421` | `nv_read_from_file` | Clang-SA | 마지막 줄에 `\n`이 없을 때 `next == NULL` 상태에서 `p = next + 1` 수행(UB) | [CBRD-28981](https://jira.cubrid.org/browse/CBRD-28981) |
| 35 | `loaddb` | `src/loaddb/load_db.c:1246` | `ldr_exec_query_from_file` | Clang-SA | 오류 종료 `end:`에서 `args->periodic_commit == 0` 가드 없이 나눗셈 수행(SIGFPE) | [CBRD-28975](https://jira.cubrid.org/browse/CBRD-28975) |
| 36 | `loaddb` | `src/loaddb/load_db.c:507` | `ldr_compare_table_meta` | Clang-SA | 마지막 속성(`comma == NULL`) 처리 후 `p = comma + 1` 포인터 연산(UB) | [CBRD-28981](https://jira.cubrid.org/browse/CBRD-28981) |
| 37 | `sp` | `src/sp/pl_comm.c:272, 331` | `pl_connect_server_uds`, `pl_open_tcp_client` | Clang-SA | `socket()` 실패(`-1`) 또는 `gethostbyname_uhost()` 실패(`NULL`) 시 반환하지 않고 `connect(-1)`/`memcpy(hp->h_addr)`로 진행 | [CBRD-28981](https://jira.cubrid.org/browse/CBRD-28981) |

---

## 3. Wave 2: `Confirmed Tier 2` 모듈·패턴 묶음 후보 요약

| 묶음 | 모듈 | 패턴 / 결함 | 대상 건수 및 대표 위치 |
| --- | --- | --- | --- |
| W2-1 | `broker` | `realloc` OOM 포인터 덮어쓰기 누수 + `malloc` NULL 미검사(`cas_cgw_odbc.c:3556`) + 오류/정상 경로 `malloc`/`FILE*` 누수 | `broker_access_list.c:90`, `broker_admin_so.c:895`, `cas_execute.c:8649,9363`, `cas_network.c:428`, `shard_proxy_io.c:314`, `cas_cgw_odbc.c:1026,1271,3556`, `broker_log_top_tran.c:280`, `broker_monitor.c:736,2798`, `broker_tester.c:2804`, `cas.c:898`, `cas_common_main.c:108`, `broker_log_converter.c:64`, `cas_query_info.c:135` |
| W2-2 | `broker` + `cm_common` + `connection` | `printf`/`fscanf` 서식 지정자 부호 불일치 (`%d` vs `unsigned int`/`uint32_t`, `%lu` vs `long`) | `broker_acl.c:395..451` (5), `shard_statement.c:1020`, `broker_tester.c:2772,2784`, `broker_monitor.c:2575`, `cm_mem_cpu_stat.c:827`, `coordinator.cpp:292,293` |
| W2-3 | `storage` + `transaction` + `base` | 디버그 로그(`_er_log_debug`) 포맷 불일치 (`UINT64`/`INT64`/`size_t`/`long long`에 `%d`) | `page_buffer.c:4739,4740`, `log_tran_table.c:6246`, `log_page_buffer.c:6610,6780`, `log_recovery.c:4683,4684`, `resources.cpp:168` |
| W2-4 | `connection` | `assert_release(false)` release 빌드 fall-through 역참조 + `css_free_conn` `NULL - array` + `malloc` 누수 | `coordinator.cpp:745-751`, `connection_worker.cpp:2915-2921`, `master_connector.cpp:1323`, `connection_sr.c:923`, `connection_list_cl.cpp:498` |
| W2-5 | `compat` + `object` + `parser` + `query` + `transaction` | `realloc` OOM 포인터 덮어쓰기 및 `malloc` 오류 경로 누수 | `db_query.c:1130`, `db_macro.c:2194..2543`, `schema_manager.c:6304`, `transform_cl.c:477`, `class_description.cpp:350..504`, `trigger_*`, `parser_support.c:4703`, `xasl_to_stream.c:9313`, `execute_statement.c:7112,16055,18350`, `partition.c:651`, `locator.c:1030,1702`, `locator_cl.c:2789`, `log_applier.c:3045,9671`, `log_manager.c:14780`, `log_tran_table.c:240`, `sp_catalog.cpp:674`, `extendible_hash.c:3515`, `session.c:1393`, `locale_support.c:7965`, `util_func.c:277`, `cm_dep_tasks.c:2834` |
| W2-6 | `executables` | 유틸리티 종료·오류 경로 `FILE*`/`malloc` 누수, `genlocale` `strlen(NULL)`, `unload_schema.c:5175` `query_user` 오타, `master_heartbeat.c` 미사용 함수 및 뮤텍스 내 `popen` 블로킹 | `checksumdb.c:557,862`, `util_cs.c:4809`, `compactdb.c:148`, `unload_object_file.c:951`, `unload_schema.c:5192`, `master_heartbeat.c:1491,6418,6927,7130,7182`, `util_sa.c:2731,2743`, `csql.c:875,3046`, `csql_support.c:1030` |
| W2-7 | `parser` + `object` + `query` + `storage` + `transaction` | 오류/예외 경로 NULL 역참조, `StackAddressEscape`, 미초기화 디버그/오류 읽기, `PT_ERRORf` 잉여 인자 `ER_DBLINK` | `parse_dbi.c:962`, `name_resolution.c:402,1356,14444,14460`, `semantic_check.c:10676`, `schema_manager.c:15398`, `transform_cl.c:3514`, `query_rewrite_term.c:3063`, `list_file.c:6726`, `query_manager.c:222,223`, `query_aggregate.cpp:3969,4001`, `query_hash_scan.c:2299`, `disk_manager.c:2349`, `catalog_class.c:5322`, `file_io.c:1271`, `file_io_backup.c:2958,4634`, `page_buffer.c:16696`, `boot_sr.c:6015`, `locator_sr.c:9022`, `log_2pc.c:1843`, `load_common.cpp:1550`, `load_server_loader.cpp:484`, `px_scan.cpp:2106`, `network_interface_sr.cpp:11083`, `tz_compile.c:856`, `xml_parser.c:131,966`, `perf_monitor.c:4248`, `databases_file.c:424`, `cm_nameval.c:477` |

---

## 4. `Suspicious` (22건) 및 주요 오탐 패턴 요약

- **`Suspicious` (22건)**:
  - `Clang-Tidy` (1건): `src/thread/thread_manager.hpp:417` (`map_entries` 루프 내 `std::forward<Args>(args)...` — 현재 7개 호출부는 안전하나 rvalue 이동 인자 추가 시 2회차 루프에서 use-after-move 위험)
  - `Clang-SA` (21건): `schema_manager.c:14558` (`n_attrs == 0` 가드 부재), `log_manager.c:18149` (`cdc_cleanup` `tmp->log_info` 선역참조 후 `tmp != NULL` 검사), `execute_statement.c:10766,11298,12627` (`statement == NULL` 허용 조건 뒤 `REPEATABLE READ` 우변 역참조), `system_parameter.c:10350,10394`, `tz_support.c:2647,2653`, `load_sa_loader.cpp:1496,4481,7247`, `list_file.c:6275,6314`, `lock_free.c:663`, `set_object.c:436`, `parse_tree_cl.c:10497`, `locator_sr.c:5312` 등.
- **대표 오탐(False Positive) 그룹**:
  - `Clang-SA` `unix.MismatchedDeallocator` (28건): `memory_wrapper.hpp` 인라인 `operator new[]` → `malloc` 모델링.
  - `Clang-SA` `MONITOR_WAITING_THREAD(elapsed_time)` (11건): `prm_get_integer_value(PRM_ID_MNT_WAITING_THREAD)` 연속 2회 호출 간 일관성 미추론.
  - `Clang-SA` 방어적 `if (ptr)` 분기로 인한 `core.NullDereference` 및 교차 TU 불변식 오탐 (~180건).
  - `Clang-Tidy` `bugprone-unhandled-code-paths`(24), `suspicious-missing-comma`(13, `UTIL_EXE_EXT`/`\x` 분리), `too-small-loop-variable`(10), `pointer-arithmetic-on-polymorphic-object`(7).
  - `CodeQL` `localtime_r` 기반 `cpp/overrunning-write`(3) 및 `float` 전용 `db_macro.c:2229,2238`(2, `double`은 `CBRD-28092`에서 이미 수정), 의도된 인라인 포인터 연산 `cpp/suspicious-pointer-scaling`(3).
