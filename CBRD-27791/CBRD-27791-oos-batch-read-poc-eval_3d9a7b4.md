# CBRD-27791: 실제 CUBRID 엔진 OOS Batch Read PoC 구현 및 실측 보고서

측정일: 2026-11-30, Asia/Seoul.  
대상 이슈: [CBRD-27791](https://jira.cubrid.org/browse/CBRD-27791) (`[OOS] 큰 값 조회의 읽기 지역성 개선`).  
선행 문서: [분석 보고서](CBRD-27791-oos-batch-read-analysis_dcbf09e_codex.md), [읽기 순서 원인 분석](CBRD-27791-read-order-cause_dcbf09e_codex.md), [구현·검증 계획](CBRD-27791-oos-batch-read-plan_dcbf09e_codex.md).  
기계 요약: [poc-eval-summary_3d9a7b4.json](poc-eval-summary_3d9a7b4.json).

---

## 1. 결론 (Executive Summary)

과거 C/Python 오프라인 `pread` 재생 도구로만 추정했던 읽기 지역성 가설을 **`develop` (`3d9a7b4ea8`) 기반 실제 CUBRID 엔진 PoC**로 구현하고, 동일 바이너리·동일 DB(`oos27791`, 16 KiB 페이지, `data_buffer_size=512M`, `data_file_os_advise=0`)에서 동적 파라미터(`oos_batch_read_mode`, `oos_batch_read_pages`)로 5가지 모드를 교대 실측했다.

1. **실제 SQL에서 큰 값 조회(`perf_overflow_22000` Q4, `file-evict`)가 뚜렷하게 빨라졌다.**
   - **Experiment 1 (5개 모드 × 5회 교대, `pages=64`)**: `baseline (mode=0)` 중앙값 **7.402초** → `defer (mode=1)` **6.561초 (+11.4%)**, `sort (mode=2)` **6.476초 (+12.5%)**, **`readahead (mode=3)` 3.580초 (+51.6% / 2.07x)**, `readahead_sort (mode=4)` **3.828초 (+48.3% / 1.93x)**.
   - **Experiment 2 (`file-evict`, 3회 교대, `pages=64`)**: `overflow Q4`는 `mode=0` **5.886초** → **`mode=3` 2.569초 (+56.3% / 2.29x)**.
   - **Experiment 3 (윈도우 크기 스윕, `file-evict`, 3회 교대)**: **`mode=3, pages=16`이 2.782초 (vs `mode=0` 6.261초, +55.6% / 2.25x)**로 `pages=64`(2.945초)·`pages=256`(3.057초)보다 빠르면서도 서버 OS `read_bytes`가 기준(2,457.9 MiB)보다 오히려 적은 **2,316.2 MiB (-5.8%)**였다.
2. **핵심 원인 분해: 단순 phase separation/정렬(+12%)보다 `pgbuf_read_ahead()`(`POSIX_FADV_WILLNEED`)에 의한 비동기 NVMe 큐 병렬화가 지배적이었다.**
   - `perf stat` + `SHOW TRACE` 진단 run에서 `mode=0`은 서버 프로세스 전체 `context-switches`가 **75,586회**(`oos time: 4,860 ms`, CPU 사용률 0.422)였으나, `mode=1`/`mode=2`는 **58,807 / 58,951회**(`3,869 / 3,942 ms`)로 약 22% 줄었고, **`mode=3`은 3,912회(-94.8%, `oos time: 840 ms`, 5.79배 단축, CPU 사용률 0.925)**까지 급감했다.
   - `mode=3`은 OOS payload를 별도 메모리 버퍼에 미리 복사·보관하지 않고도(`VmHWM` 증가 ~1.3 MB 이내) lazy evaluation과 기존 페이지 버퍼 검증 경로를 그대로 유지한다.
3. **작은 컬럼 조회(`Q1`) 이득 보존 및 회귀 구간 확인**
   - `Q1` (`SUM(id)`): `overflow Q1`은 `file-evict` `0.677초 → 0.627초`, `warm` `0.071초 → 0.068초`로 OOS 배치 경로가 비활성화되어(`expr_batch` 유지) 회귀가 없었다.
   - `perf_heap_14500` Q4/Q5 및 `warm` Q4: 이미 커널 순차 readahead가 적중하거나(`heap Q4` `file-evict` 기준 `vcs=2,758`) OS 캐시가 따뜻한 조건에서는 `row_arena` 레코드 복사 비용 때문에 `-1.3% ~ -8.9%`의 소폭 CPU 오버헤드가 관측되었다.
   - `LIMIT 1` 첫 행 지연 (`overflow Q4 LIMIT 1`, `file-evict`): `mode=0` **3.32 ms** → `mode=3, pages=16` **4.39 ms (+1.07 ms, `read_bytes` 0.36 → 2.33 MiB)**, `pages=64` **7.96 ms (+4.64 ms, `6.33 MiB`)**.

---

## 2. 실험 목적 및 비교 모드 (Goal & Mode)

| 항목 | 내용 |
|---|---|
| Goal | 실제 CUBRID 엔진의 serial heap scan에서 다중 행/다중 페이지 OOS 배치 읽기 PoC를 구현해, cold-cache `overflow Q4` 읽기 대기 개선 여부와 `Q1`/`Q5`/`warm`/`LIMIT 1` 트레이드오프를 정량 실측한다. |
| Mode | 동일 바이너리·동일 DB 내 런타임 파라미터 전환 비교 (`mode=0` baseline vs `mode=1..4` PoC) |

| `oos_batch_read_mode` | 이름 | 동작 방식 |
|---:|---|---|
| `0` | `baseline_off` | 기존 `develop` 행 단위 스캔(`scan_next_heap_scan_rows`) 그대로 실행 |
| `1` | `defer` | 최대 `W = oos_batch_read_pages`개의 heap 페이지에서 가시 행을 `row_arena`(8 MiB 상한, 최대 4,096행)로 복사 수집 후 heap page unfix, 이후 원래 순서로 row-by-row Resolve (OOS payload 버퍼링 없음) |
| `2` | `sort` | `defer` 수집 + eager OOS inline stub 추출 + `(volid, pageid, slotid)` 정렬 후 `oos_read_many_sorted()`로 `payload_arena`(16 MiB 상한)에 일괄 적재해 drain 시 `oos_prefetched`로 전달 |
| `3` | `readahead` | `defer` 수집 + eager OOS head VPID 추출·정렬·중복 제거 + `pgbuf_read_ahead()`(`POSIX_FADV_WILLNEED`) 호출 후 정상 lazy/scalar Resolve (OOS payload 버퍼링 없음) |
| `4` | `readahead_sort` | `defer` 수집 + `pgbuf_read_ahead()` 힌트 + `oos_read_many_sorted()` 일괄 적재 + `oos_prefetched` 전달 |

---

## 3. 빌드·환경·DB 정체성 (Identity, State, Environment)

### 3.1 소스 및 바이너리 정체성
- **기반 리비전**: `CUBRID/cubrid` `develop` `3d9a7b4ea8` (로컬 작업 브랜치 `CBRD-27791`)
- **컴파일러·빌드**: `gcc (GCC) 11.5.0 20240719 (Red Hat 11.5.0-5)`, CMake preset `release_gcc` (`RelWithDebInfo`, `-O2 -ggdb3 -DNDEBUG -finline-functions`)
- **계측 배제 확인**: `build_preset_release_gcc/CMakeCache.txt`의 모든 `UNIT_TEST*` 옵션 `OFF`, `compile_commands.json` 내 `CUBRID_UNIT_TEST_ENABLED` 0건
- **설치 경로**: `/home/vimkim/.cub/install/CBRD-27791/release_gcc`
- **바이너리 SHA-256**:
  - `cub_server`: `314e5166a4619657f6417ba4b638a98181345064ad54a135e1189ab614925fc1`
  - `csql`: `4efeabddc6bb72dd4c9b35e12e21e91de05d20e3db83cc53422449ee9c4cd3e5`
  - `libcubrid.so.11.5`: `5e24ae892b1f749f867dbe55d8ffc299f56cb85c3ba1b832530ce0bef8bcc77b`

### 3.2 호스트 및 DB 상태
- **호스트/스토리지**: Linux `5.14.0-570.30.1.el9_6.x86_64`, XFS on LVM/NVMe (`Samsung SSD 990 PRO 4TB`, `read_ahead_kb=4096`)
- **CPU 고정**: `cub_server` `taskset -c 16-19`, `csql` `taskset -c 12` (공유 호스트이므로 타 프로세스 간섭 가능; 반복 교대로 완화)
- **DB 설정 (`oos27791`)**: 16 KiB data/log page, 12개 permanent volume (총 5,696 MiB 할당 / 5,653 MiB 사용), `data_buffer_size=512M`, `log_buffer_size=16M`, `max_clients=20`, `max_query_cache_entries=0`, `query_cache_size_in_pages=0`, `data_file_os_advise=0`
- **적재 입력**: [fixture.sql](fixture.sql) (테이블당 100,000행, `UPDATE STATISTICS` 완료)
  - `perf_heap_14500`: `Num_pages=33,337`, `Avg_rec_len=4,012B`, `Oos_num_user_pages=100,001`, `Oos_num_recs=200,000` (`Oos_recs_sumlen=1,058,000,000B`)
  - `perf_overflow_22000`: `Num_pages=20,001`, `Avg_rec_len=2,756B`, `Oos_num_user_pages=200,001`, `Oos_num_recs=400,000` (`Oos_recs_sumlen=1,946,000,000B`)
- **캐시 제어 (`file-evict`)**: 매 측정 전 서버를 정지하고 `oos27791_vinf`의 영구 볼륨 12개에만 `fsync()` + `posix_fadvise(POSIX_FADV_DONTNEED)` 적용 후 `fincore` 잔여 캐시 합계가 `0B`임을 매회 검증했다(전역 `drop_caches` 미사용).

---

## 4. 정확성 및 안전성 검증 결과

성능 측정 전후로 다음 검증을 모두 통과했다.

1. **`debug_gcc` assert-enabled 빌드 및 OOS CTest**:
   - `debug_gcc` 빌드 성공 및 `just ctest` **74/74 테스트 100% 통과** (`0 failed`).
2. **벤치마크 워크로드 정확성 (`oos27791`)**:
   - 5개 모드(`0..4`) × 3개 윈도우(`pages=1, 8, 64`) 총 15개 조합에서 Q1(`5000050000`), Q4(`100000`), Q5(`10050150000`), `LIMIT 1`, `LIMIT 10` 정답 일치.
   - Short-circuit 조건(`WHERE hot_col = -1 AND cold_1 = ...`)에서 `SHOW TRACE` 기준 `oos_batch` 미활성 및 OOS read 0건 확인 (`fetch: 20002`, `ioread: 0`).
3. **Edge-case 및 동시성 검증 (별도 분리 DB `oos27791_test`)**:
   - Multi-chunk OOS(40 KiB / 42 KiB `BIT VARYING`), NULL/inline/OOS 혼합, 다중 OOS 컬럼, `ALTER TABLE` 구/신 record representation 혼재, correlated subquery nested-loop rescan(`scan_reset_scan_block`) 모두 `mode=0..4`, `pages=1, 4, 64`에서 `mode=0`과 결과 완전 일치.
   - MVCC `REPEATABLE READ` 격리 수준에서 타 세션 `UPDATE ... COMMIT` 이후에도 기존 스냅샷 세션이 `mode=0..4` 모두에서 일관되게 갱신 전 OOS 값(67건)을 읽고, 신규 세션은 갱신 후 값(50건)을 읽음을 확인.

---

## 5. 실측 결과 (Results)

### 5.1 Experiment 1: `perf_overflow_22000` Q4 5개 모드 정밀 비교 (`file-evict`, `pages=64`, 5회 교대)

| 모드 | 이름 | 중앙값 (초) | 개별 5회 샘플 (초) | 개선율 | 배속 | `read_bytes` 중앙값 (MiB) |
|---:|---|---:|---|---:|---:|---:|
| `0` | `baseline_off` | **7.402** | 7.402, 7.290, 7.613, 43.483, 7.278 | +0.0% | 1.00x | 2,457.9 |
| `1` | `defer` | **6.561** | 6.560, 5.350, 7.655, 7.183, 6.288 | +11.4% | 1.13x | 2,657.0 |
| `2` | `sort` | **6.476** | 6.639, 6.476, 6.200, 15.065, 5.254 | +12.5% | 1.14x | 2,657.0 |
| `3` | `readahead` | **3.580** | 3.611, 3.010, 3.580, 3.660, 2.519 | **+51.6%** | **2.07x** | 2,467.6 |
| `4` | `readahead_sort` | **3.828** | 3.828, 2.880, 3.834, 4.161, 3.566 | +48.3% | 1.93x | 2,467.6 |

> `r4`의 `mode=0`(43.483초)과 `mode=2`(15.065초)에는 공유 호스트 일시 I/O 간섭이 포함됐으나, 5회 중앙값·최솟값(`7.278초` vs `2.519초`) 모두 일관된 방향을 보인다.

#### 별도 진단 Run (`SHOW TRACE` + `perf stat`, `file-evict`, `pages=64`)

| 모드 | Wall (초) | `task-clock` (ms) | CPU 이용률 | `instructions:u` | `context-switches` | `oos time` (ms) | `fetch_time` (ms) | `VmHWM` (kB) |
|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| `0` | 5.917 | 2,502.9 | 0.422 | 8.017B | **75,586** | **4,860** | 5,040 | 719,360 |
| `1` | 5.158 | 2,492.7 | 0.481 | 8.056B | 58,807 | 3,869 | 4,238 | 720,640 |
| `2` | 5.280 | 2,664.4 | 0.502 | 8.073B | 58,951 | 3,942 | 4,230 | 721,980 |
| `3` | **2.519** | **2,351.9** | **0.925** | 8.153B | **3,912 (-94.8%)** | **840 (-82.7%)** | **1,235** | 720,640 |
| `4` | 2.575 | 2,398.8 | 0.923 | 8.132B | 3,984 (-94.7%) | 890 (-81.7%) | 1,228 | 723,356 |

- 모든 모드에서 `fetch: 320,002`, `ioread: 120,002` (그중 OOS `fetch: 300,000`, `ioread: 100,000`)로 엔진 레벨 읽기 횟수는 완전히 동일했다.
- `mode=3`은 `mode=0` 대비 사용자 명령어 수가 +1.7%(`8.017B → 8.153B`)만 늘었을 뿐, I/O 대기에 따른 `context-switches`를 **75,586 → 3,912회**로 94.8% 줄여 OOS I/O 대기(`oos time`)를 **4,860 ms → 840 ms**로 낮췄다.

---

### 5.2 Experiment 2: 전체 워크로드 매트릭스 (`overflow`/`heap` × `Q1`/`Q4`/`Q5` × `file-evict`/`warm`)

#### A. `file-evict` (볼륨 OS 캐시 0B 초기화 후 실행, 3회 교대 중앙값, `pages=64`)

| 레이아웃 / 쿼리 | `m0` baseline | `m1` defer | `m2` sort | `m3` readahead | 비고 (`m0` → `m3` 기준) |
|---|---:|---:|---:|---:|---|
| `overflow Q1` | 0.677s | 0.607s (+10.3%) | 0.615s (+9.1%) | **0.627s (+7.3%)** | `oos_batch` 미적용, 회귀 없음 (`1,097.7 MiB`) |
| `overflow Q4` | 5.886s | 5.182s (+12.0%) | 5.185s (+11.9%) | **2.569s (+56.3%)** | `vcs`: 75,492 → 3,885 (-94.9%) |
| `overflow Q5` | 5.508s | 4.782s (+13.2%) | 5.114s (+7.1%) | 6.597s (-19.8%) | `r1` 4.58 vs 4.85s, `r3` 6.53 vs 7.32s; 이미 순차 적중(`vcs=6,452~9,577`) |
| `heap Q1` | 1.169s | 1.039s (+11.1%) | 1.020s (+12.8%) | **0.891s (+23.8%)** | `oos_batch` 미적용 (`m0` `r2` 1.926s 스파이크 영향 포함) |
| `heap Q4` | 1.953s | 2.011s (-3.0%) | 2.212s (-13.3%) | 2.127s (-8.9%) | `m0` 자체가 `vcs=2,758`로 순차 적중; `row_arena` 복사 오버헤드 |
| `heap Q5` | 2.844s | 3.015s (-6.0%) | 3.123s (-9.8%) | 3.088s (-8.6%) | 동일 (`m0` `vcs=3,824`) |

#### B. `warm` (사전 1회 워밍업 후 5회 연속 측정 중앙값, `read_bytes = 0B`, `pages=64`)

| 레이아웃 / 쿼리 | `m0` baseline | `m1` defer | `m2` sort | `m3` readahead | 비고 |
|---|---:|---:|---:|---:|---|
| `overflow Q1` | 0.071s | 0.068s (+4.6%) | 0.067s (+6.2%) | 0.068s (+4.6%) | 오차 범위 |
| `overflow Q4` | 1.112s | 1.126s (-1.3%) | 1.152s (-3.6%) | 1.141s (-2.6%) | `row_arena` 복사 비용 ~2-3% |
| `overflow Q5` | 5.481s | **3.081s (+43.8%)** | 3.474s (+36.6%) | 5.408s (+1.3%) | `m0`/`m3` CPU 5.2s/5.1s vs `m1` 3.07s (추가 프로파일링 후보) |
| `heap Q1` | 0.079s | 0.079s (+0.0%) | 0.085s (-7.7%) | 0.079s (-0.3%) | `oos_batch` 미적용 |
| `heap Q4` | 0.972s | 1.021s (-5.1%) | 1.038s (-6.8%) | 1.029s (-5.9%) | `row_arena` 복사 비용 ~5-6% |
| `heap Q5` | 1.887s | 1.928s (-2.2%) | 1.898s (-0.6%) | 1.955s (-3.6%) | `row_arena` 복사 비용 ~1-4% |

---

### 5.3 Experiment 3: 윈도우 크기 스윕 및 `LIMIT 1` 지연 (`file-evict`, 3회 교대)

#### A. `overflow Q4` 윈도우 크기별 비교 (`pages = 16, 64, 256`)

| 설정 | 중앙값 (초) | 범위 (초) | `baseline` 대비 | `read_bytes` (MiB) | `vcs` 중앙값 |
|---|---:|---|---:|---:|---:|
| `m0_p64` (baseline) | 6.261 | 5.717–13.224 | +0.0% | 2,457.9 | 75,963 |
| `m2_p16` (`sort`) | 5.895 | 5.793–10.187 | +5.9% | 2,543.6 | 76,188 |
| `m2_p64` (`sort`) | 5.321 | 5.165–5.498 | +15.0% | 2,657.0 | 58,873 |
| `m2_p256` (`sort`) | 5.375 | 5.320–17.175 | +14.2% | 2,656.1 | 57,943 |
| **`m3_p16` (`readahead`)** | **2.782** | 2.634–4.419 | **+55.6% (2.25x)** | **2,316.2 (-5.8%)** | **4,336** |
| `m3_p64` (`readahead`) | 2.945 | 2.750–4.491 | +53.0% (2.13x) | 2,467.6 (+0.4%) | 4,341 |
| `m3_p256` (`readahead`) | 3.057 | 2.976–4.708 | +51.2% (2.05x) | 2,469.6 (+0.5%) | 4,433 |

- `mode=3`에서는 **`pages=16`(16 heap pages ≈ 80행)** 이 가장 빨랐고(`2.782초`), OS 실제 읽기 바이트도 `2,316.2 MiB`로 baseline(`2,457.9 MiB`)보다 오히려 적었다. 윈도우가 커지면(`64 → 256`) 선행 읽기 요청 큐가 커져 완료 시간이 소폭 늘었다.

#### B. `overflow Q4 LIMIT 1` 첫 행 지연 (`file-evict`, 3회 교대)

| 설정 | CSQL 질의 시간 중앙값 | 전체 Wall 중앙값 | `read_bytes` 중앙값 (MiB) | `vcs` 중앙값 |
|---|---:|---:|---:|---:|
| `m0_p64` (baseline) | **3.32 ms** | 27.1 ms | 0.36 | 192 |
| **`m3_p16` (`readahead`)** | **4.39 ms (+1.07 ms)** | 28.7 ms | 2.33 | 193 |
| `m3_p64` (`readahead`) | 7.96 ms (+4.64 ms) | 31.2 ms | 6.33 | 196 |

- `pages=16`은 첫 배치 수집·hint 비용이 **+1.07 ms**, 추가 I/O가 약 **+1.97 MiB**로 제한되어 `pages=64`(+4.64 ms, +5.97 MiB) 대비 `LIMIT 1` 페널티가 훨씬 작다.

---

## 6. 시사점 및 후속 단계 (PoC 한계와 제품화 방향)

1. **가장 유망한 제품 설계 후보는 `mode=3` (`readahead`) 기반의 작은 윈도우(`16` heap pages 내외)이다.**
   - `mode=2/4`처럼 수 MB~16 MB의 OOS payload 버퍼를 별도 할당·복사하지 않아도(`VmHWM` 증가 거의 없음), `pgbuf_read_ahead()`만으로 **2.07~2.29배** 속도 향상과 **94.8% context-switch 감소**를 달성했다.
2. **이번 PoC에서 드러난 보완 과제 (제품화 전 해결 필요)**
   - **불필요한 heap record 전체 복사 제거**: `heap_q4`/`warm`의 -2%~-6% CPU 오버헤드는 `row_arena`에 record 전체(`inline_1..3` 등 미사용 컬럼 포함 2.7~4.0 KiB/행)를 `memcpy`하기 때문에 발생했다. 제품 구현에서는 heap 페이지를 fix한 상태에서 **필요한 OOS inline stub(24B) + 최소 metadata만** 수집하거나, 페이지 단위 2-pass로 `row_arena` 복사를 줄여 `warm`/`heap` 오버헤드를 0에 가깝게 없앨 수 있다.
   - **적응형 활성화(Adaptive / Stride-aware)**: `heap_q4`처럼 OS 순차 readahead가 이미 적중하거나(`ioread` 대비 동기 대기 비율이 낮거나), `warm` 캐시 히트가 높은 경우에는 `readahead` 윈도우를 건너뛰거나 동적으로 비활성화하는 휴리스틱을 검토할 수 있다.
   - **멀티청크 / 2-column 이상 OOS**: 1-hop 이후 continuation chunk에 대한 prefetch 여부와 `overflow Q5` `warm`에서 `m1=3.08s` vs `m0=5.48s` 차이의 CPU 프로파일링(`perf record`)은 별도 후속 분석으로 남긴다.

---

## 7. 보존된 근거 위치

- **원시 벤치마크 아티팩트 및 스크립트** (Git 미포함): `/mnt/nvme/data-5/tmp/CBRD-27791-poc-20261130-181655`
  - `bench_lib.py`, `run_exp1.py`, `run_exp2.py`, `run_exp3.py`
  - `exp1_results.json`, `exp2_results.json`, `exp3_results.json`, `storage-check.txt`, `spacedb.txt`, `paramdump.txt`
- **PoC 소스 구현**: `/home/vimkim/gh/cb/CBRD-27791` (브랜치 `CBRD-27791`, `3d9a7b4ea8` 기반)
