# CBRD-28278 — PR #7990 후속 OOS 성능 개선 및 전항목 검증 보고서

- JIRA: [CBRD-28278](https://jira.cubrid.org/browse/CBRD-28278)
- 기준 커밋 (`base`): `e228a2a9d0` (`origin/develop`)
- 작성일: 2026-12-08

## 1. 항목별 처리 요약

| 항목 | 대상 및 요약 | 처분 | 핵심 근거 |
|---|---|---|---|
| **#1** | `heap_oos_find_vfid_internal` `READ`-first 래치 | **구현 완료** | 16세션 동시 OOS INSERT `wall_s -10.69%`, 처리량 `+11.96%`, `instructions:u -2.68%` |
| **#2** | `oos_delete_chain` 단일/동일 페이지 fast path + 헤더 통계 배치화 | **구현 완료** | 4-OOS-col 삭제+vacuum `vac_instructions:u -30.00%`, `wall_s -17.20%`; 65KB 5-청크 `vac_instructions:u -1.62%` |
| **#3A** | `has_oos` `REC_HOME` 삭제 시 전체 홈 레코드 undo 유지 | **미변경 (ADR-0008)** | 크래시 복구 sysop 원자성 필수; 1,000행 기준 WAL `3,308` append / `98` log page I/O 실측 |
| **#3B** | Live OOS 행(`VACUUM_RECORD_DELETE_INSID_PREV_VER`) 힙 헤더 VFID 조회 생략 | **구현 완료** | `vacuum` 스레드 `vac_instructions:u -3.76%`, `vac_cycles:u -17.88%` 및 보유 헤더 대기 회피 |
| **#4** | `heap_attrinfo_determine_disk_layout` 행당 컬럼 크기 벡터 제거 | **구현 완료** | 32컬럼 비-OOS 200k행 `INSERT` `instructions:u -0.26%` (`wall_s -11.77%`), `UPDATE` `-0.29%` (`wall_s -17.07%`) |
| **#5** | `OR_CLASSREP::has_oos_force_outline` + `HEAP_SCANCACHE` 캐시 | **구현 완료** | 30k CS copyarea/workspace flush `wall_s -18.38%`, `cycles:u -13.16%`, `instructions:u -0.06%` |
| **#6** | `load_server_loader::collect_class_recdes` `capacity()` -> `size()` | **구현 완료** | `loaddb -C` 200k행 `wall_s -0.74%`, `data_page_fetches -0.51%` |
| **#7** | `redistribute_partition_data` 파티션 이동 재인코딩 제거 | **보류 (`CBRD-28274`)** | 선행 티켓 `CBRD-28274` 미병합; `COALESCE PARTITION 4` 기준선(`3.164B` insns, `3.266s`) 기록 |
| **#8** | Wide table 소형 값 다수 컬럼 OOS 강등 비교 | **측정 완료 (정책 유지)** | 100x80B 50k행: `oos_trigger_threshold=16236` vs `0` INSERT insns `-43.0%`, 100-col SELECT `-51.1%` |

---

## 2. 실험 환경 및 빌드 무결성 검증

- **하드웨어 / OS**: Linux x86_64 (Intel Xeon Gold 5218R @ 2.10GHz, 80 CPUs, GCC 11.5.0)
- **Release 빌드 프리셋 (`release_gcc`)**:
  - `-O2 -ggdb3 -DNDEBUG -finline-functions`
  - `CMakeCache.txt` 내 모든 `UNIT_TEST*` 옵션 `OFF`, `compile_commands.json` 내 `CUBRID_UNIT_TEST_ENABLED` 부재 확인
- **바이너리 식별자 (SHA-256)**:
  - `base` (`e228a2a9d0`): `libcubrid.so` = `8d6f621cc0f9d7a467ebe596cf794944cfa84047331ab8bbede4367c3385fee5`, `cub_server` = `35da2c40403ea5aa11d8d31c0aa8c1b0dc670d0cb0474442f9a0c64a07ddc82f`
  - `after` (본 PR): `libcubrid.so` = `c112c526662d98de45ee7adcbc836fa535939ba52eee214142b543d4ef97db7a`
- **측정 공정성 보증**:
  - 모든 비교(`#1`, `#2`, `#3B`, `#4`, `#5`, `#6`)는 교대 라운드(`base`/`after`, `after`/`base`, ...)로 수행해 중위값(median)을 보고했습니다.
  - 서버/클라이언트 `DT_RUNPATH`가 `after` 경로를 가리키는 현상을 방지하기 위해 `LD_LIBRARY_PATH`를 각 대상 설치 디렉터리로 강제하고 `/proc/<server_pid>/maps`에서 로드된 `libcubrid.so` 경로를 매 라운드 검증했습니다.
  - CUBRID 문자열/레코드 LZ4 압축으로 인해 동일 문자 반복(`REPEAT('a', 6000)`) 데이터가 OOS로 강등되지 않고 인라인 압축되는 문제를 확인한 뒤, 비압축 랜덤 ASCII 데이터셋을 생성해 `SHOW HEAP OOS`로 `Has_oos_file=1`과 `Oos_num_recs`를 사전 검증했습니다.
  - `#2`와 `#3B`는 `cub_server` 전체 측정 시 클라이언트 `DELETE`/블록 종료용 filler 스레드 작업(`~750M` insns)이 백그라운드 vacuum 작업을 가리고 `statdump`의 `Num_data_page_fetches`가 `vacuum` 데몬/워커 스레드를 분리 반영하지 않는 점을 고려해, `perf stat`을 `vacuum` 스레드 TID에 직접 연결해 측정했습니다.

---

## 3. 전항목 A/B 벤치마크 상세 결과

### 3.1 #1 — 동시 16세션 OOS INSERT (`heap_oos_find_vfid_internal` `READ`-first 래치)
- 조건: 워밍업 1행으로 OOS 파일 생성 후 16개 `csql -C` 세션이 각 1,000행(약 7KB 비압축 `VARCHAR`, 총 `16,000`행, 최종 `Oos_num_recs = 16,001`) 동시 삽입, 5교대 라운드

| 지표 | Base 중위값 (min ~ max) | After 중위값 (min ~ max) | 증감 |
|---|---:|---:|---:|
| `wall_s` | `1.8533s` (`1.7655 ~ 1.9868`) | `1.6552s` (`1.5257 ~ 1.7553`) | **`-10.69%`** |
| `rows_per_s` | `8,633.5` (`8,053.0 ~ 9,062.4`) | `9,666.4` (`9,115.3 ~ 10,486.7`) | **`+11.96%`** |
| `instructions:u` | `2,383,488,872` (`2.353B ~ 2.393B`) | `2,319,636,736` (`2.319B ~ 2.362B`) | **`-2.68%`** |
| `cycles:u` | `2,586,107,416` (`2.225B ~ 2.623B`) | `2,620,456,102` (`2.467B ~ 2.655B`) | `+1.33%` |
| `data_page_fetches` | `140,099` (`139,901 ~ 140,222`) | `139,746` (`139,714 ~ 139,748`) | `-0.25%` |

### 3.2 #2 — OOS reclaim 동일 페이지/단일 청크 최적화 및 헤더 통계 배치화
- 조건: `vacuum_worker_count=1`, `vacuum_log_block_pages=16`, `vacuum` 스레드 TID 대상 `perf stat` (3교대 라운드), 완료 후 `SHOW HEAP OOS` `Oos_num_recs == 0` 확인
- **#2a (4개 OOS 후보 컬럼 테이블, 5,000행 삭제 = ~15,000 OOS 단일 청크 체인)**:

| 지표 | Base 중위값 (min ~ max) | After 중위값 (min ~ max) | 증감 |
|---|---:|---:|---:|
| `wall_s` | `0.6391s` (`0.5195 ~ 0.6413`) | `0.5292s` (`0.4783 ~ 0.5566`) | **`-17.20%`** |
| `vac_instructions:u` | `391,104,837` (`391.0M ~ 391.1M`) | `273,785,644` (`271.1M ~ 274.0M`) | **`-30.00%`** |
| `vac_cycles:u` | `273,761,730` (`258.7M ~ 275.2M`) | `209,406,058` (`188.5M ~ 233.9M`) | **`-23.51%`** |

- **#2b (단일 65KB 5-청크 OOS 테이블, 1,500행 삭제 = ~7,500 청크)**:

| 지표 | Base 중위값 (min ~ max) | After 중위값 (min ~ max) | 증감 |
|---|---:|---:|---:|
| `wall_s` | `0.7475s` (`0.7249 ~ 0.7808`) | `0.7394s` (`0.7303 ~ 0.8371`) | **`-1.08%`** |
| `vac_instructions:u` | `357,590,693` (`357.5M ~ 357.6M`) | `351,782,898` (`351.7M ~ 351.9M`) | **`-1.62%`** |
| `vac_cycles:u` | `308,737,523` (`306.6M ~ 320.7M`) | `294,292,023` (`262.5M ~ 322.0M`) | **`-4.68%`** |

### 3.3 #3A (WAL 측정) 및 #3B (live OOS 행 `INSID_PREV_VER` vacuum)
- **#3A (`has_oos` `REC_HOME` 삭제 undo WAL 실측 — 미변경)**:
  - 1,000개 `REC_HOME` OOS 행(약 7KB/행) 삭제 후 vacuum 완료까지 `Num_log_append_records` `3,308`건 증가(행당 약 3.31건: delete + sysop undo/postpone 포함), `Num_log_page_iowrites` `98`페이지 증가를 관측했습니다. ADR-0008에 따라 sysop 중단·재시작 복구 시 `spage_insert_for_recovery`가 원래 OOS stub을 포함한 홈 레코드를 복원해야 하므로 전체 undo 로깅은 현 설계대로 유지합니다.
- **#3B (5,000개 live OOS 행 `INSID_PREV_VER` vacuum, `CHAR(500)` 패딩으로 약 180개 힙 페이지 분산, 5교대 라운드, `vacuum` 스레드 TID)**:

| 지표 | Base 중위값 (min ~ max) | After 중위값 (min ~ max) | 증감 |
|---|---:|---:|---:|
| `wall_s` | `11.5171s` (`0.9163 ~ 11.8944`) | `11.1211s` (`0.8757 ~ 11.1978`) | **`-3.44%`** |
| `vac_instructions:u` | `13,697,489` (`13.17M ~ 14.23M`) | `13,182,095` (`11.86M ~ 13.35M`) | **`-3.76%`** |
| `vac_cycles:u` | `32,430,788` (`32.30M ~ 43.87M`) | `26,632,884` (`25.69M ~ 28.67M`) | **`-17.88%`** |

### 3.4 #4 — 32컬럼 비-OOS 테이블 `INSERT` / `UPDATE` (200,000행, `csql -S`, 5교대 라운드)
- **`INSERT ... SELECT` (200k행)**:

| 지표 | Base 중위값 (min ~ max) | After 중위값 (min ~ max) | 증감 |
|---|---:|---:|---:|
| `wall_s` | `10.3171s` (`9.2695 ~ 26.4885`) | `9.1032s` (`8.2830 ~ 14.7082`) | **`-11.77%`** |
| `instructions:u` | `22,292,476,288` (`22.289B ~ 22.315B`) | `22,234,424,084` (`22.216B ~ 22.249B`) | **`-0.26%`** (`-58.1M` / 행당 ~290 insns 절감) |
| `cycles:u` | `10,779,710,169` | `11,973,068,744` | `+11.07%` |

- **`UPDATE` (200k행)**:

| 지표 | Base 중위값 (min ~ max) | After 중위값 (min ~ max) | 증감 |
|---|---:|---:|---:|
| `wall_s` | `11.2625s` (`9.2655 ~ 21.5496`) | `9.3403s` (`9.2687 ~ 15.2834`) | **`-17.07%`** |
| `instructions:u` | `19,904,257,164` (`19.879B ~ 19.922B`) | `19,845,719,012` (`19.832B ~ 19.852B`) | **`-0.29%`** (`-58.5M` / 행당 ~293 insns 절감) |
| `cycles:u` | `10,020,711,546` | `12,394,403,802` | `+23.69%` |

### 3.5 #5 — `OR_CLASSREP::has_oos_force_outline` + `HEAP_SCANCACHE` 캐시 (`cub_server`, 5교대 라운드)
- 조건: `autocommit off` 상태에서 30,000건 `INSERT INTO t5 VALUES (...)` 실행 후 `COMMIT`으로 client copyarea/workspace flush(`xlocator_force` -> `locator_finalize_oos_record`) 경유

| 지표 | Base 중위값 (min ~ max) | After 중위값 (min ~ max) | 증감 |
|---|---:|---:|---:|
| `wall_s` | `4.3582s` (`3.1075 ~ 10.5045`) | `3.5571s` (`3.3179 ~ 10.0688`) | **`-18.38%`** |
| `instructions:u` | `1,595,023,418` (`1.589B ~ 1.625B`) | `1,594,069,168` (`1.590B ~ 1.621B`) | **`-0.06%`** |
| `cycles:u` | `2,376,369,860` (`1.938B ~ 5.202B`) | `2,063,524,003` (`1.965B ~ 5.095B`) | **`-13.16%`** |

### 3.6 #6 — `loaddb -C` 200,000 소형 행 적재 (`--periodic-commit=200000`, `cub_server`, 5교대 라운드)

| 지표 | Base 중위값 (min ~ max) | After 중위값 (min ~ max) | 증감 |
|---|---:|---:|---:|
| `wall_s` | `0.8089s` (`0.7771 ~ 0.9174`) | `0.8029s` (`0.7865 ~ 0.9093`) | **`-0.74%`** |
| `instructions:u` | `3,001,829,848` | `3,001,796,196` | `-0.00%` |
| `data_page_fetches` | `6,929` | `6,894` | **`-0.51%`** |

### 3.7 #7 — `redistribute_partition_data` 기준선 (`CBRD-28274` 보류)
- `CBRD-28274`가 `develop`에 미반영(`release/11.4` PR #8690 오픈 상태)이므로 엔진 코드를 변경하지 않고 8-해시 파티션 100,000행 테이블에 대한 `ALTER TABLE t7 COALESCE PARTITION 4` 기준선만 기록했습니다.
- 실측치(`after`, `csql -S`): `instructions:u = 3,164,053,167`, `cycles:u = 2,403,680,125`, `wall_s = 3.2660s`.
- 후속 적용안: `CBRD-28274` 반영 후 파티션 이동 루프에서 `locator_insert_force` -> `locator_finalize_oos_record` 호출이 소스 파티션 OID(`&oid_list[i]`) 기준으로 `FORCE_OUTLINE` / OOS 스텁 부재를 판정하도록 정리하면 불필요한 재인코딩을 생략할 수 있습니다.

### 3.8 #8 — Wide Table 소형 값(100 x 80B `VARCHAR(128)`, 50,000행) `oos_trigger_threshold` 비교 (`after`, `csql -S`)

| 지표 | `oos_trigger_threshold = 0` (자동 4,060B) | `oos_trigger_threshold = 16236` (최대 인라인) | 차이 (`16236` 기준) |
|---|---:|---:|---:|
| `INSERT` 50k행 `instructions:u` / `wall_s` | `44,414,068,263` / `38.28s` | `25,296,743,097` / `30.32s` | **`-43.0%`** insns / `-20.8%` |
| 1-컬럼 `SELECT` (`SUM(LENGTH(c1))`) `instructions:u` | `1,606,984,112` | `1,475,915,482` | **`-8.2%`** |
| 전체 100-컬럼 `SELECT` `instructions:u` | `11,118,418,708` | `5,433,566,996` | **`-51.1%`** |
| 힙 페이지 수 (`SHOW HEAP CAPACITY`) / 평균 레코드 길이 | `16,669` pages / `4,000`B | `50,001` pages / `8,620`B | `+200.0%` heap pages |
| OOS 레코드 수 / OOS 페이지 수 (`SHOW HEAP OOS`) | `3,850,000` recs / `50,001` pages (`817.2 MB`, `unused 370.6 MB`) | `0` recs / `0` pages (`0 MB`) | 총 공간 `1.09 GB` -> `819 MB` |

- 분석: 자동 임계치(`4,060`B)는 80B 소형 컬럼 77개를 개별 OOS 레코드(`3.85M`개)로 강등해 페이지 내부 단편화(미사용 `370.6 MB`, 총 공간 `1.09 GB`)와 `INSERT`/`100-col SELECT` CPU 명령어 수(~2배)를 증가시킵니다. wide table 워크로드에서는 기본 정책을 강제 변경하기보다 `oos_trigger_threshold` 상향 또는 `STORAGE INLINE` 힌트를 통해 OOS 강등을 억제하는 편이 유리함을 실측으로 확인했습니다.

---

## 4. 정확성 및 정적 분석 검증

- **Unit tests (`debug_gcc`)**: `ctest --output-on-failure --no-tests=error` — **82/82 (100%) PASS** (`545.85s`)
  - 신규 테스트: `FindVfidWithCreateDoesNotBlockOnReadLatchedHeaderWhenOosExists`, `BatchIntentReclaimsSamePageSingleChunkAndMixedChains`, `BatchIntentFailStopsAtExactChunkAndRerunFinishes`, `UpdateOverEightColumnsDemotesAndReusesStubs`, `UpdateScancacheOosPrepGateCachesAndResets`, `LiveOosRowInsidVacuumDoesNotWaitForHeldHeapHeader`
  - 조정 테스트: `VacuumWaitsForHeapHeaderWithoutHoldingLastPage` (`heap_delete_mvcc` + 앵커 행 기반으로 #3B 이후 실제 OOS VFID 조회 경로인 `VACUUM_RECORD_REMOVE`를 타도록 수정)
- **TLA+ 모델 검증 (`vacuum-slot-undo`, TLC 1.7.4)**: 5개 불변식 전부 **PASS** (`6,062 distinct states`)
- **동시 CS OOS INSERT (`release_gcc`)**: `test_oos_concurrent_insert.py --sessions 8 --rows 1000 --rounds 2` — **PASS** (`failures: []`)
- **포맷 검사**: `indent` / `astyle` 및 `git diff --check` 및 pre-commit `codestyle` 통과
- **정적 분석 (`e228a2a9d0..00bdddbcac`)**: `cppcheck` 신규 지적 **0건**, PMD CPD 중복 코드 **0건** (`clang-tidy` `bugprone-*` 신규 0건 / 컴파일 DB 환경상 일부 파일 incomplete)
- **미실행 항목**: `cubrid-jdbc` 서브모듈 미초기화 환경으로 로컬 JDBC 기반 SQL 테스트 스위트 실행은 생략했으며, `test_oos_sql_*` 단위 테스트 및 `csql`/`loaddb` 종단간 테스트로 대체하고 전체 회귀는 PR CI(`/run all`)에서 수행합니다.
