## Purpose

OOS(Out-of-row Overflow Storage) 구현에 대한 최종 리뷰([PR #7990](https://github.com/CUBRID/cubrid/pull/7990) 후속)에서 제기된 성능·경합 개선 항목 8건([CBRD-28278](https://jira.cubrid.org/browse/CBRD-28278))을 정리·구현하고, 변경 전후 성능 및 설계 보류/측정 과제의 정량 근거를 확보합니다.

- 동시 OOS INSERT 시 `heap_oos_find_vfid_internal`의 불필요한 힙 헤더 `PGBUF_LATCH_WRITE` 경합 제거 (#1)
- OOS reclaim 경로(`oos_delete_chain` / `oos_stats_record_delete`)에서 단일 청크·동일 페이지 연속 청크의 이중 페이지 fix 제거 및 OOS 헤더 통계 갱신 배치화 (#2)
- `VACUUM_RECORD_DELETE_INSID_PREV_VER` 전용 live OOS 행에 대한 힙 헤더 OOS VFID 조회 생략 (#3B)
- 9개 이상 컬럼을 가진 테이블에서 `heap_attrinfo_determine_disk_layout`의 행당 컬럼 크기 벡터(`std::vector<int>`) 동적 할당 제거 (#4)
- `OR_CLASSREP::has_oos_force_outline` 플래그 및 `HEAP_SCANCACHE` 캐싱으로 non-`FORCE_OUTLINE` 테이블의 client copyarea/workspace 경로(`locator_finalize_oos_record`)에서 행당 `heap_classrepr_get` 반복 호출 제거 (#5)
- `cubload::server_object_loader::collect_class_recdes` 배치 플러시 한계 판정의 `capacity()` 오용을 `size()`로 수정 (#6)
- 설계·의존성 사유로 미변경한 #3A(ADR-0008 크래시 안전성), #7(`CBRD-28274` 게이트), #8(wide table 측정 과제)의 정량 실측 근거 확보

*(참고: 행당 `heap_pending_record` / OOS 벡터 `malloc`/`free` 제거는 별도 이슈인 `CBRD-28312`에서 다루므로 본 PR에서 중복 변경하지 않았습니다.)*

## Implementation

### 1. OOS 파일 조회 래치 범위 축소 (`src/storage/heap_file.c`)
- `heap_oos_find_vfid_internal`이 먼저 `PGBUF_LATCH_READ`로 힙 헤더를 고정해 `oos_vfid`가 이미 존재하면 즉시 반환하고 unfix하도록 변경했습니다.
- `VFID_ISNULL(&heap_hdr->oos_vfid) && docreate`인 최초 생성 경로에서만 `READ` 래치를 해제하고 `PGBUF_LATCH_WRITE`로 재고정한 뒤 double-checked locking으로 `oos_vfid`를 생성·기록합니다.

### 2. OOS reclaim 동일 페이지/단일 청크 최적화 및 헤더 통계 배치화 (`src/storage/oos_file.cpp`)
- `oos_delete_chain`에 단일 청크(`next_chunk_oid`가 null) 직접 `WRITE` 고정 fast path를 추가해 `oos_collect_chain_prefix`의 선행 `READ` 고정을 제거했습니다(단, 결함 주입 테스트 `FI_TEST_OOS_RECLAIM_HEAD_FIX_TIMEOUT` 활성 시 기존 2단계 경로 유지).
- 다중 청크 체인 삭제 루프에서 다음 청크가 동일 페이지이면 `pgbuf` `WRITE` 래치를 유지한 채 연속 처리하고 페이지 이탈/완료 시에만 `oos_reclaim_finish_page` 및 unfix를 수행합니다.
- `oos_delete_chain` / `oos_collect_chain_prefix`에 이미 읽은 `known_head_header`를 전달해 다중 청크 체인 회수 시 head 페이지 중복 `READ`/`WRITE` 고정을 피하도록 개선했습니다.
- `oos_stats_record_delete` / `oos_stats_flush_header_updates` 및 `oos_reclaim_batch_context`를 도입해 reclaim 배치(`oos_rv_reclaim_on_postpone`, 2건 이상 `oos_reclaim_notified_chains`) 동안 동일 페이지 `WRITE` 래치 유지 및 OOS 헤더 페이지(`best[]`) 갱신 지연·중복 병합(최대 `32`개 페이지 엔트리 버퍼) 후 1회 conditional flush를 수행하도록 개선했습니다(`er_stack_push`/`er_stack_pop` 보호로 지연 헤더 갱신 시 반환 오류 스택 보존).

### 3. Vacuum live OOS 행 VFID 조회 생략 및 #3A 유지 근거 (`src/query/vacuum.c`)
- `vacuum_heap_prepare_record`가 `MVCCID threshold_mvccid`를 받아 `REC_RELOCATION`, `REC_BIGONE`, `REC_HOME`에 대해 `helper->can_vacuum = mvcc_satisfies_vacuum(...)`를 먼저 평가하고, `VACUUM_RECORD_REMOVE`일 때만 `vacuum_heap_prepare_oos_vfid`를 호출합니다.
- **#3A (`has_oos` `REC_HOME` 삭제 시 전체 홈 레코드 undo 로깅)**: ADR-0008에 따라 `RVVAC_HEAP_RECORD_VACUUM` sysop과 `LOG_SYSOP_START_POSTPONE` 사이의 크래시/실패 복구 시 힙 슬롯 복원을 보장하기 위해 compact stub 기반 홈 레코드 undo가 필수이므로 변경하지 않고, 실제 WAL 발생량(1,000행 삭제 시 log append 3,308건 / log page I/O write 98페이지)을 측정해 보고서에 기록했습니다.

### 4. 비-OOS 다중 컬럼 행 레이아웃 계산 시 행당 벡터 할당 제거 (`src/storage/heap_file.c`)
- `heap_attrinfo_determine_disk_layout`에서 `small_column_size[8]` 및 9개 이상 컬럼 테이블에서 발생하던 행당 `std::vector<int> large_column_size` 힙 동적 할당을 제거했습니다. 첫 번째 루프의 `pr_data_writeval_disk_size` 인라인 크기 합산은 유지하고, 행이 기준(`oos_inline_target_size`)을 초과해 OOS 강등 후보를 선별해야 하는 경우에만 후보 루프에서 컬럼별 크기를 다시 계산하도록 변경했습니다.

### 5. `FORCE_OUTLINE` 여부 스키마·스캔 캐시 전파 (`src/base/object_representation_sr.{h,c}`, `src/storage/heap_file.{h,c}`, `src/storage/heap_oos.{hpp,cpp}`, `src/transaction/locator_sr.c`)
- `OR_CLASSREP`에 `has_oos_force_outline` 비트필드를 추가해 클래스 representation 로드 시 `OR_ATTRIBUTE_OOS_STORAGE_FORCE_OUTLINE` 컬럼 유무를 1회 계산합니다.
- `HEAP_SCANCACHE`에 `oos_prep_class_oid`, `oos_prep_repr_id`, `oos_prep_has_force_outline` 캐시를 추가(`reset_oos_prep()`로 수명주기·루트클래스 전환 시 초기화)하고, `heap_oos_needs_record_preparation(..., HEAP_SCANCACHE *scan_cache)`가 힙 레코드가 inline이고 캐시 상 `!has_force_outline`이면 `heap_classrepr_get` 호출 없이 즉시 `needs_prep = false`를 반환하도록 개선했습니다.

### 6. `loaddb` 서버 로더 배치 크기 기준 수정 (`src/loaddb/load_server_loader.cpp`)
- `server_object_loader::collect_class_recdes`의 8 MiB retained limit 검사에서 `m_recdes_collected.capacity ()` 대신 실제 적재 건수인 `m_recdes_collected.size ()`를 사용하도록 수정했습니다.

### 7. 미변경·측정 과제(#7, #8) 및 단위 테스트 빌드 호환 수정
- **#7 (`redistribute_partition_data` 재인코딩)**: 선행 의존 이슈인 `CBRD-28274`(파티션 OOS 처리 수정)가 `develop`에 미반영 상태이므로 본 PR에서는 `ALTER TABLE ... COALESCE PARTITION` 기준선만 측정하고 구현은 후속으로 보류했습니다.
- **#8 (Wide table 소형 컬럼 OOS 강등)**: 정책 변경 없이 `oos_trigger_threshold=0`(자동 `4,060`B) vs `16236` 실측 비교를 수행해 보고서에 수록했습니다.
- `unit_tests/oos/test_oos_real_vacuum_server.cpp` 및 `test_oos_vacuum_server.cpp`에서 최근 `heap_alloc_new_pages` 시그니처 변경에 누락된 6번째 `NULL` 인자 4건을 복구하고, 항목 #1/#2/#3B/#5 검증 단위 테스트 5건 추가 및 #3B 의미 변화에 맞게 `VacuumWaitsForHeapHeaderWithoutHoldingLastPage`가 삭제된 OOS 행으로 래치 순서를 검증하도록 조정했습니다.

## Remarks

- 상세 실험 환경, 빌드 SHA-256 검증, 전항목 벤치마크 원시 데이터 및 분석은 [CBRD-28278 성능 및 검증 보고서](https://github.com/vimkim/my-cubrid-docs/blob/main/cbrd-28278/perf-report.md)에 정리했습니다.
- **Release A/B 성능 측정 요약 (중위값 기준, `Base` = `e228a2a9d0` vs `After` = 본 브랜치)**:

| 항목 / 워크로드 | 지표 | Base | After | 증감 |
|---|---|---:|---:|---:|
| #1 동시 16세션 OOS INSERT (16k행) | 소요 시간 / 초당 행 수 | `1.8533s` (`8,633.5 rows/s`) | `1.6552s` (`9,666.4 rows/s`) | **`-10.69%`** (**`+11.96%`**) |
| #1 동시 16세션 OOS INSERT (16k행) | `instructions:u` | `2,383,488,872` | `2,319,636,736` | **`-2.68%`** |
| #2a 4-OOS-col 삭제+vacuum (`vacuum` 스레드) | `vac_instructions:u` / `wall_s` | `391,104,837` / `0.6391s` | `273,785,644` / `0.5292s` | **`-30.00%`** / **`-17.20%`** |
| #2b 65KB 5-청크 삭제+vacuum (`vacuum` 스레드) | `vac_instructions:u` / `vac_cycles:u` | `357,590,693` / `308,737,523` | `351,782,898` / `294,292,023` | **`-1.62%`** / **`-4.68%`** |
| #3B Live OOS `INSID_PREV_VER` vacuum (`vacuum` 스레드) | `vac_instructions:u` / `vac_cycles:u` | `13,697,489` / `32,430,788` | `13,182,095` / `26,632,884` | **`-3.76%`** / **`-17.88%`** |
| #4 32컬럼 비-OOS `INSERT` 200k행 (`SA`) | `instructions:u` / `wall_s` | `22,292,476,288` / `10.3171s` | `22,234,424,084` / `9.1032s` | **`-0.26%`** / **`-11.77%`** |
| #4 32컬럼 비-OOS `UPDATE` 200k행 (`SA`) | `instructions:u` / `wall_s` | `19,904,257,164` / `11.2625s` | `19,845,719,012` / `9.3403s` | **`-0.29%`** / **`-17.07%`** |
| #5 30k CS copyarea/workspace flush | `wall_s` / `cycles:u` | `4.3582s` / `2,376,369,860` | `3.5571s` / `2,063,524,003` | **`-18.38%`** / **`-13.16%`** |
| #6 `cubrid loaddb -C` 200k 소형 행 | `wall_s` / `data_page_fetches` | `0.8089s` / `6,929` | `0.8029s` / `6,894` | **`-0.74%`** / **`-0.51%`** |

### Test Plan

- **Unit tests (`debug_gcc`)**: `ctest --output-on-failure --no-tests=error` — **82/82 (100%) PASS** (`FailedDeleteKeepsItsErrorWhenOosHeaderIsBusy`, `ForgedSamePageChainsAreReclaimedTailFirstAndTheRerunFinishes`, `BatchStaleStampOnTheHeldPageDeletesNothingTheStampDoesNotName`, `UpdateOverEightColumnsDemotesAndReusesStubs`, `UpdateScancacheOosPrepGateCachesAndResets` 등 신규·보강 케이스 포함)
- **TLA+ 모델 검증**: `vacuum-slot-undo` 5개 불변식 (`HomeSlotUndoFindsEmptySlot`, `ForwardSlotUndoFindsEmptySlot`, `OosChunkUndoFindsEmptySlot`, `OosReclaimDeletesOnlyItsChain`, `OosReclaimFinishesChain`) — **5/5 PASS** (`6,062 distinct states`, TLC 1.7.4)
- **CS 동시 OOS INSERT 검증 (`release_gcc`)**: `test_oos_concurrent_insert.py --sessions 8 --rows 1000 --rounds 2` — **PASS** (`failures: []`, `00bdddbcac` 기준 · 이후 `heap_oos_find_vfid_internal` 무변경)
- **포맷 검사**: 변경 파일 대상 `indent` / `astyle` 및 `git diff --check` — 이상 없음 (pre-commit codestyle 통과)
- **정적 분석 및 전체 회귀**: `cppcheck`(완료 파일 신규 0건; `object_representation_sr.c` 180s 타임아웃) · PMD CPD(신규 0건) 확인 및 CI (SQL, Medium, Shell, Isolation) 검증 예정
