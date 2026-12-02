**SA compactdb가 만든 사용자 `REC_BIGONE` 행을 파티션 재분배하면, 직후 비정상 종료 시 복구가 실패한다 (develop, CBRD-28274 리뷰 후속)**

CBRD-28274(PR #8690) 리뷰에서 나온 develop 쪽 의심(R-2)을 재현해 확인했습니다. 이 이슈의 SA compact 경로가 유일한 전제 조건이라, 새 이슈 대신 여기에 영향을 추가합니다.

### 현상

develop의 `redistribute_partition_data`(REORGANIZE/COALESCE/REMOVE PARTITIONING)는 모든 행을 `heap_prepare_oos_record` 로 다시 배치하고, 원래 행의 MVCC 머리를 그대로 복사합니다.
- 원래 행이 `REC_BIGONE` 이면 머리에 overflow 전용 플래그 두 개가 있습니다. INSID 플래그(vacuum 뒤 값은 `MVCCID_ALL_VISIBLE`)와 DELID 플래그(값 NULL)입니다.
- 행이 OOS로 줄어 HOME 레코드가 되면 이 플래그가 그대로 남습니다.
- 삽입 로그(`RVHF_MVCC_INSERT`)에는 플래그만 남고 INSID·DELID 값은 없습니다.
- 그래서 재분배 커밋 직후, 체크포인트 전에 비정상 종료하면 redo(`heap_rv_mvcc_redo_insert`)가 실행 중과 다른 머리를 만듭니다.

코드 위치(develop `09a34bf50c`):
- 재분배: [locator_sr.c:15355](https://github.com/CUBRID/cubrid/blob/09a34bf50ca317cba348ee11144a18094b6ddddf/src/transaction/locator_sr.c#L15355)
- 머리 복사: [heap_file.c:15154-15162](https://github.com/CUBRID/cubrid/blob/09a34bf50ca317cba348ee11144a18094b6ddddf/src/storage/heap_file.c#L15154-L15162)
- redo: [heap_file.c:23412-23476](https://github.com/CUBRID/cubrid/blob/09a34bf50ca317cba348ee11144a18094b6ddddf/src/storage/heap_file.c#L23412-L23476)

### 전제 경로: compactdb가 만든 사용자 REC_BIGONE

- develop의 일반 쓰기는 사용자 클래스 행을 `REC_BIGONE` 으로 쓰지 않습니다. 큰 값은 OOS로 옮기고, 그래도 크면 거부합니다. 확인한 경로와 결과는 다음과 같습니다.
  - INSERT, DROP COLUMN 뒤 재분배: 행이 HOME이라 문제없습니다.
  - `STORAGE FORCE_INLINE` 17,000B 값과 `BIT(140000)`: INSERT가 거부됩니다.
- SA `compactdb -S` 는 이 배치를 거치지 않습니다. 그래서 lazy default로 ADD한 큰 컬럼이 있는 행을 사용자 `REC_BIGONE` 으로 다시 씁니다(flags 0x7, INSID=3).
- CBRD-28536 조사에서도 사용자 테이블의 남은 `REC_BIGONE` 경로는 SA compactdb뿐입니다.

재현(CS 모드, develop `09a34bf50c`):

```sql
create table t (id int, a varchar(100)) partition by range (id) (partition p0 values less than (100));
insert into t (id, a) select rownum, 'a' || rownum from db_class limit 5;
alter table t add column d varchar(30000) default '<압축되지 않는 임의 영숫자 21,000자>';   -- add_column_update_hard_default=no(기본값)
-- 서버 중지 후: cubrid compactdb -S -v <db> dba.t dba.t__p__p0
-- 서버 시작 후:
alter table t reorganize partition p0 into (partition q0 values less than (3), partition q1 values less than (100));
commit;
-- 직후 cub_server를 kill -9, 다시 cubrid server start
```

### 증상

- **debug 빌드**: 재시작할 때마다 실패해 DB를 열 수 없습니다(server start exit 1, `checkdb -S` exit 254).

  ```text
  heap_file.c:23454: heap_rv_mvcc_redo_insert: Assertion `!(record_flags & OR_MVCC_FLAG_VALID_DELID)' failed.
  ```
- **release 빌드**: 재시작은 되고 값과 건수도 같습니다(2/2). 그러나 볼륨에서 읽은 머리를 보면 `q1` 의 3행에 DELID 플래그와 초기화되지 않은 DELID 16777442(0x10000e2)가 남았습니다. redo가 머리를 초기화하지 않은 스택 구조체로 만들기 때문입니다.
  - 지금은 행이 보입니다. 하지만 코드상(`mvcc_satisfies_snapshot`) DB의 MVCCID가 그 값을 지나면 삭제된 행으로 판정되어 조회에서 사라집니다. 이 결과는 실행으로 확인하지 않았습니다.
- **INSID**: compactdb 행에 `ALTER ... CHANGE` 를 한 뒤 재분배하고, vacuum이 지난 뒤 비정상 종료합니다. 그러면 INSID가 재분배 트랜잭션 MVCCID로 복구되고, checkdb가 "Found not vacuumed HEAP record"(exit 254)를 보고합니다. 11.4의 같은 결과는 CBRD-28463입니다.
- 비정상 종료가 없으면 실행 중 UPDATE·DELETE와 checkdb는 정상입니다. 다만 디스크의 HOME 행에는 flags 0xb(INSID|DELID|HAS_OOS)가 남습니다.

재현 근거:
- 보고서: [r2-d2b-verification.md](https://github.com/vimkim/my-cubrid-docs/blob/d63549a7/cbrd-28274/r2-d2b-verification.md)
- 스크립트·출력·머리 덤프: [wt1109-evidence](https://github.com/vimkim/my-cubrid-docs/tree/d63549a7/cbrd-28274/wt1109-evidence)

### 수정 선례

같은 플래그를 지우는 코드가 이미 있습니다.
- develop `locator_update_force` 의 `UPDATE_INPLACE_OLD_MVCCID` 분기([locator_sr.c:7787-7815](https://github.com/CUBRID/cubrid/blob/09a34bf50ca317cba348ee11144a18094b6ddddf/src/transaction/locator_sr.c#L7787-L7815)): DELID가 유효하지 않으면 DELID 플래그를 지웁니다.
- release/11.4 PR #8690의 `locator_rebuild_record_in_latest_rep`([locator_sr.c:12708-12745](https://github.com/CUBRID/cubrid/blob/182431bea7e7af4b3d6f8d1f16dd7ac68bcda914/src/transaction/locator_sr.c#L12708-L12745)): 다시 만든 행에서 같은 DELID 플래그와, `MVCCID_ALL_VISIBLE` 인 INSID 플래그를 지웁니다.

### 확인 필요

CBRD-27924 수정(PR #8845)이 SA compactdb의 사용자 `REC_BIGONE` 생성 경로를 없애는지 확인해야 합니다. 없앤다면 위 재현 경로는 사라집니다. `heap_prepare_oos_record` 가 원래 머리를 그대로 믿는 문제는 방어 코드로 남길지 함께 판단하면 됩니다.
