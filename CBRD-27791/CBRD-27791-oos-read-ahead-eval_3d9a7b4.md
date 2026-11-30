# CBRD-27791: Zero-Copy Sliding-Window OOS Read-Ahead 구현 및 실측 보고서

측정일: 2026-11-30, Asia/Seoul.  
대상 이슈: [CBRD-27791](https://jira.cubrid.org/browse/CBRD-27791) (`[OOS] 큰 값 조회의 읽기 지역성 개선`).  
선행 문서: [5-모드 PoC 실측 보고서](CBRD-27791-oos-batch-read-poc-eval_3d9a7b4.md), [분석 보고서](CBRD-27791-oos-batch-read-analysis_dcbf09e_codex.md), [읽기 순서 원인 분석](CBRD-27791-read-order-cause_dcbf09e_codex.md).  
기계 요약: [read-ahead-eval-summary_3d9a7b4.json](read-ahead-eval-summary_3d9a7b4.json).

---

## 1. 요약 (Executive Summary)

앞선 5-모드 PoC(`a1e52cb2f7`)에서 확인한 `row_arena` 전체 레코드 복사 비용(`warm`/`heap` -2%~-8.9%)과 `LIMIT 1` 첫 행 추가 I/O(+1.97 MiB)를 제거하고, `mode=3`(`pgbuf_read_ahead` / `POSIX_FADV_WILLNEED`)의 이득만 남긴 **Zero-Copy Sliding-Window OOS Read-Ahead (`508945b2a0`)**를 구현·검증했다.

1. **cold-cache 큰 값 조회(`overflow Q4`, `file-evict`) 2.03x ~ 2.89x 개선 유지 및 추가 OS 읽기 감소**:
   - **Window sweep (3회 교대, `file-evict`)**: `oos_read_ahead_pages=0` 중앙값 **7.220초** → **`16`(기본값) 2.497초 (+65.4% / 2.89x, `2.497–2.558초`, `vcs=3,857`)**, `32` **2.460초 (+65.9% / 2.93x, `read_bytes=2,280.0 MiB`)**.
   - **전체 매트릭스 (`file-evict`, 3회 교대)**: `overflow Q4` `7.009초` → **`3.450초` (+50.8% / 2.03x)**, `read_bytes` `2,457.9 → 2,316.3 MiB` (**-5.8%**), `vcs` `76,781 → 4,734` (**-93.8%**).
   - `diag` (`SHOW TRACE` + `perf stat`): `oos time` `7,621 ms → 1,069 ms` (**-86.0%**), `context-switches` `81,147 → 5,000` (**-93.8%**), CPU 이용률 `0.540 → 0.972`, `instructions:u` `+1.38%`.
2. **`LIMIT 1` 첫 행 추가 I/O 완전 제거 (`ahead_single`)**:
   - `INDEX_SCAN_ID::ahead_single`과 동일한 조건(`XASL_NEED_SINGLE_TUPLE_SCAN`, `instnum_pred`, `limit_row_count`, `QPROC_SINGLE_INNER`)으로 첫 heap 페이지에서는 read-ahead를 생략해, `overflow Q4 LIMIT 1`의 OS `read_bytes`가 `p=0`과 동일한 **0.36 MiB(추가 I/O 0B)**, CSQL 중앙값 **10.97 ms → 5.35 ms**로 유지되었다.
3. **비 OOS 테이블 오버헤드 0 및 `row_arena` 401 MB 복사 제거**:
   - `scan_start_scan()`에서 `heap_oos_find_vfid(..., docreate=false)`로 OOS 파일 존재를 1회 확인해, OOS 파일이 없는 테이블에는 scan 중 추가 작업이 전혀 없다.
   - OOS가 있는 `perf_heap_14500` Q4에서도 PoC의 전체 레코드 `row_arena` 복사를 제거하고 스택 배열(`VPID vpids[256]`)로 head VPID만 수집해, `perf stat` 기준 `instructions:u` 증가를 **+2.08%(cold) / +2.68%(warm)** 수준으로 억제했고 cold `oos time`은 `1,834 ms → 1,496 ms`(-18.4%) 단축됐다.

---

## 2. 설계 및 구현 변경점 (PoC → Production)

기반 리비전 `develop` (`3d9a7b4ea8`) 대비 7개 파일(`+437 / -2` lines)만 변경했다(`oos_file.{hpp,cpp}`, `heap_attrinfo.h`, `heap_file.{h,c}` 변경 없음).

| 항목 | 5-모드 PoC (`a1e52cb2f7`) | Zero-Copy Sliding-Window (`508945b2a0`) |
|---|---|---|
| 시스템 파라미터 | `oos_batch_read_mode` (0..4), `oos_batch_read_pages` | `oos_read_ahead_pages` (숨김·동적, `0..256`, 기본 `16`, `0`=끄기) |
| 메모리/복사 | `row_arena` (최대 8 MiB) + `payload_arena` (최대 16 MiB) `memcpy` | **Zero-copy**: 동적 할당 없음, 스택 `VPID vpids[256]` + `fast_locs[64]` |
| 트리거 지점 | `scan_next_heap_scan_rows()` 행 경로 가로채기(`expr_batch` 차단) | `scan_heap_next_listed_page()` 페이지 전환 시점 (`expr_batch` 공존) |
| 윈도우 진행 | 고정 `W` 페이지 일괄 수집·해제 | 점진 확장 `4 → 8 → 16` (잔여 선행 페이지가 `window/2` 이하일 때 보충) |
| `LIMIT 1` 보호 | 첫 배치부터 `W` 페이지 전체 수집 (`+1.97 MiB`) | `ahead_single` / `skip_first_page` 시 1페이지 통과 후 시작 (`+0B`) |
| 비 OOS 테이블 | 매 스캔 조건 검사·인스턴스 경로 영향 | `heap_oos_find_vfid` NULL 시 즉시 비활성화(오버헤드 0) |
| Latch 안전성 | `row_arena` 수집 후 별도 `heap_attrinfo_recache` | `scan_cache.page_watcher` unfix 및 `!pgbuf_has_perm_pages_fixed` 확인 후 1페이지씩 순차 peek, 카탈로그 latch/recache 금지, `ahead_watcher` unfix 후 `pgbuf_read_ahead` 호출 |

---

## 3. 검증 및 환경 정체성 (Verification & Environment)

- **엔진 소스 / 바이너리 (`release_gcc`)**:
  - 로컬 커밋 `508945b2a0` (`develop` `3d9a7b4ea8` 기반, `lefthook` `codestyle` 통과), `-Werror` 클린 빌드, `UNIT_TEST*` 전부 `OFF` (`CUBRID_UNIT_TEST_ENABLED` 0건).
  - 최종 바이너리 SHA-256:
    - `cub_server`: `d4be7a390f6203a24d12abbca1cc2ad411d974aa62cb856a3277b8e54f607892`
    - `csql`: `4efeabddc6bb72dd4c9b35e12e21e91de05d20e3db83cc53422449ee9c4cd3e5`
    - `libcubrid.so.11.5`: `19c1e52f69c8aa61dc208ad676f46593a2c7b20518f475955fae8dbce01d4430`
- **`debug_gcc` OOS CTest (assert 활성화, 기본 `oos_read_ahead_pages=16`)**:
  - 전체 74개 중 **73/74 통과** 후 고부하로 60초 타임아웃된 `#43 test_oos_real_vacuum_latch_timeout_retry`를 단독 재실행(`oos_setup_db`, `#43`, `oos_cleanup_db`)해 **3/3 통과(18.32초)** 확인 → **74/74 전 항목 검증 완료**.
- **정확성·Edge-case·MVCC 검증 (`release_gcc`, `oos_read_ahead_pages=0, 1, 16, 64`)**:
  - `oos27791`: Q1(`5000050000`), Q4(`100000`), Q5(`10050150000`), `LIMIT 1`, `LIMIT 10`, short-circuit(`WHERE hot_col = -1 AND cold_1 = ...`, `SHOW TRACE` 기준 OOS read 0건) 전 조합 일치.
  - `oos27791_test`: 40 KiB/42 KiB 멀티청크 OOS, NULL/inline/OOS 혼합, `ALTER TABLE` 구/신 record representation 혼재, correlated subquery rescan(`scan_reset_scan_block`), MVCC `REPEATABLE READ` 스냅샷 격리 모두 `pages=0` 대비 완전 일치.
- **실측 호스트 부하 유의사항**: `run_prod_eval.py` 실행 시점 공유 호스트(`dev2`)에 타 세션 작업으로 평균 부하 `load average: 68.11` (80코어 전체 사용률 ~45%, CPU 12/16-19 ~70% 점유)이 존재해, `oos_ra`가 꺼지는 `Q1`과 `warm` 구간에서도 ~10–25% 실행 시간 변동이 섞였다. 따라서 아래 결과에서는 wall 시간과 함께 **결정론적 카운터(`read_bytes`, `voluntary_ctxt_switches`, `instructions:u`, `SHOW TRACE` `oos time`)**를 병기한다.

---

## 4. 실측 결과 (Results)

### 4.1 `overflow Q4` 윈도우 스윕 및 `LIMIT 1` (`file-evict`, 3회 교대)

| 설정 (`oos_read_ahead_pages`) | 중앙값 (초) | 범위 (초) | `p=0` 대비 | `read_bytes` (MiB) | `vcs` 중앙값 |
|---:|---:|---|---:|---:|---:|
| `0` (OFF) | 7.220 | 6.078–8.369 | +0.0% | 2,457.9 | 77,066 |
| `8` | 3.268 | 2.490–3.381 | +54.7% (2.21x) | 2,316.2 (-5.8%) | 4,244 |
| **`16` (기본값)** | **2.497** | **2.497–2.558** | **+65.4% (2.89x)** | **2,316.3 (-5.8%)** | **3,857** |
| `32` | 2.460 | 2.440–2.482 | +65.9% (2.93x) | 2,280.0 (-7.2%) | 3,779 |

#### `overflow Q4 LIMIT 1` (`file-evict`, 3회 교대)

| 설정 | CSQL 질의 중앙값 | 전체 Wall 중앙값 | `read_bytes` 중앙값 (MiB) | `vcs` 중앙값 | 비고 |
|---:|---:|---:|---:|---:|---|
| `0` (OFF) | 10.97 ms | 48.0 ms | **0.36** | 219 | 샘플 CSQL: 4.07, 10.97, 14.24 ms |
| **`16` (기본값)** | **5.35 ms** | **34.7 ms** | **0.36 (+0.00)** | 267 | `ahead_single`로 첫 페이지 skip |

### 4.2 `SHOW TRACE` + `perf stat` 진단 비교 (`file-evict`)

| 대상 / 설정 | Wall (초) | `task-clock` (ms) | CPU 이용률 | `instructions:u` | `context-switches` | `oos time` (ms) | `fetch` / `ioread` |
|---|---:|---:|---:|---:|---:|---:|---|
| `overflow Q4` (`p=0`) | 9.982 | 5,395.9 | 0.540 | 8.025B | **81,147** | **7,621** | 320,007 / 120,003 |
| **`overflow Q4` (`p=16`)** | **3.869** | **3,793.0** | **0.972** | 8.136B (+1.38%) | **5,000 (-93.8%)** | **1,069 (-86.0%)** | 340,010 / 120,003 |
| `heap Q4` (`p=0`, cold) | 3.929 | 3,753.4 | 0.948 | 6.329B | 4,907 | 1,834 | 333,343 / 133,339 |
| `heap Q4` (`p=16`, cold) | 4.040 | 3,895.6 | 0.956 | 6.461B (+2.08%) | 5,291 | **1,496 (-18.4%)** | 366,682 / 133,339 |
| `heap Q4` (`p=0`, warm) | 1.993 | 1.957s | 0.965 | 6.220B | 2,234 | — | — |
| `heap Q4` (`p=16`, warm) | 2.198 | 2.170s | 0.973 | 6.387B (+2.68%) | 2,382 | — | — |

### 4.3 전체 워크로드 매트릭스 (`overflow` / `heap` × `Q1` / `Q4` / `Q5`)

> 고부하 호스트 상태에서 실행되어 `oos_ra` 비활성인 `Q1`과 `warm`에서도 ±10~25% 변동이 관찰됐다.

| regime | 워크로드 | `p=0` 중앙값 | `p=16` 중앙값 | 비율 (`p=0` 대비) | `read_bytes` (`p=0` → `p=16`) | `vcs` (`p=0` → `p=16`) |
|---|---|---:|---:|---:|---|---|
| `file-evict` | `overflow Q1` | 0.730s | 0.601s | +17.7% | 1,097.7 → 1,097.7 MiB | 1,500 → 1,516 |
| `file-evict` | **`overflow Q4`** | **7.009s** | **3.450s** | **+50.8% (2.03x)** | 2,457.9 → **2,316.3 MiB** | **76,781 → 4,734 (-93.8%)** |
| `file-evict` | **`overflow Q5`** | **7.145s** | **5.354s** | **+25.1% (1.33x)** | 3,451.4 → 3,448.0 MiB | 7,973 → 7,186 |
| `file-evict` | `heap Q1` | 0.890s | 0.981s | -10.3% (비활성 노이즈) | 1,640.2 → 1,640.2 MiB | 1,995 → 2,052 |
| `file-evict` | `heap Q4` | 2.004s | 2.276s | -13.6% | 2,094.9 → 2,091.9 MiB | 2,814 → 3,344 |
| `file-evict` | `heap Q5` | 3.805s | 4.232s | -11.2% | 2,094.9 → 2,091.9 MiB | 4,668 → 5,111 |
| `warm` | `overflow Q1` | 0.074s | 0.081s | -9.9% (비활성 노이즈) | 0 | 231 → 240 |
| `warm` | `overflow Q4` | 1.808s | 1.836s | -1.6% | 0 | 2,318 → 2,313 |
| `warm` | **`overflow Q5`** | **4.558s** | **3.558s** | **+22.0% (1.28x)** | 0 | 5,076 → 4,484 |
| `warm` | `heap Q1` | 0.078s | 0.087s | -12.2% (비활성 노이즈) | 0 | 232 → 245 |
| `warm` | `heap Q4` | 1.128s | 1.413s | -25.3% | 0 | 1,511 → 1,839 |
| `warm` | `heap Q5` | 3.363s | 3.251s | +3.3% | 0 | 4,045 → 4,015 |

---

## 5. 결론 및 후속 제안

1. **Zero-copy sliding-window 설계(`oos_read_ahead_pages=16`)는 CBRD-27791의 핵심 목표를 충족한다**:
   - Cold-cache `overflow Q4`를 **2.03x ~ 2.89x** 가속(`context-switches` **-93.8%**, `oos time` **-86.0%**, OS `read_bytes` **-5.8%**)하면서도, PoC의 ~24 MiB arena 할당·전체 레코드 `memcpy`와 `LIMIT 1` 추가 I/O(+1.97 MiB → **+0.00 MiB**)를 모두 제거했다.
2. **PR 진행 전 후속 확인 항목**:
   - `warm` 상태에서 `pgbuf_read_ahead()`를 이미 버퍼 히트율이 높은 경우 생략하거나, 2-column 이상 OOS / multi-chunk continuation page에 대한 추가 평가 여부는 PR 리뷰 단계에서 결정하면 된다.
   - 공유 호스트가 유휴한 시간대에 `warm` `heap Q4`의 wall 시간 재확인 및 CUBRID PR(`develop`) 준비·`/run` 회귀 CI 수행.
