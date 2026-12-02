# WT-1174: PR #8866 리뷰의 기존 결함 의심 2건 검증

- 대상: PR #8866(CBRD-28275) 리뷰가 남긴 미확인 기존 결함 의심 2건. 리뷰 시점 head는 `493b3fe976`.
- 검증 기준: develop `09a34bf50c`(CBRD-28259 #8839), probe worktree `~/gh/cb/CBRD-28275-probe`, preset `debug_gcc_nounit`
- 근거 자료: 이 파일 옆의 `wt1174-evidence/`

## 결론

| # | 의심 | 판정 | 기존 이슈 | 새 JIRA |
|---|---|---|---|---|
| 1 | non-MVCC eager 경로가 heap 데이터 페이지 WRITE를 쥔 채 heap header를 fix (latch 순서) | **확인됨**: `493b3fe976`에 있었다. develop은 이미 고쳤다 | [CBRD-28012](https://jira.cubrid.org/browse/CBRD-28012) (Resolved/Fixed, #8841, `db2840352a`) | 불필요 |
| 2 | SA vacuum이 prepared(in-doubt) 2PC 트랜잭션의 변경을 회수 | **확인됨**: B-tree 키에서 일어난다. 힙 레코드와 OOS chain은 안전하다 | [CBRD-28198](https://jira.cubrid.org/browse/CBRD-28198) (Open) | 불필요 (중복) |

## (1) latch 순서: `heap_oos_resolve_vfid` → `heap_oos_find_vfid(false)`

### 사이클 (`493b3fe976`)

- **A (eager DML)**: non-MVCC heap UPDATE/DELETE(`heap_update_home` 등의 `!is_mvcc_op` 분기)가 home 페이지 WRITE를 쥔다. relocation이면 forward 페이지도 쥔다. 이 상태에서 `heap_oos_delete_unreferenced` → `heap_oos_resolve_vfid` → `heap_oos_find_vfid(..., false)`로 간다. 그 안의 `heap_oos_find_vfid_internal`이 header를 `pgbuf_fix(READ, PGBUF_UNCONDITIONAL_LATCH)`로 잡는다. ordered fix가 아니므로 순서 보호도 없다.
- **B (페이지 할당)**: `heap_alloc_new_pages`(develop `heap_file.c:34263`)가 header를 `pgbuf_ordered_fix(WRITE)`로 잡는다. 그다음 마지막 페이지를 `last_pg_watcher`로 WRITE ordered fix 한다. HDR → NORMAL은 순방향이므로 조건 없이 기다린다.
- A가 마지막 페이지를 쥐고 있으면 A는 header를, B는 그 페이지를 기다린다. page latch에는 deadlock 탐지가 없다. READ 요청도 대기 중인 writer 뒤에 줄을 서므로(writer-fair) 모드 호환성으로는 풀리지 않는다. `heap_remove_page_on_vacuum`도 header를 먼저 잡고 데이터 페이지를 잡는 같은 순서를 쓴다(`heap_file.c:3654`, header ordered fix 다음에 prev/next 페이지).

### 재현 근거

- CBRD-28012는 이 사이클을 재현하는 단위 테스트 `OosVacuumHeapSeamServer.EagerIntentDoesNotWaitForAHeaderHeldByAPageAllocator`를 추가했다. 다른 스레드가 header를 쥐고 테스트 스레드의 heap 페이지를 기다리게 만든다. 예전 header 조회를 되돌린 mutation에서는 이 테스트가 `the eager path latched the heap header while it held a heap page`로 실패했다(`~/gh/my-cubrid-jira/CBRD-28012/evidence/ctest-mutation-base-lookup.log:80-88`).
- 이번에는 실서버 gdb 재현을 하지 않았다. 위 테스트가 같은 사이클을 결정적으로 재현하고, develop에서는 이미 고쳐졌기 때문이다.

### develop 현황

- `heap_oos_delete_unreferenced`(`heap_oos.cpp:1073`)는 이제 페이지를 fix하지 않는다. `oos_log_heap_reclaim_intent`(`oos_file.cpp:4043`)로 HFID만 담은 postpone을 남긴다. OOS VFID는 commit postpone(`oos_rv_reclaim_on_postpone` → `oos_resolve_intent_vfid`, `oos_file.cpp:4204`)이 heap 페이지 없이 찾는다.
- develop에서 header를 잡는 다른 호출자도 점검했다.
  - `vacuum_heap_prepare_oos_vfid`(`vacuum.c:2365`)는 nowait를 먼저 시도한다. 실패하면 heap 페이지를 놓은 뒤에 기다린다.
  - `oos_reclaim_notified_chains`(`oos_file.cpp:4520`)는 페이지를 쥐지 않는다.
  - `heap_oos_insert_serialized_values`/`locator_oos_insert_force`(docreate=true)는 heap insert/update 전에 locator에서 호출된다. 이때 heap 페이지는 없다.
  - `heap_oos_remove_file`, `xfile_apply_tde_to_class_files`, `btsort_get_num_data_sectors`, `xoos_get_stats_by_class_oid`, `heap_oos_next_scan`은 데이터 페이지를 쥐지 않는다.
- 남은 경우: 숨은 서버 파라미터 `no_logging=yes`이면 `log_append_postpone`이 postpone을 바로 실행한다(`log_manager.c:3018`). 그러면 호출자의 latch 아래에서 header를 찾는다. CBRD-28012 커밋 메시지가 이 동작을 명시했다. 숨은 테스트용 파라미터이고 복구도 포기하는 모드라서 별도 결함으로 보지 않았다.

## (2) SA vacuum과 in-doubt 2PC

### 코드 판단

- 재시작 복구는 in-doubt 트랜잭션의 MVCCID를 활성으로 되돌린다(CBRD-27079). `log_2pc_restore_mvccid_from_locks`(`log_2pc.c:1639`)가 MVCCID를 복원한다. `log_recovery_2pc_reactivate_mvccids`(`log_recovery.c:3329`)와 `mvcctable::rv_reactivate_mvccid`가 `m_current_status_lowest_active_mvccid`를 낮춘다. 이어서 `vacuum_data_load_and_recover`(`vacuum.c:4685`)가 `update_global_oldest_visible`을 부른다. 그래서 SA vacuum의 threshold는 in-doubt MVCCID 이하가 된다. 의심한 "MVCCID를 활성으로 보지 않음" 자체는 develop에서 사실이 아니다.
- 하지만 `xvacuum`(SA, `vacuum.c:990`)은 모든 vacuum 블록과 로그 헤더의 partial block을 처리한다. 서버 master는 `newest_mvccid < oldest_visible`을 확인한다(`vacuum.c:3420`). SA에는 이 확인이 없다.
- `vacuum_process_log_block`에서 힙 레코드는 `mvcc_satisfies_vacuum(threshold)`로 다시 걸러지므로 안전하다. B-tree 레코드(`RVBT_MVCC_DELETE_OBJECT`, `RVBT_MVCC_INSERT_OBJECT`)는 걸러지지 않는다. 그래서 `btree_vacuum_object`와 `btree_vacuum_insert_mvccid`가 in-doubt MVCCID에도 실행된다.
- debug 빌드에서만 `vacuum.c:3716-3724`의 검사(`#if !NDEBUG`)가 이 상황을 잡고 `assert (0)`으로 멈춘다.
- SA 부팅은 `--skip-vacuum`이 없으면 항상 `xvacuum`을 돈다(`boot_sr.c:2719`). `csql -S`, `checkdb -S` 등이 모두 해당한다.
- OOS: MVCC UPDATE가 버린 chain은 `RVOOS_UPDATE_DROP_POSTPONE`으로 기록되고 commit 뒤에만 vacuum에 넘어간다. in-doubt 트랜잭션은 commit 전이므로 SA vacuum이 회수하지 않는다. 실행 결과에서도 `vacuum_heap_record` 호출은 0회였다.

### 재현 (develop `09a34bf50c`, debug)

스크립트: `wt1174-evidence/xa/repro.sh`, XA 클라이언트: `XaProbe.java` (JDBC `CUBRIDXADataSource`)

1. `t(a int primary key, b int, c varchar)`와 인덱스 `t_b`를 만들고, 40 KB 값(OOS)이 든 행 4개를 넣는다.
2. XA 브랜치에서 `delete a=1`, `update a=2 (b, c)`, `insert a=5`를 하고 prepare 한다. 결정하지 않는다. `tranlist`에 `1(2PC1)`이 보인다.
3. `cubrid server stop`으로 **정상 종료**한다. CBRD-28198은 `kill -9`를 썼다. 정상 종료로도 일어나는 것을 이번에 확인했다.
4. `cubrid checkdb -S xadb`를 실행한다.
   - **exit 254**: `vacuum.c:3721: vacuum_process_log_block: Assertion '0' failed` (`run1/sa_checkdb.out`)
   - gdb: in-doubt MVCCID=5, `global_oldest_visible`=5, `mvcc_next_id`=6. 걸린 레코드는 `rcvindex=83`(`RVBT_MVCC_INSERT_OBJECT`), mvccid=5, `sa_partial=1`이다(`run1/sa_vacuum_gdb.out`).
5. release 빌드를 흉내 냈다. gdb로 `#if !NDEBUG` 검사 하나만 건너뛰었다(`sa_vacuum_release_emul.gdb`, `run1/sa_vacuum_release_emul_gdb.out`).
   - `btree_vacuum_object`가 delete_mvccid=5로 a=1(OID 0|4737|1)의 키를 PK(0|4800)와 `t_b`(0|4672) 양쪽에서 물리적으로 지웠다. a=2의 예전 키도 지웠다.
   - `btree_vacuum_insert_mvccid`가 insert_mvccid=5인 키(a=5, a=2의 새 키)의 insert MVCCID를 지웠다.
   - 이어진 checkdb 단계에서 `vacuum_check_not_vacuumed_rec_header` assert가 났다(`vacuum.c:7916`).
6. 서버를 기동하고 XA recover → **rollback**을 했다. 서버가 abort했다(`run1/coredump/cub_server_20261203045635.256.coredump`).
   스택: `btree_find_oid_does_mvcc_info_match` assert ← `btree_find_oid_from_leaf` ← `btree_key_delete_remove_object` ← `btree_undo_insert_object` ← `log_rollback` ← `xtran_server_abort`. 클라이언트에는 `XAException`이 돌아왔다.
7. 자동 재시작 뒤 `select a, b, length(c) from t order by a`를 실행하자 서버가 다시 abort했다. 스택은 `scan_next_index_lookup_heap` assert였다(`run1/coredump/cub_server_20261203045720.579.coredump`). 인덱스와 힙이 어긋났다.

대조군(`control/`): 같은 절차에서 3과 6 사이의 SA 부팅만 뺐다. 결정 전/후 select 3종이 모두 4행으로 일치했다. XA rollback은 성공했고, `checkdb -C`는 exit 0이었다. 새 core도 없다.

commit 변형(`run2/`): SA vacuum(release 흉내) 뒤 XA **commit**을 했다. select 3종이 일치했고, 이후 `checkdb -S`도 정상 종료했다. commit 경로에서는 남는 손상(누수 포함)을 관찰하지 못했다.

### 중복 확인

`cubrid-jira-dup candidate-find --no-recency` 결과: 20건, `complete=true`, `index.complete=true`, synced_at `2026-12-02T20:00:08Z`, 오류 없음. 원본 결과는 `wt1174-evidence/jira-dup-concern2.json`이다.

| 이슈 | 상태 | 판정 | 비교 |
|---|---|---|---|
| [CBRD-28198](https://jira.cubrid.org/browse/CBRD-28198) Standalone boot removes the index key of a row that an in-doubt 2PC transaction deleted | Open | **중복** | 원인 설명(SA `xvacuum`이 블록 MVCCID를 확인하지 않음, 인덱스 레코드를 거르지 않음, debug 검사)과 경로가 같다. release에서 rollback이 -407/-96 뒤 성공으로 돌아오고 PK가 중복되는 것까지 보고했다 |
| [CBRD-28263](https://jira.cubrid.org/browse/CBRD-28263) | Open | 관련 | 11.4 이하의 서버 모드 판이다. in-doubt MVCCID가 재활성화되지 않아 힙과 키를 모두 지운다. develop은 CBRD-27079로 막혔다 |
| [CBRD-28199](https://jira.cubrid.org/browse/CBRD-28199) | Open | 관련 | 같은 조건에서 SA 클라이언트가 종료할 때 SIGSEGV/assert가 나는 결함이다(tran_index 2) |
| [CBRD-27079](https://jira.cubrid.org/browse/CBRD-27079) | Resolved | 관련 | 재시작 뒤 in-doubt MVCCID를 재활성화하는 수정이다. 서버 모드만 막는다 |

CBRD-28198에 아직 없는 내용 (게시는 사람이 결정한다):

- 서버 crash 없이 `cubrid server stop` 정상 종료만으로도 재현된다. 정상 종료 뒤에도 in-doubt 2PC는 loose end로 남는다.
- DELETE 키 삭제 외에 `btree_vacuum_insert_mvccid`가 in-doubt INSERT/UPDATE 키의 insert MVCCID도 지운다. 그 뒤 rollback은 debug에서 `btree_undo_insert_object` 경로의 assert로 서버를 멈춘다.
- `checkdb -S`도 같은 경로로 부팅 중에 vacuum을 돈다.

## 부수 발견

- develop `09a34bf50c`의 `debug_gcc` preset 빌드가 실패한다. `unit_tests/oos/test_oos_vacuum_server.cpp:1243`과 `test_oos_real_vacuum_server.cpp:1048,1096,1431`이 `heap_alloc_new_pages`를 예전 시그니처로 부른다. CBRD-27761(#8251)이 인자 `cubstorage::bestspace *`를 추가했다. 그래서 이번 probe는 `debug_gcc_nounit`으로 빌드했다. 빌드 로그는 `wt1174-evidence/build-debug_gcc-unit-fail.log`에 있다.

## 정리 상태

- probe worktree `~/gh/cb/CBRD-28275-probe`(branch `CBRD-28275-probe`)와 DB `xadb`는 남겨 두었다. 서버와 브로커는 중지했다.
- 외부 게시(JIRA 생성/댓글/링크)는 하지 않았다.
