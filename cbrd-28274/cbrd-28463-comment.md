이 이슈의 결과를 release/11.4 `d2048f7c` debug에서 다른 스크립트로 다시 확인했습니다.

- 재현 순서: `CHAR(2048)` ×10 행 → DROP → vacuum → `ALTER TABLE t CHANGE v v BIGINT` → REORGANIZE → `kill -9`
- CHANGE 뒤 HOME 행은 flags 0x1, INSID=3(`MVCCID_ALL_VISIBLE`)입니다.
- 복구 뒤 INSID=11이고 checkdb exit 254입니다(`Found not vacuumed HEAP record ... insert_id=11, ... oldest_mvcc_id=14`).

본문의 "guava(develop): 넣지 않음" 은 보완이 필요해 보입니다. develop `09a34bf50c` debug에서도 같은 결과가 납니다. 전제 행은 `ALTER ... CHANGE` 대신 SA `compactdb` 로 만듭니다.

- SA `compactdb` 는 OOS 배치와 bigone 거부 검사를 거치지 않습니다(CBRD-27924). 그래서 lazy default로 ADD한 큰 컬럼이 있는 사용자 행을 `REC_BIGONE` 으로 다시 씁니다(flags 0x7, INSID=3).
- 그 행에 `ALTER TABLE t CHANGE v v BIGINT` 를 하면 OOS를 쓰는 HOME 행이 되고 INSID 플래그가 남습니다(flags 0x9, INSID=3).
- REORGANIZE, vacuum 대기, `kill -9` 뒤 INSID=8이 되고 checkdb exit 254입니다(`insert_id=8, ... oldest_mvcc_id=11`).

develop은 재분배가 모든 행을 `heap_prepare_oos_record` 로 다시 만듭니다. 이 함수가 원래 MVCC 머리를 그대로 복사하므로, CHANGE 없이도 compactdb가 만든 `REC_BIGONE` 행이 줄어들며 같은 INSID 플래그를 남깁니다. 같은 경우 DELID 플래그도 남아 redo assert(`heap_rv_mvcc_redo_insert`)로 재시작이 실패합니다. 이 DELID 쪽 문제는 전제 경로가 같아서 [CBRD-27924 댓글](https://jira.cubrid.org/browse/CBRD-27924?focusedCommentId=4780102&page=com.atlassian.jira.plugin.system.issuetabpanels:comment-tabpanel#comment-4780102)로 정리했습니다.

develop의 전제 조건은 CBRD-27924 수정(PR #8845)으로 SA compactdb가 사용자 `REC_BIGONE` 을 쓰지 않게 되면 사라집니다. 그래서 develop을 Affects Version에 넣을지는 그 수정과 함께 판단하면 될 것 같습니다.

재현 근거:

- 보고서: [r2-d2b-verification.md](https://github.com/vimkim/my-cubrid-docs/blob/d63549a7/cbrd-28274/r2-d2b-verification.md)
- 스크립트·출력: [wt1109-evidence](https://github.com/vimkim/my-cubrid-docs/tree/d63549a7/cbrd-28274/wt1109-evidence)
  - 11.4: `out/r114_d/`
  - develop: `out/dev_d2_compact_change/`
