# CUBRID/cubrid PR #8052 (`CBRD-27508`) 재리뷰 보고서 — `c84d009b22` → `ba46f59afb`

- **검토 일자 (`Asia/Seoul`)**: `2026-12-03`
- **PR**: [CUBRID/cubrid#8052](https://github.com/CUBRID/cubrid/pull/8052) (`[CBRD-27508] Implement writeset dependency generation for replication`), 작성자 `youngjun9072`, 리뷰 기한 `2026-12-04`
- **비교 범위 (재리뷰)**: 직전 리뷰 `c84d009b220a9f82a88c801073059d845ddb4f01` 이후 `[CBRD-27508]` 비머지 커밋 79개 (`git log --no-merges --grep CBRD-27508 c84d009..ba46f59`), develop 머지 `f9eabc2004` 는 제외
- **전체 PR 스냅샷**: merge-base `09a34bf50ca317cba348ee11144a18094b6ddddf` .. head `ba46f59afb6bf77d3d7bb31b13017aaa2864ca37` (`+31,885 / -5,361`, 123개 파일). 보고서 작성 직전(`2026-12-03 16:51 KST`) PR base/head 가 위 SHA 와 같음을 다시 확인했습니다.
- **직전 리포트**: [pr8052-review.md](pr8052-review.md) (`c920798047` 스냅샷, `F-01`, `F-02`, `U-01`~`U-10`)
- **작성자 답변**: [issuecomment-7350832008](https://github.com/CUBRID/cubrid/pull/8052#issuecomment-7350832008) (항목별 수정 커밋과 HA 2노드 재확인 결과)

아래 소스 링크는 모두 head `ba46f59afb6bf77d3d7bb31b13017aaa2864ca37` 기준입니다.

---

## 1. 요약 및 판정

- **최종 판정**: `no-confirmed-findings` (확인된 결함 없음)
- **후속 리뷰 필요**: `no`. 아래 `P3` 항목과 미실행 검증은 병합 전 필수가 아닌 권고/선택 확인입니다.

### 핵심 결론
1. **직전 리포트의 머지 차단 항목은 모두 해소됐습니다.**
   - `F-01` (P0, `recdes_pool` 링 덮어쓰기) 은 실제 `libcubridcs.so` 에 링크한 프로브로 Trigger A/B/C 가 모두 안전함을 확인했습니다 (Evidence Level 4).
   - `F-02`, `U-01`~`U-09` 는 소스 경로로 해소를 확인했습니다. `U-10` 은 (a)(d) 해소, (b) develop 기원(CBRD-28278 로 분리), (c) 미수정이지만 slave 가 commit 순서로 떨어지는 안전한(fail-open) 경로로 수용했습니다.
2. **신규 커밋 79개에서 P0~P2 결함은 찾지 못했습니다.** `P3` 7건과 관찰 사항만 남습니다 (§3).
3. **공유 챌린지 "의존 task 가 충돌하는 선행 task 보다 먼저 slave 에 적용/커밋될 수 있는가"** 에는 두 리뷰어가 독립적으로 **불가** 로 답했습니다. 동시성 리뷰어의 gate 모델 검사(경로 52만여 건, 위반 0)와 실제 coordinator/gate/pending/queue/worker 객체를 쓴 종단 프로브(9개 설정, 위반 0, 의존 정보를 숨긴 negative control 위반 32,223 건)가 근거입니다.
4. 이번 재리뷰에서 새로 실행한 단위 테스트(`test_log_applier`, `test_log_applier_marker`, `test_log_applier_allocation_fault`, `test_oos_sql_log_cache`, `test_writeset` 비-stress 43 케이스)는 모두 통과했습니다. `test_writeset` 의 expansion collation 해시 케이스는 de_DE 로캘 라이브러리를 만들어 실제로 실행했습니다 (1,820 assertions 통과).

---

## 2. 직전 지적사항 해소 현황

| ID | 직전 심각도 | 수정 커밋 | 상태 | head 근거 | 남은 점 |
|---|---|---|---|---|---|
| `F-01` | P0 | `5b7201fedb` | **해소 (L4)** | [log_applier_worker_context.cpp#L332-L340](https://github.com/CUBRID/cubrid/blob/ba46f59afb6bf77d3d7bb31b13017aaa2864ca37/src/transaction/applier/log_applier_worker_context.cpp#L332-L340): `in_use >= num_recdes` 이면 링을 돌지 않고 별도 버퍼(`la_assign_overflow_recdes`) 를 줍니다. `in_use` 는 repl 객체가 모두 비워진 뒤에만 부르는 [`la_release_oversized_recdes`](https://github.com/CUBRID/cubrid/blob/ba46f59afb6bf77d3d7bb31b13017aaa2864ca37/src/transaction/applier/log_applier_worker_context.cpp#L371-L394) 에서만 0 이 되고, `ws_discard_last_repl_objs` 는 이를 줄이지 않아 Trigger C 도 닫힙니다. | `in_use` 과대 계상(실패 행, `la_apply_statement_log` flush)은 배치 끝까지 별도 버퍼 할당만 늘리는 수준으로 bounded |
| `F-02` | P2 | `160ebb54d0`, `eda0bb264f` | **해소** (오류 코드) | [writeset.cpp#L264-L297](https://github.com/CUBRID/cubrid/blob/ba46f59afb6bf77d3d7bb31b13017aaa2864ca37/src/transaction/writeset/writeset.cpp#L264-L297): `DOMAIN_OVERFLOW` 면 REF 만 건너뛰고 DML 은 FK 검사가 `ER_FK_INVALID` 로 판정, 형변환 불가(ENUM)는 commit 순서로 fallback | `P3-1` (overflow skip 의 전제가 expansion collation 에서 깨짐) |
| `U-01` | P0/P1 | `5db30a2ad7` | **해소** | [log_applier.c#L9630-L9635](https://github.com/CUBRID/cubrid/blob/ba46f59afb6bf77d3d7bb31b13017aaa2864ca37/src/transaction/log_applier.c#L9630-L9635) 외 update(`L9217`), OOS insert(`L9413`) 동일. 항목마다 `er_clear()` 후 시작 | delete 경로(`L9038-L9043`) 는 `ER_FAILED` fallback 없음 — develop 기원, 현재 도달 불가 (`P3-6`) |
| `U-02` | P1 | `3e97416f30` | **해소 (L3)** | [log_applier.c#L10349-L10356](https://github.com/CUBRID/cubrid/blob/ba46f59afb6bf77d3d7bb31b13017aaa2864ca37/src/transaction/log_applier.c#L10349-L10356): OOS 항목 실패 시 선행 OOS 를 버리고 `la_oos_row_failed` 로 같은 행의 나머지 OOS 와 heap 행을 건너뛰어 실패로 기록 | 실행 재현은 작성자 HA 주입 시험만 있음 (이번 리뷰 미실행) |
| `U-03` | P1 | `9b19f6d14c`, `7e940f1f52`, `6d047f8edb`, `a882767a1f` | **해소** | 첫 worker 오류 보존 [log_applier.c#L1866-L1872](https://github.com/CUBRID/cubrid/blob/ba46f59afb6bf77d3d7bb31b13017aaa2864ca37/src/transaction/log_applier.c#L1866-L1872), 실행마다 플래그 초기화 [L13304-L13306](https://github.com/CUBRID/cubrid/blob/ba46f59afb6bf77d3d7bb31b13017aaa2864ca37/src/transaction/log_applier.c#L13304-L13306), worker 요청 정지는 재접속 허용 [`la_force_shutdown`](https://github.com/CUBRID/cubrid/blob/ba46f59afb6bf77d3d7bb31b13017aaa2864ca37/src/transaction/log_applier.c#L975-L990) | coordinator 단독 server-down 경로 (`P3-2`), `6d047f8edb` 무효 대입 (`P3-3`) |
| `U-04` | P1 | `f9540712cb` | **해소 (L3)** | [locator_cl.c#L7197](https://github.com/CUBRID/cubrid/blob/ba46f59afb6bf77d3d7bb31b13017aaa2864ca37/src/transaction/locator_cl.c#L7197): `continued_on_error` 래치를 마지막에 반환 | 앞 chunk 실패 + 뒤 chunk 성공 실행 재현 없음 (작성자도 코드로 확인) |
| `U-05` | P2 | `cf265c5c99` | **해소** | 실패 반환 9곳이 `la_set_apply_item_error` 로 오류 설정 | 없음 |
| `U-06` | P2 | `f8eab476a9`, `b0c0a10ff2` | **해소** | [log_applier_sql_log.c#L571](https://github.com/CUBRID/cubrid/blob/ba46f59afb6bf77d3d7bb31b13017aaa2864ca37/src/transaction/log_applier_sql_log.c#L571) `localtime_r`, `fclose(NULL)` 가드 | 롤백 재적용의 `sql.log` 중복 기록은 develop 구조로 CBRD-28418 분리 |
| `U-07` | P2 | `a69251b994` | **해소** | [log_applier.c#L11997](https://github.com/CUBRID/cubrid/blob/ba46f59afb6bf77d3d7bb31b13017aaa2864ca37/src/transaction/log_applier.c#L11997) `la_init` 에서 `la_wset_label_reset()` | 없음 |
| `U-08` | P2 | `b018f31ecc` | **해소** | [locator_sr.c#L10384-L10386](https://github.com/CUBRID/cubrid/blob/ba46f59afb6bf77d3d7bb31b13017aaa2864ca37/src/transaction/locator_sr.c#L10384-L10386) 파티션 미일치 키 skip, 추출 키 재사용 | 없음 |
| `U-09` | P2 | `9a4ad0fe95`, `6c56969306` | **해소** | 받지 않는 serial 행은 행 topop abort 로 OOS 롤백, OOS 없는 행에 OOS 값이 오면 [locator_sr.c#L9302-L9311](https://github.com/CUBRID/cubrid/blob/ba46f59afb6bf77d3d7bb31b13017aaa2864ca37/src/transaction/locator_sr.c#L9302-L9311) 오류 | 4K 페이지 DB 실행 확인 없음. 시스템 클래스는 OOS 를 만들지 않아(`heap_file.c`) 원래 전제가 성립하지 않음 |
| `U-10` | P3 | (a) `4c253ed22f`, (d) `0c82936005`, `11adc88543` | (a)(d) **해소**, (b) develop 기원, (c) **미수정·수용** | (c) [log_manager.c#L5147-L5152](https://github.com/CUBRID/cubrid/blob/ba46f59afb6bf77d3d7bb31b13017aaa2864ca37/src/transaction/log_manager.c#L5147-L5152) `/* FIXME */ return;` — 라벨이 없으면 slave 는 commit 순서로 적용 | 없음 |

---

## 3. 비차단 관찰 사항 (P3, 확인된 결함 아님)

모두 데이터 손상·유실로 이어지지 않으며 병합을 막지 않습니다. 수정은 작성자 판단에 맡깁니다.

### `P3-1` FK 값이 부모 도메인을 넘칠 때 REF 를 만들지 않는 근거("부모 행과 일치할 수 없음")가 expansion collation 에서는 성립하지 않습니다
- **위치**: [writeset.cpp#L285-L292](https://github.com/CUBRID/cubrid/blob/ba46f59afb6bf77d3d7bb31b13017aaa2864ca37/src/transaction/writeset/writeset.cpp#L285-L292), [L495-L503](https://github.com/CUBRID/cubrid/blob/ba46f59afb6bf77d3d7bb31b13017aaa2864ca37/src/transaction/writeset/writeset.cpp#L495-L503) (`160ebb54d0`)
- **실행 근거 (standalone DB, 개발 기원 FK 검사 경로)**: `utf8_de_exp_ai_ci` 에서 부모 `p(k VARCHAR(5) PRIMARY KEY)` 에 `'Straß'` 를 넣고 자식 `c(k VARCHAR(20)) REFERENCES p(k)` 에 6자 `'Strass'` 를 넣으면 **FK 검사를 통과해 삽입됩니다** (`'Strasse'` 는 대조군으로 `ER_FK_INVALID`). 같은 값은 부모 `VARCHAR(5)` 로 형변환하면 overflow 가 나므로, head 코드는 REF 를 만들지도 commit 순서로 떨어지지도 않습니다.
- **영향 범위**: slave 적용은 FK restrict 검사를 건너뛰고([locator_sr.c#L5608](https://github.com/CUBRID/cubrid/blob/ba46f59afb6bf77d3d7bb31b13017aaa2864ca37/src/transaction/locator_sr.c#L5608)), CASCADE/SET NULL 로 바뀌는 자식 행은 자식 PK WRITE 키를 공유하므로 최종 상태는 master 와 같아집니다. 남는 영향은 부모 INSERT/자식 INSERT 등이 다른 worker 에서 순서가 바뀌어 slave 조회가 잠시 부모 없는 자식을 볼 수 있다는 것뿐입니다.
- **수정 방향 (한 줄)**: `DOMAIN_OVERFLOW` 에서도 `wset_switch_to_commit_order (tdes, WSET_FALLBACK_KEY_UNAVAILABLE)` 를 부르거나, 이진/비-expansion collation 일 때만 REF 를 건너뛰도록 좁힙니다. 함수 머리 주석의 "cannot match any parent row" 도 함께 고쳐야 합니다.
- **같은 계열 가설 (미검증)**: ENUM 자식이 원소 순서가 다른 ENUM 부모를 참조하면서 문자열 형변환은 성공하는 경우, REF 해시가 FK 검사가 실제로 맞춘 부모 행(원소 index 기준)과 다를 수 있습니다. 영향은 위와 같은 일시적 조회 순서 차이로 한정됩니다.

### `P3-2` coordinator 자신이 받은 server-down 오류는 여전히 in-process 재접속을 막습니다 (미검증, 가용성만)
- **위치**: [log_applier.c#L10988-L10992](https://github.com/CUBRID/cubrid/blob/ba46f59afb6bf77d3d7bb31b13017aaa2864ca37/src/transaction/log_applier.c#L10988-L10992) (`la_coordinator_process_commit`), SYSOP_END 분기 `L11094-L11099`, [util_cs.c#L3590](https://github.com/CUBRID/cubrid/blob/ba46f59afb6bf77d3d7bb31b13017aaa2864ca37/src/executables/util_cs.c#L3590)
- **경로**: worker 가 모두 유휴일 때 apply info 저장 스레드(`76d9f54ac2`)가 server-down 을 받고, coordinator 의 `submit_task → … → store_progress` 가 그 오류를 돌려받으면 `la_applier_need_shutdown = true` 만 서고 `stop_by_worker` 는 false 라 `la_force_shutdown()` 이 true → 재접속하지 않고 종료합니다. develop 은 이 경우 `need_shutdown` 을 세우지 않아 재접속합니다.
- **영향**: heartbeat 가 프로세스를 다시 띄우므로 데이터 영향은 없고 재기동 비용만 생깁니다.
- **수정 방향**: `ER_IS_SERVER_DOWN_ERROR` / `LA_IS_FLUSH_ERROR` 에서는 `need_shutdown` 을 세우지 않거나, apply info 스레드의 server-down 을 worker 정지와 같이 다룹니다.

### `P3-3` `6d047f8edb` 의 `error = NO_ERROR` 대입은 효과가 없습니다
- [log_applier.c#L14080-L14084](https://github.com/CUBRID/cubrid/blob/ba46f59afb6bf77d3d7bb31b13017aaa2864ca37/src/transaction/log_applier.c#L14080-L14084) 에서 신호 정지를 `NO_ERROR` 로 바꾸지만, 함수 끝 [L14134-L14138](https://github.com/CUBRID/cubrid/blob/ba46f59afb6bf77d3d7bb31b13017aaa2864ca37/src/transaction/log_applier.c#L14134-L14138) 이 신호 정지면 항상 `ER_HA_LA_STOPPED_BY_SIGNAL` 로 덮습니다 (develop 과 동일). worker 오류를 가리지는 않으므로 무해하지만, 주석과 커밋 메시지의 "develop 처럼 성공으로 끝낸다"는 실제 동작과 다릅니다.

### `P3-4` `cub_admin` 빌드 의존성에 `cubridcs_mc` 가 없습니다
- [util/CMakeLists.txt#L223](https://github.com/CUBRID/cubrid/blob/ba46f59afb6bf77d3d7bb31b13017aaa2864ca37/util/CMakeLists.txt#L223) 은 `cubridsa cubridcs` 만 의존합니다. `b1d039cbdf` 이후 applylogdb 는 Linux 에서 `libcubridcs_mc.so` 를 dlopen 하므로 [util_admin.c#L1210-L1217](https://github.com/CUBRID/cubrid/blob/ba46f59afb6bf77d3d7bb31b13017aaa2864ca37/src/executables/util_admin.c#L1210-L1217), `cub_admin` 타깃만 빌드하는 흐름에서는 라이브러리가 없을 수 있습니다. 전체 빌드·설치에는 영향이 없습니다. Linux 조건으로 `cubridcs_mc` 를 추가하면 됩니다.

### `P3-5` 그 밖의 경미 사항
- **진단/통계**: `la_oos_row_failed` 상태에서 master 롤백 업데이트(`target_lsa` NULL)도 `ER_HA_LA_FAILED_TO_APPLY_UPDATE` 로 기록·집계됨 ([log_applier.c#L10193-L10204](https://github.com/CUBRID/cubrid/blob/ba46f59afb6bf77d3d7bb31b13017aaa2864ca37/src/transaction/log_applier.c#L10193-L10204)). 폐기된 OOS 객체가 `insert_counter` 에 남음.
- **튜닝**: worker 가 반환 item 을 256개 단위로만 돌려줘 유휴 worker 에 최대 255개의 메모리 charge 가 남습니다. 아주 작은 `ha_apply_max_mem_size` 에서만 처리량이 떨어질 수 있으며 교착은 아닙니다 (retire 나 in-flight 0 에서 대기가 풀림).
- **하드닝**: `la_applier_need_shutdown` / `la_applier_stop_by_worker` 가 여러 스레드와 신호 처리기에서 쓰이는 일반 `bool` 입니다. x86/GCC 에서는 문제 없으나 원자 변수로 두는 편이 안전합니다.

### `P3-6` develop 기원 (참고)
- `la_apply_delete_log` 의 클래스 조회 실패 시 `ER_FAILED` fallback 누락 ([log_applier.c#L9038-L9043](https://github.com/CUBRID/cubrid/blob/ba46f59afb6bf77d3d7bb31b13017aaa2864ca37/src/transaction/log_applier.c#L9038-L9043)). `sm_find_class_with_purpose` 가 NULL 반환 시 항상 오류를 설정하므로 현재 도달 불가.

---

## 4. 확인된 안전성 (신규 커밋)

| 영역 | 커밋 | 확인 내용 | 근거 수준 |
|---|---|---|---|
| Gate / pending / 라우팅 | `a2b7b4f854`, `263cff5729`, `ba46f59afb`, `1a1a7977e0`, `43c3ef4a59`, `ae0f20a2ce`, `15125b8566`, `99b20bdab5`, `06ad2fd34a`, `28fa167431`, `c6abc60af6` | `ROUTE_ANY` 는 의존 LSA 이하에 미완료 unit 이 없을 때만, `ROUTE_WORKER` 는 한 worker 가 그 미완료를 모두 가질 때만. lazy-deletion min-heap 과 version 캐시는 모든 변경에서 version 을 올림. 완료는 slave commit 성공 뒤에만 표시 | L4 (gate 모델 프로브 `violations=0`, 종단 프로브 9개 설정 `violations=0`, negative control `violations=32223`) |
| 큐 / 대기 / 활성 | `30e60f9863`, `f97675afa7`, `a2b7f555f3` | 가득 찬 큐 대기는 100 ms 마다 결과 회수·종료 확인, worker 는 coordinator 를 기다리지 않음. `wake_seq` 를 같은 mutex 아래에서 비교해 lost wakeup 없음 | L3 + 종단 프로브 (모든 실행 drain 완료) |
| 배치 커밋 / 마커 / 재시작 위치 | `ae63e91c63`, `e8394d4540`, `a14beb73f2`, `e9e4644ec6`, `a75650a571`, `73da8c8728`, `8fbbb84bb7` | 마커와 데이터가 한 트랜잭션에서 커밋, 마커 삭제는 저장된 `committed_lsa` 이하만. 커밋 전/결과 전송 전/위치 저장 후·삭제 전/삭제 실패 각 crash 지점에서 정확히 한 번 적용 | L3 + 단위테스트 (gate/coordinator/worker 55 cases, 6,990 assertions) |
| 메모리 / read-ahead | `9eaaf1a3f1`, `da964d672f`, `e8a2579e60`, `1733fe6469`, `3c07cbdde2` | 예산 대기는 retire, 예산 이하, in-flight 0, 종료 중 하나로 풀림. 한 unit 이 예산보다 크면 in-flight 0 일 때 통과. item 해제 주체는 하나 (`ws_add_to_repl_obj_list` 가 데이터를 복사) | L3 + 단위테스트 |
| in-process 재시작 | `a882767a1f`, `a69251b994`, `e8a2579e60`, `76d9f54ac2` | gate, coordinator 카운터, caught-up, read-ahead charge, 종료 플래그, 마커 집합, apply info 스레드가 모두 재초기화 | L2/L3 |
| 클래스 재사용 | `dde881b2f0` | 재사용 클래스는 statement, item 오류, commit, abort 에서 버리고, 클래스 락이 commit 까지 유지되어 다른 worker DDL 과 겹치지 않음 | L3 |
| Writeset 해시 | `2f92ebb88a`, `ec563c2fcf`, `d1e51bef5e` | expansion collation 가중치 스트리밍 해시가 기존 정규형 해시와 같음 (de_DE 1,820 assertions). 키가 바뀌는 UPDATE 는 OLD/NEW 모두 수집 | L4 (de_DE), L3 (ja_JP/km_KH 미로드) |
| 로그 레코드 | `b2520c368e` | `LOG_REC_WSET_LABEL` 의 `unit_key_hash` 제거. 다른 reader 없음, dump/recovery 는 `sizeof` 로 건너뜀, 레코드 타입 54 는 develop 에 없음 | L2/L3 |
| 기타 | `ff7d2093df`, `d373e3583e`, `ed26f0d264`, `deacfab9a9`, `b6f1f2e829` | `file_io.c` 는 develop 과 동일해짐, `applyinfo --parallel` 은 `-a` 필요·두 로캘 메시지 갱신, 테스트 훅은 debug 전용 | L2 |

---

## 5. 검증 내역 (head `ba46f59afb`, 소스 무수정)

| 검사 | 명령 / 조건 | 결과 |
|---|---|---|
| 빌드 | `cmake -B build_preset_debug_gcc -DUNIT_TEST_LOG_APPLIER=ON -DUNIT_TEST_LOG_WRITESET=ON` 후 `cmake --build ... --target test_log_applier test_log_applier_marker test_log_applier_allocation_fault test_writeset test_oos_sql_log_cache cubrid cubridcs cubridsa` | 성공 (exit 0). 전체 빌드의 `pl_build` 는 호스트 JDK 문제로 실패, 단위테스트의 Catch2 v2 헤더는 호스트 glibc(`MINSIGSTKSZ` 비-constexpr)와 맞지 않아 빌드 디렉터리 사본만 임시 수정 후 원복. 모두 환경 문제이며 PR 결함 아님 |
| 단위테스트 | `CUBRID=<리뷰 설치본> ctest --test-dir build_preset_debug_gcc -R 'test_log_applier\|test_writeset\|test_oos_sql_log_cache'` | `test_log_applier` / `_marker` / `_allocation_fault` / `test_oos_sql_log_cache` 통과. `test_writeset` 은 호스트 load average 350 에서 600 s ctest 제한 초과 |
| writeset 비-stress | `test_writeset '~[stress]~[benchmark]'` | 43 cases, 5,637 assertions 통과 (exit 0) |
| writeset + de_DE 로캘 | 스크래치 `$CUBRID` 에 `make_locale.sh -t64 de_DE` 로 `libcubrid_de_DE.so` 생성 후 같은 실행 | 43 cases, 9,271 assertions 통과. expansion 해시 케이스 1,820 assertions 통과 (`utf8_ja_exp_cbm`, `utf8_km_exp` 는 미로드 경고) |
| `F-01` 프로브 | `libcubridcs.so` 직접 링크 프로브 (`la_worker_context_init`, `la_assign_recdes_from_pool`, `ws_add_to_repl_obj_list`, `ws_discard_last_repl_objs` 실제 호출) | Trigger A/B/C 모두 `SAFE`, `RESULT failures=0`, exit 0 |
| Gate 모델 프로브 | 빌드된 `log_applier_gate.cpp.o` 를 brute-force 모델과 비교 | `routes≈263k ×2`, `violations=0` |
| 종단 순서 프로브 | 실제 coordinator/gate/pending/queue/worker 객체 + 가짜 apply/commit, 4 workers, 30,000 units, 9개 설정 | 모두 `violations=0 unapplied=0`. negative control `violations=32223` |
| `P3-1` 전제 | standalone `csql -S` (리뷰 설치본, de_DE 로캘) | `'Strass'` → FK 통과, `'Strasse'` → `ER_FK_INVALID` |

---

## 6. 커버리지, 한계, 예산

### 커버리지

| 리뷰어 (모델) | 범위 | 상태 |
|---|---|---|
| applier-oos (opus) | `F-01`, `U-01`, `U-02`, `U-04`~`U-07`, `U-10(d)` 및 slave OOS 신규 커밋 15개 | complete (소스), U-02/U-04 실행 미완 |
| master-writeset (sonnet) | `F-02`, `U-08`, `U-09`, `U-10(a,c)`, writeset 해시·로그 레코드·serial·applyinfo·파라미터 | complete (소스), 해시 실행은 코디네이터가 de_DE 로 보완 |
| coordinator (opus) | `U-03`, gate/pending/queue/routing/retire 리팩터링 | complete (통계/trace 커밋 7개는 파일 목록만 확인) |
| batch-ha (sonnet) | 배치 커밋, 메모리 예산, 마커, 재시작·재접속, `libcubridcs_mc` | complete |

- 공유 챌린지(의존 순서 위반 가능성)는 coordinator(opus) 와 batch-ha(sonnet) 가 독립적으로 조사해 둘 다 "불가" 로 결론냈습니다.

### 한계
- 2노드 HA(master + 다중 worker slave) 종단 실행, crash/kill 재시작 시험은 이번 리뷰에서 하지 않았습니다. 작성자가 같은 항목을 HA 2노드(worker 10)에서 재확인했다고 밝힌 결과([답변](https://github.com/CUBRID/cubrid/pull/8052#issuecomment-7350832008))는 참고만 했습니다.
- `U-02`(두 번째 OOS 항목 실패 주입), `U-04`(32 KB 넘는 배치에서 앞 chunk 만 실패) 는 소스 근거(L3) 만 있습니다.
- `ja_JP`, `km_KH` expansion collation 해시는 로캘 라이브러리가 없어 실행하지 못했습니다.
- statement(DDL) task 의 마커가 statement 와 같은 트랜잭션에 들어가는지는 소스상 별도 commit 을 찾지 못했으나 crash 시험은 하지 않았습니다.
- 성능 재측정(`99b20bdab5` 등 라우팅 변경 이후)은 범위 밖이며 다른 리뷰어(hornetmj, hgryoo) 스레드에서 다루고 있습니다.

### 예산
- 모드: bounded (절대 예산 없음, hard cap 미적용). 같은 Claude 슬롯을 다른 리뷰 Space 와 공유해 리뷰어 4명으로 제한했습니다.
- 리뷰어 도구 호출: applier-oos 약 68, master-writeset 약 87 (목표 60 초과 — 빌드 대기·테스트 환경 디버깅), coordinator 약 73, batch-ha 약 77. 에이전트별 토큰 사용량은 계정 단위로만 관측되어 귀속 불가.

---

## 7. 병합 관련

- 이 재리뷰 결과로는 직전 `CHANGES_REQUESTED` 를 유지할 코드 근거가 없습니다.
- 병합 가능 여부는 이 보고서가 아니라 PR 승인 게이트, CI 결과, TC Merge Gate 로 별도 판단해야 합니다.
