# CUBRID/cubrid PR #8052 (`CBRD-27508`) 2차 재리뷰 보고서 — `ba46f59afb` → `3f60cb2ded`

- **검토 일자 (`Asia/Seoul`)**: `2026-12-17`
- **PR**: [CUBRID/cubrid#8052](https://github.com/CUBRID/cubrid/pull/8052) (`[CBRD-27508] Implement writeset dependency generation for replication`), 작성자 `youngjun9072`
- **배경**: `vimkim` 은 `ba46f59afb` 에서 APPROVE 했고([pr8052-rereview.md](pr8052-rereview.md)), 이후 재요청(re-request)으로 승인이 무효가 되었습니다. 이 보고서는 그 뒤에 들어온 변경을 검토한 결과입니다.
- **비교 범위 (delta)**:
  - 작성자 비머지 커밋 17개: `git log --no-merges --first-parent ba46f59afb6bf77d3d7bb31b13017aaa2864ca37..3f60cb2ded1947d9f74b645eb534e22ac798bf02`
  - 같은 구간 develop 병합 15개의 충돌 해결(`git show --cc <merge>`)과, develop 변경이 PR 코드에 요구하는 의미상 반영(semantic merge)
  - 변경된 동작이 기대는 불변식은 head 전체 트리에서 추적했습니다.
- **전체 PR 스냅샷**: merge-base `097d4ab5aec9032800cdb6e376a4f29c9cc17578` .. head `3f60cb2ded1947d9f74b645eb534e22ac798bf02` (GitHub `baseRefOid` 와 동일). 스냅샷 시각 `2026-12-17 13:25 KST`. 게시 직전 base/head 가 같음을 다시 확인했습니다.
- **직전 리포트**: [pr8052-review.md](pr8052-review.md), [pr8052-rereview.md](pr8052-rereview.md)

아래 소스 링크는 모두 head `3f60cb2ded1947d9f74b645eb534e22ac798bf02` 기준입니다.

---

## 1. 판정

- **최종 판정**: `changes-required` (수정 필요)
- **후속 리뷰 필요**: `yes`. `F-03` 수정(필수)과 `F-04` 수정(권고)을 새 head 에서 확인해야 합니다. 그 밖에 병합을 막는 미해결 위험은 없습니다.
- **확인된 결함**: P2 1건(`F-03`), P3 1건(`F-04`), 그 밖의 P3/관찰 6건(§4)

### 핵심 결론
1. **`F-03` (P2, 차단)**: 적용 완료 마커를 쓰는 `la_add_applied_tx_marker` 가 `applied_lsas` 값(`values[3]`)을 정리하지 않습니다. 그래서 텍스트가 255바이트 이상인 list 마커마다 LZ4 압축 버퍼가 새어 나갑니다. worker 2개 이상인 병렬 적용, 즉 이 PR 의 목적인 설정에서 applylogdb 메모리가 끝없이 늘어납니다. 실제 `libcubridcs.so` 에 링크한 프로브로 재현했습니다 (Evidence Level 4). 이번 delta 가 만든 결함은 아닙니다. 2026-11-19 PR 커밋 `70d69a98fc` 부터 있었고 직전 승인 때 놓쳤습니다. develop 에는 없는 PR 고유 코드입니다. 수정은 한 줄입니다.
2. **`F-04` (P3)**: `78bad79ce5` 는 바로 앞 커밋 `28fb4b7f23` 이 막은 REF→WRITE 순서 구멍을 한 경우에서 다시 엽니다. 그 경우는 키의 마지막 writer 가 같은 키를 참조도 할 때입니다. 실제 `writeset_order.cpp`/`writeset_history*.cpp` 를 컴파일한 모델 검사로 재현했고(L4), coordinator 가 다시 돌려 확인했습니다. slave 에서 잠시 부모 없는 자식 행이 보이고 최종 상태는 수렴합니다. 영향은 직전 리포트 `P3-1` 과 같은 계열이지만, CBRD-28762 수정 의도를 되돌리는 회귀라 같이 고치기를 권합니다.
3. **그 밖의 delta 는 문제를 찾지 못했습니다.**
   - 되살린 `desc_obj_to_disk ()` (`3f60cb2ded`) 는 develop 이 지운 코드와 바이트 단위로 같습니다(주석 2줄만 다름). 마커 4개 열에 대해 올바른 레코드를 만듭니다.
   - marker PK 전환(`79c4ac0c37`)은 develop CBRD-26246 이 기본 설정에서 PK 만 복제 키로 받게 바뀐 데 맞춘 필수 변경입니다. 업그레이드 스크립트도 develop CBRD-28640 의 번호 체계와 맞습니다.
   - 키 수집 실패 fallback(`f770c914ca`), CBRD-27800/28560 이식(`221d5c727b`), caught-up settle 3연속 수정의 최종형(`202e19743c`)에서 P0~P2 를 찾지 못했습니다.
   - develop 병합 15개의 충돌 해결도 마찬가지입니다.
4. 빌드(`cubrid`, `cubridcs`, `cubridsa`)와 단위 테스트를 이 head 에서 새로 돌렸고 모두 통과했습니다. 단위 테스트는 `test_log_applier`, `_marker`, `_allocation_fault`, `test_oos_repl_retry`, `test_writeset` 비-stress 43 케이스입니다.

---

## 2. 확인된 결함

### `F-03` [P2] `la_add_applied_tx_marker` 가 list 마커의 LZ4 압축 버퍼를 해제하지 않음

- **위치**:
  - [log_applier.c#L4652](https://github.com/CUBRID/cubrid/blob/3f60cb2ded1947d9f74b645eb534e22ac798bf02/src/transaction/log_applier.c#L4652): `db_make_varchar (&values[3], ..., text, text_length, ...)`
  - 정리부 [log_applier.c#L4711-L4714](https://github.com/CUBRID/cubrid/blob/3f60cb2ded1947d9f74b645eb534e22ac798bf02/src/transaction/log_applier.c#L4711-L4714): `db_value_clear (&values[0])` 와 `free_and_init (text)` 만 있고, `values[3]` 은 정리하지 않습니다.
- **경로**:
  - `desc_obj_to_disk` → `object_disk_size` → `pr_data_writeval_disk_size` → `mr_lengthval_string_internal` → `pr_do_db_value_string_compression`
  - 마지막 함수는 문자열이 압축 대상이면(`OR_IS_STRING_LENGTH_COMPRESSABLE`, 255바이트 이상, 압축 이득 8바이트 초과) `db_private_alloc` 로 LZ4 버퍼를 잡습니다. 그리고 `db_set_compressed_string (..., true)` 로 그 소유권을 DB_VALUE 에 넘깁니다 (`object_primitive.c:15761`, `:15778`).
  - 이 버퍼는 같은 DB_VALUE 에 `db_value_clear`/`pr_clear_value` 를 불러야만 풀립니다.
- **발생 조건**:
  - `ha_apply_worker_count >= 2` 여야 합니다. list 마커는 worker 가 여러 개일 때만 씁니다 (`la_add_batch_markers`, [log_applier.c#L4734](https://github.com/CUBRID/cubrid/blob/3f60cb2ded1947d9f74b645eb534e22ac798bf02/src/transaction/log_applier.c#L4734)).
  - list 마커 텍스트가 255바이트 이상이어야 합니다. 범위 약 15개 이상이고, 한 행에는 최대 `LA_MARKER_MAX_LSAS_PER_ROW` = 100 LSA 가 들어갑니다.
  - `enable_string_compression` 이 켜져 있어야 합니다(기본값).
  - 기본 설정 `ha_apply_worker_count=1` 은 range 마커(`applied_lsas` NULL)만 쓰므로 해당하지 않습니다.
- **영향**:
  - list 마커 행마다 약 0.2~1.4KB 가 applylogdb 프로세스에서 사라집니다.
  - worker 들이 commit 을 번갈아 맡는 일반 부하에서는 한 batch 안의 범위가 대부분 1건짜리입니다. 그래서 list 마커 행 하나가 최대 100 commit 을 담고, 적용한 commit 당 대략 십수 바이트가 샙니다.
  - 장기 실행 HA 데몬의 RSS 가 끝없이 늘어납니다.
  - 데이터 정합성에는 영향이 없습니다.
- **재현 (coordinator, Level 4)**:
  - 실제 head `libcubridcs.so` (`build_preset_debug_gcc`, CS_MODE)에 링크한 프로브를 썼습니다.
  - 마커와 같은 형식(`pageid:offset,`)의 VARCHAR DB_VALUE 를 만들고 `pr_data_writeval_disk_size` 를 부른 뒤 값의 소유 상태를 봤습니다.

  ```text
  ranges=12  text_len=216  compressed_need_clear=0 compressed_buf=NULL
  ranges=15  text_len=270  compressed_need_clear=1 compressed_buf=non-NULL compressed_size=212
  ranges=40  text_len=720  compressed_need_clear=1 compressed_buf=non-NULL compressed_size=543
  ranges=100 text_len=1893 compressed_need_clear=1 compressed_buf=non-NULL compressed_size=1402
     (각 경우 db_value_clear 뒤에는 compressed_buf=NULL)
  exit 0
  ```

  - 첫 줄(255바이트 미만)은 대조군입니다.
  - 압축 대상이 되면 값이 버퍼를 소유하고, `db_value_clear` 를 불러야만 풀립니다. 마커 함수는 그 호출을 하지 않습니다.
- **원인 커밋**:
  - `git log -S'db_make_varchar (&values[3]'` 결과는 `70d69a98fc` (2026-11-19, `[CBRD-27508] Apply tasks through per-worker queues and commit them in batches`) 입니다.
  - 이 커밋은 `ba46f59afb` 의 조상이고 develop 에는 없습니다. 즉 직전 승인 시점부터 있던 PR 고유 결함입니다.
- **수정 방향**: 정리부에서 `free_and_init (text)` 앞에 `db_value_clear (&values[3]);` 를 추가합니다. 같은 경로를 덮는 단위 테스트를 함께 넣으면 좋습니다. 예: 255바이트 이상 마커를 만든 뒤 `compressed_buf` 가 정리되는지 확인합니다.
- **발견**: systems 리뷰어(sonnet)가 소스와 압축 판정 프로브로 제기했고, coordinator 가 실제 라이브러리로 재현했습니다.

### `F-04` [P3] `78bad79ce5` 가 "writer 자신이 같은 키를 참조하는" 경우에 숨은 referencer 를 놓침 (CBRD-28762 회귀)

- **위치**: [writeset_order.cpp#L105-L112](https://github.com/CUBRID/cubrid/blob/3f60cb2ded1947d9f74b645eb534e22ac798bf02/src/transaction/writeset/writeset_order.cpp#L105-L112). 문제 조건은 L109 `LSA_LT (&slots.ref_lsa, &slots.write_lsa)` 입니다.
- **원인**:
  - REF 슬롯은 가장 높은 referencer 하나만 보관합니다 ([writeset_history_map.cpp#L93-L99](https://github.com/CUBRID/cubrid/blob/3f60cb2ded1947d9f74b645eb534e22ac798bf02/src/transaction/writeset/writeset_history_map.cpp#L93-L99)).
  - 키의 마지막 writer W 가 같은 키에 REF 도 게시하면 `ref_lsa == write_lsa == W` 가 됩니다. 예를 들어 부모를 UPDATE 하면서 같은 트랜잭션에서 그 부모의 자식을 INSERT 하는 경우입니다.
  - 그러면 W 보다 먼저 commit 했지만 W 의 probe 뒤에 게시한 referencer R 이 W 의 REF 아래에 가려집니다.
  - `28fb4b7f23` 은 이 경우에도 gap 을 `ref_lsa` 로 올려 범위 대기로 떨어뜨렸습니다. `78bad79ce5` 는 "ref == write 이면 그 writer 자신"이라며 이 경우를 제외했습니다.
- **스케줄 (master)**:
  1. W0: 부모 P INSERT (LSA 100)
  2. R: `INSERT child c (pid=P)` → LOG_COMMIT 200 을 append 한 뒤, 게시 전에 선점됩니다.
  3. W: `UPDATE parent P` + `INSERT child c2 (pid=P)` → R 게시 전에 probe 하고 300 으로 commit 합니다. WRITE P = 300, REF P = 300 을 게시합니다.
  4. R 이 REF P = 200 을 게시하지만 슬롯은 300 으로 남습니다.
  5. X 가 c 를, Y 가 c2 를 삭제합니다.
  6. T: `DELETE parent P` → 라벨은 `dep=300 exact, gap=NULL` 입니다.
  - slave 에서 T 는 W 만 기다리고 R 은 W0 만 기다립니다. 그래서 T 가 R 보다 먼저 적용될 수 있습니다.
- **재현 (Level 4, coordinator 재실행)**:
  - head 와 `28fb4b7f23` 의 실제 `writeset_order.cpp`, `writeset_history.cpp`, `writeset_history_map.cpp` 를 컴파일했습니다. coordinator 가 `cmp` 로 head 트리와 같은 파일임을 확인했습니다.
  - 그 위에 위 스케줄과 무작위 모델 검사를 돌렸습니다.

  ```text
  head (3f60cb2):   T label dep=300 gap=null -> T ordered after R on the slave: NO (violation)
  28fb4b7f23:       T label dep=300 gap=300  -> T ordered after R on the slave: YES
  무작위 3000 seed: "writer 자기 REF 에 가려진 RW" 위반  head 731건, 28fb4b7f23 0건, ba46f59(범위 대기) 0건
  ```

  - slave gate 가 라벨대로 기다린다는 것은 별도 프로브로 확인했습니다. 실제 `log_applier_gate.cpp`/`log_applier_pending.cpp` 에서 5만 회 실행했고 위반·교착은 0, 음성 대조군 2개는 위반을 검출했습니다.
- **영향**:
  - slave 적용은 FK 검사 실패를 건너뜁니다 (`locator_sr.c:4799`). 그래서 R 이 부모 없는 c 를 넣고, X 가 적용될 때까지 slave 조회에서 부모 없는 자식이 보입니다. `ER_FK_INVALID` 로그도 남습니다.
  - 최종 상태는 수렴합니다. CASCADE/SET NULL 자식은 자식 키를 공유하므로 순서가 유지됩니다.
  - 영구적인 불일치 경로는 찾지 못했습니다.
- **수정 방향**: 다음 중 하나를 택합니다.
  - L108-L109 의 `LSA_LT` 조건을 빼서 `28fb4b7f23` 동작으로 돌아갑니다. ref == write 일 때는 범위 대기가 됩니다.
  - 또는 슬롯에 "현재 writer 가 아닌 가장 높은 referencer"를 따로 보관합니다.
  - 어느 쪽이든 위 스케줄을 `test_writeset` 케이스로 추가하기를 권합니다.
  - [log_applier_gate.cpp#L559-L561](https://github.com/CUBRID/cubrid/blob/3f60cb2ded1947d9f74b645eb534e22ac798bf02/src/transaction/applier/log_applier_gate.cpp#L559-L561) 의 "master keeps them at or below gap_lsa" 주석도 함께 맞춰야 합니다.
- **공유 질문 Q1 의 두 답이 달랐던 이유**:
  - depwait 리뷰어(opus)는 "가능"이라 답하고 위 스케줄을 냈습니다. settle 리뷰어(sonnet)는 독립 모델로 "보이는 쌍은 불가"라고 답했습니다.
  - settle 모델은 한 unit 이 같은 키에 WRITE 와 REF 를 동시에 갖는 경우를 만들지 않습니다. `F-04` 는 그 모델 밖에 있으므로 두 답은 모순이 아닙니다.
  - coordinator 재실행으로 `F-04` 를 확정했습니다.

---

## 3. delta 커밋별 검토 결과

| 커밋 | 내용 | 결과 | 근거 (담당) |
|---|---|---|---|
| `d44feca7cf`, `28fb4b7f23`, `78bad79ce5` | CBRD-28762: 의존 unit 하나만 기다림, gap 에 referencer 유지 | `F-04` (`78bad79ce5`). WRITE/WRITE 와 보이는 referencer 는 안전 | 모델 검사 1.8만 실행 WW 위반 0, gate 프로브 5만 실행 위반 0 (depwait, L4) |
| `aa619724d3` → `6a954415e6` → `202e19743c` | caught-up settle | 결함 없음 (`P3-12`: 테스트 없음) | 최종형은 상태 없는 타임스탬프 기준이라 앞선 형태의 static 상태와 헤더 무잠금 읽기 문제가 사라짐. lost-wakeup 스트레스 18만 회 lost=0, 음성 대조군 검출 (settle, L4) |
| `30dc2e6138` | OOM 을 restart 오류보다 먼저 검사 | 결함 없음 | 두 분기는 정리 동작이 같고 exit 라벨만 다름 (settle, L3) |
| `15164f68ea` | 단위 테스트 out 값 초기화 | 결함 없음 | 동작 변화 없음 |
| `efdeb6432d` | 테스트 훅 제거 | 결함 없음 | 엔진, TC 두 저장소(develop, `tc/pr-8052`)에서 `CUBRID_HA_TEST_` 참조 0건 (settle) |
| `f770c914ca` | 키 수집 실패 시 DML 실패 대신 commit-order fallback | 결함 없음 | 모든 수집 지점이 `er_clear()` 후 `wset_switch_to_commit_order` 를 부름. fallback 이면 키 목록을 비우고 sysop keyed 를 막음 (ha, L3) |
| `79c4ac0c37` + `upgrade/internal/cbrd27508.sql` | marker 를 PK 로 키잉 | 결함 없음 (`P3-9`) | 기본 설정에서 client/server 복제 키 선택이 같은 PK 로 맞음. 스크립트와 catalog 정의가 같음. 버전은 develop CBRD-28640 의 Workflow A 를 따름 (ha, merges, L3) |
| `221d5c727b` | CBRD-27800/28560 을 worker 로 이식 | 결함 없음 | recdes 반환은 LIFO 이고 연결 전 실패 시에만 반환. OOS 행 상태가 develop 단일 스레드 경로와 같음. 새 전역은 `thread_local` (ha, L3; `test_oos_repl_retry` 통과) |
| `8e0415ec75` | serial.c 중복 SERVER_MODE 가드 제거 | 결함 없음 | SA/SERVER `-Werror` syntax check 통과 (systems, L4) |
| `1f221d20f0` | trailing space/NUL 키 해시 공유 기대값 | 결함 없음 | develop CBRD-28060 `mht2str` 변경에 맞춘 것. 서로 다른 키가 같은 해시를 갖는 방향이라 거짓 의존만 늘어 안전. "같은 키가 다른 해시" 쌍은 읽기로 찾지 못함 (systems, L2) |
| `cb2fbf09f2`, `3f66667545` | 프로토타입 한 줄 맞춤 | 결함 없음 | indent diff 0 |
| `3f60cb2ded` | `desc_obj_to_disk ()` 복원 | 결함 없음 (`P3-10`, `P3-11`) | §3.1 |

### 3.1 되살린 `desc_obj_to_disk ()` (공유 질문 Q2)
- **복원 내용**:
  - `ac6dd56b81` (CBRD-27924) 이 지운 418줄과 복원된 416줄을 비교했습니다. `desc_keep_oos_stub` 주석 2줄만 다르고 함수 본문은 같습니다. ha, systems 두 리뷰어가 독립적으로 확인했습니다.
- **호출자와 빌드**:
  - 호출자는 `la_add_applied_tx_marker` 하나뿐입니다 (`log_applier.c:4667`, `:4673`).
  - `load_object.c` 는 `cubridsa`/`cubridcs`/`cubridcs_mc` 에만 들어갑니다.
  - 세 모드 모두 `-Werror` syntax check 를 통과했고, coordinator 빌드도 통과했습니다.
- **마커 레코드의 정확성**:
  - 마커 클래스 `_db_ha_applied_tx_marker` 의 열은 BIGINT, BIGINT, INTEGER, VARCHAR(4096) 입니다.
  - OOS stub 분기(`oos_stub_valid` NULL), NUMERIC serial 분기, LOB 분기 모두 마커에서는 도달하지 않습니다.
  - develop 이 이 함수를 지운 이유(compactdb 경로의 OOS 배치 누락)는 마커와 무관합니다. 그래서 마커에는 올바른 `REC_HOME` 레코드를 만듭니다.
- **유지보수 위험 (결함 아님)**:
  - record 레이아웃의 세 번째 사본이 다시 생겼습니다. 서버 transformer, `tf_mem_to_disk` 에 이은 것입니다.
  - 단일 호출자가 4열짜리 catalog 표 하나뿐인데, develop 에 레이아웃 변경이 들어올 때 이 사본은 따라가지 않습니다.
  - 권고는 셋입니다: 헤더 주석에 유일한 호출자 명시, 마커 레코드 왕복 단위 테스트, 또는 장기적으로 OOS 를 아는 기존 경로로 마커 행을 만들기.

### 3.2 develop 병합 15개
- 충돌 해결이 있는 11개를 develop 쪽 변경과 대조했고 문제를 찾지 못했습니다. merges 리뷰어 판정입니다.
- **오류 번호**: `ER_LOG_2PC_PREPARED_ONLY_END` -1443(develop), `ER_HA_WRITESET_KEY_BUILD_FAILED` -1444(PR), `ER_LAST_ERROR` -1445 입니다. en/ko msg 가 일치합니다.
- **시스템 파라미터**: 419개 enum 과 `prm_Def[]` 가 순서대로 일치합니다.
- **기타 충돌 검사**: `LOG_DUMMY_WSET_LABEL = 54`, show 문, catalog 클래스(PR 3개 + develop sensitivity label 4개) 모두 충돌이 없습니다.
- **develop 최신 tip**: `c05ce4ca03` 과의 `git merge-tree` 결과 충돌이 없습니다.
- **develop 에만 있던 줄**: develop 이 추가했는데 head `log_applier.c` 에 없는 187줄은 모두 per-worker 구조로 바뀐 단일 스레드 전역이나 bridge 입니다.

---

## 4. 비차단 사항 (P3/관찰)

| ID | 내용 | 위치 | 출처 |
|---|---|---|---|
| `P3-8` | 수동 테스트 스크립트가 병합으로 없어진 `upgrade/v1_to_v2.sql` 을 읽어 `FileNotFoundError` 가 납니다. CI 에는 등록되지 않은 스크립트입니다 | [test_marker_stream_id.py#L132-L143](https://github.com/CUBRID/cubrid/blob/3f60cb2ded1947d9f74b645eb534e22ac798bf02/unit_tests/log_applier/test_marker_stream_id.py#L132-L143) | merges (`f25d980a0e` 병합에서 생김; coordinator 가 경로 부재 확인) |
| `P3-9` | 헤더 "System metadata version 1 to 2." 는 develop 의 release 번호 체계로 바뀐 뒤로 맞지 않습니다. internal script 로 표기하고, release 때 versioned script 로 접어야 합니다 | [cbrd27508.sql#L17](https://github.com/CUBRID/cubrid/blob/3f60cb2ded1947d9f74b645eb534e22ac798bf02/upgrade/internal/cbrd27508.sql#L17) | ha, merges |
| `P3-10` | `put_attributes ()` 가 `void` 라서, bound-bit malloc 실패나 fixed 크기 불일치가 나도 `desc_obj_to_disk` 는 `NO_ERROR` 와 잘린 레코드를 돌려줍니다. 마커에서는 사실상 도달하지 않으며, 직전 승인 시점부터 있던 코드입니다 | [load_object.c#L551](https://github.com/CUBRID/cubrid/blob/3f60cb2ded1947d9f74b645eb534e22ac798bf02/src/loaddb/load_object.c#L551), [#L687](https://github.com/CUBRID/cubrid/blob/3f60cb2ded1947d9f74b645eb534e22ac798bf02/src/loaddb/load_object.c#L687) | ha, systems |
| `P3-11` | 복원본의 `desc_keep_oos_stub ()` 주석과 `load_object.h` 의 `DESC_OOS_KEEP_STUB`/`oos_stubs` 주석이 develop 쪽("server rewrites the row") 문구로 남아 있습니다. §3.1 의 유지보수 권고도 여기에 포함됩니다 | `load_object.c:129-130`, `load_object.h` | systems |
| `P3-12` | caught-up settle(`LA_CAUGHT_UP_SETTLE_MSECS`, `la_task_queue_set_caught_up`)을 다루는 단위 테스트가 없습니다. 세 번 고친 기준이 다시 바뀌어도 CI 가 잡지 못합니다 | `log_applier.c:12033`, `unit_tests/log_applier/` | settle |
| 관찰 | settle 때문에 고립된 트랜잭션은 약 10ms 늦게 보입니다. 10ms 보다 촘촘한 trickle 에서는 commit interval 단위로 보입니다(측정 p50 504ms, interval 1000ms 기준). 의도한 trade-off 이고 상한이 있습니다 | | settle (L4) |
| 관찰 | 오래된 주석: `log_applier.c:11325` "runs after them" (sysop fragment 는 이제 마지막 fragment 만 기다림), `language_support.c` ~4720 과 `test_writeset.cpp:1130` 의 mht2str 설명 (CBRD-28060 뒤 맞지 않음) | | depwait, merges |

직전 리포트의 `P3-1`(DOMAIN_OVERFLOW 에서 REF 생략)은 그대로 남아 있습니다. `f770c914ca` 는 이 부분을 바꾸지 않았습니다.

---

## 5. 미검증 위험 (병합 차단 아님)

| ID | 내용 | 상태 | 가장 싼 확인 방법 |
|---|---|---|---|
| `U-11` | postpone 이 있는 commit 은 COMMIT_WITH_POSTPONE 에서 먼저 보입니다 (`log_manager.c:8973-8975`). 그래서 자식이 부모보다 낮은 LSA 로 commit 하면 어떤 라벨도 순서를 잡지 못할 수 있습니다 | 소스만 봄. delta 이전부터 있었고 develop `3ccf8d3519` 로 좁혀짐 | postpone 을 가진 부모 INSERT 와 자식 INSERT 를 끼워 넣는 HA 2노드 시험 |
| `U-12` | REF unit 이 append 와 게시 사이에 오래 멈추면 그 사이 probe 한 뒤 writer 의 exact 라벨이 그 REF 를 덮지 못합니다 | settle 모델에서 관찰. depwait 는 잠금 논증으로 의미상 무해하다고 봄(L3) | delayed-REF-publish 스케줄을 `test_writeset` 에 추가 |
| `U-13` | `lang_uca_weight_key` 가 `backwards="on"` (fr 계열) 레벨 2 를 무시합니다. 같은 키가 다른 해시를 가질 가능성 | 읽기로는 같은 키 동일 해시. 실행하지 않음 | `utf8_fr_exp_ai_ci` 로 해시와 비교 함수 대조 케이스 |
| `U-14` | 기본 파라미터(`ha_enable_replication_option` 미설정)로 marker 가 서버 복제 키 검사를 통과하는 종단 확인 | 소스 L3. 단위 테스트는 서버 검사를 지나지 않음 | 병렬 applylogdb HA 회귀(hornetmj 가 요청한 QA HA 회귀와 같은 범주) |

---

## 6. 검증 기록

| 검사 | 명령 / 환경 | 결과 |
|---|---|---|
| 빌드 | `cmake --preset debug_gcc -DUNIT_TEST_LOG_APPLIER=ON -DUNIT_TEST_LOG_WRITESET=ON -DUNIT_TEST_OOS=ON` 후 `cmake --build build_preset_debug_gcc --target cubrid cubridcs cubridsa test_log_applier test_log_applier_marker test_log_applier_allocation_fault test_writeset test_oos_repl_retry` | 엔진 3개 성공. 단위 테스트의 Catch2 v2 헤더는 호스트 glibc(`MINSIGSTKSZ` 비-constexpr)와 맞지 않아 실패. 빌드 디렉터리 사본만 `sigStackSize = 65536` 으로 고쳐 재빌드했고 exit 0. 환경 문제이며 PR 결함 아님 |
| 단위 테스트 | `ctest --test-dir build_preset_debug_gcc --no-tests=error -R 'test_log_applier\|test_oos_repl_retry'` | 4/4 통과 |
| 단위 테스트 | `bin/test_writeset '[writeset]'` | 43 케이스 5,637 assertions 통과. 호스트에 없는 일부 collation 케이스(`utf8_es_cs` 등)는 "not loaded" 로 건너뜀. `[stress]`/`[benchmark]` 는 실행하지 않음 |
| `F-03` 재현 | 실제 `libcubridcs.so` 에 링크한 프로브 (§2) | 재현됨 |
| `F-04` 재현 | 실제 writeset ordering 소스 모델 검사 재실행 (§2) | 재현됨 |
| syntax check | `load_object.c` (SA/CS/CS_MC), `serial.c` (SA/SERVER), `-Werror` | 통과 (systems) |
| GNU indent | `.github/workflows/codestyle.sh` 플래그로 변경 파일 5개 | diff 0 (systems) |
| 충돌 검사 | error code/msg, prm, bison 충돌 수, `git merge-tree` 로 develop tip | 충돌 없음. bison 은 PR 이 +3 S/R, +5 R/R 을 더하고 병합 전후가 같음 (merges) |
| CI (참고) | PR head `3f60cb2ded` 의 `gha-ci` | build, medium, sql 통과. shell, sql_by_cci 실패 (원인 분석은 이 리뷰 범위 밖) |

### 검토 범위와 한계
- 리뷰어 5명이 각자 담당 커밋을 모두 맡았습니다. 담당은 §3 표와 [coverage](#7-coverage) 를 보십시오.
  - ha: coverage `partial`. 실행 프로브 없이 소스만 봤습니다.
  - merges: coverage `partial`. 일부 unit test hunk 는 줄 단위로 읽지 않았습니다.
  - systems: coverage `partial`. 해시와 비교 함수의 일치는 프로브만 준비하고 실행하지 않았습니다.
  - depwait: coverage `complete`. 단 restart 는 소스 논증만 했습니다.
  - settle: coverage `complete`.
- DB 서버를 띄우는 실행(Level 5)과 HA 2노드 시험은 하지 않았습니다.
- 이번 리뷰는 delta 범위만 다룹니다. PR 전체의 이전 범위는 직전 두 리포트가 다뤘습니다. 다만 `F-03` 처럼 delta 를 따라가다 만난 이전 코드의 결함은 포함했습니다.

---

## 7. Coverage

| 영역 / 불변식 | 담당 (모델) | 경로 | 근거 수준 | 결과 |
|---|---|---|---|---|
| CBRD-28762 의존 순서 (WW/WR/RW, gap, 전이성, fallback) | depwait (opus) | `writeset_order*`, `writeset_history*`, `log_applier_gate*`, `log_applier_pending.cpp`, `log_applier_wset_label*` | L4 | `F-04` |
| caught-up settle, 동기화, OOM 순서, 훅 제거 | settle (sonnet) | `log_applier.c` 메인 루프, `log_applier_coordinator/task_queue/result_queue/worker.cpp` | L4 | 결함 없음, `P3-12` |
| 키 수집 fallback, marker PK, 업그레이드, CBRD-27800/28560 이식 | ha (opus) | `locator_sr.c`, `writeset*.cpp`, `replication.c`, `serial.c`, catalog, `upgrade/`, `log_applier.c` | L3 | 결함 없음, `P3-9`, `P3-10` |
| `desc_obj_to_disk` 복원, serial 가드, 해시 기대값, 포맷 | systems (sonnet) | `load_object.*`, `serial.c`, `writeset_key_hash.cpp`, `test_writeset.cpp` | L2–L4 | `F-03` 제기, `P3-10`, `P3-11` |
| develop 병합 충돌 해결, 의미상 병합, 번호 충돌 | merges (sonnet) | 병합 15개의 `--cc`, `error_code.h`, msg, prm, grammar, catalog | L2–L4 | 결함 없음, `P3-8`, `P3-9` |
| 공유 질문 Q1 (CBRD-28762 이후 충돌 task 역전 가능?) | depwait (opus) / settle (sonnet) | | L4 / L4(모델) | 가능 (`F-04`). settle 모델은 self-REF 를 만들지 않음 |
| 공유 질문 Q2 (`desc_obj_to_disk` 가 마커에 올바른가) | systems (sonnet) / ha (opus) | | L3 / L3 | 두 답 모두 올바름 |
| 빌드·단위 테스트·재현 | coordinator | `build_preset_debug_gcc` | L4 | §6 |

### 예산
- **모드**: bounded (명시 예산 없음). 하드 캡은 강제하지 않았습니다.
- **구성**: 리뷰어 5명, 각자 약 60분 목표.
- **측정치**: 하네스가 보고한 subagent 토큰은 ha 244k, merges 125k, systems 331k, depwait 299k, settle 341k 입니다(합계 약 1.34M). coordinator 사용량은 측정하지 못했습니다.
- **목표 초과**: depwait 약 75분, settle 약 70분으로 목표를 넘었습니다.
- **재시도**: 없습니다.

---

## 8. 후속 검토 조건
1. `F-03` 수정 확인 (필수): `values[3]` 정리, 그리고 가능하면 단위 테스트.
2. `F-04` 수정 확인 (권고): 조건 제거 또는 별도 referencer 보관. `test_writeset` 에 위 스케줄 추가. 수정 뒤 depwait 프로브(`probe_mc`)의 hidden 위반이 0 인지 확인.
3. 새 head 에서 바뀐 경로와 그 호출부만 다시 보면 됩니다. 나머지 판정은 이 보고서를 따릅니다.
