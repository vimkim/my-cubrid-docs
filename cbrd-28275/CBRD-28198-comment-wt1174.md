develop `09a34bf50c`(debug 빌드)에서 재현하다가 이 이슈 본문에 없는 사실 두 가지를 확인해서 덧붙입니다.

**1. 서버가 비정상 종료되지 않아도 재현됩니다.**

- 절차: XA 브랜치(JDBC `CUBRIDXADataSource`)에서 DELETE·UPDATE·INSERT를 하고 prepare만 합니다. 그다음 `cubrid server stop`으로 서버를 정상 종료하고 `cubrid checkdb -S <db>`를 실행합니다. 정상 종료 뒤에도 브랜치는 in-doubt로 남습니다(`tranlist`: `1(2PC1)`). standalone 부팅은 `--skip-vacuum` 없이는 늘 `xvacuum ()`을 돌기 때문에 `csql -S`, `checkdb -S` 등 어떤 standalone 유틸리티로 열어도 같습니다.
- debug: `checkdb -S`가 exit 254로 끝납니다. `vacuum.c:3721 vacuum_process_log_block: Assertion '0' failed`가 나고, 이때 in-doubt MVCCID 5, threshold 5, `rcvindex=83`(`RVBT_MVCC_INSERT_OBJECT`)입니다.
- release 에뮬레이션(debug 빌드에서 gdb로 `#if !NDEBUG` 검사 하나만 건너뜀): DELETE 행의 키를 PK와 보조 인덱스에서 `btree_vacuum_object`가 지웁니다.
- 대조군: standalone 부팅만 빼고 같은 절차를 돌리면 rollback 전후 조회가 일치하고 `checkdb -C`가 0으로 끝납니다.

**2. DELETE 키만이 아니라 in-doubt INSERT·UPDATE가 넣은 키의 insert MVCCID도 지워집니다.**

- 같은 standalone vacuum에서 `btree_vacuum_insert_mvccid`가 insert MVCCID 5인 키(INSERT한 행, UPDATE의 새 키)의 MVCCID를 지웁니다. 아직 결정되지 않은 키가 모두에게 보이는 키로 바뀝니다.
- 그 뒤 서버를 기동하고 `xa_recover`, `xa_rollback`을 하면 서버가 abort합니다(release 에뮬레이션, debug assert). 스택은 `btree_find_oid_does_mvcc_info_match` ← `btree_find_oid_from_leaf` ← `btree_key_delete_remove_object` ← `btree_undo_insert_object` ← `log_rollback` ← `xtran_server_abort`이고, 클라이언트에는 `XAException`이 돌아옵니다. 자동 재시작 뒤에는 `SELECT ... ORDER BY a`(PK 인덱스 스캔)가 `scan_next_index_lookup_heap` assert로 서버를 다시 멈춥니다.
- 반대로 rollback 대신 commit 하면 조회가 일치하고 `checkdb -S`도 정상입니다. 힙 레코드와 OOS chain은 회수되지 않았습니다(`vacuum_heap_record` 호출 0회).

**증거**

- 요약: [wt1174-preexisting-concerns.md](https://github.com/vimkim/my-cubrid-docs/blob/1588a08ec69834097dcf7b63ec6f560e66146ef5/cbrd-28275/wt1174-preexisting-concerns.md)
- 재현 스크립트, XA 클라이언트, gdb 스크립트, 실행 로그, core 스택: [wt1174-evidence/xa](https://github.com/vimkim/my-cubrid-docs/tree/1588a08ec69834097dcf7b63ec6f560e66146ef5/cbrd-28275/wt1174-evidence/xa)
  - debug assert: `run1/sa_checkdb.out`, `run1/sa_vacuum_gdb.out`
  - release 에뮬레이션의 B-tree vacuum 호출: `run1/sa_vacuum_release_emul_gdb.out`
  - rollback과 조회 abort 스택: `run1/coredump/`
  - 대조군: `control/`, commit 변형: `run2/`
