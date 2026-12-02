# [OOS] 파티션 재분배가 REC_BIGONE 행의 MVCC 머리를 그대로 옮겨, 비정상 종료 뒤 복구가 assert로 멈추거나 행에 쓰레기 DELID가 남는다

**한 줄 요약**: CBRD-28274(PR #8690) 리뷰에서 나온 develop 쪽 의심(R-2)을 재현으로 확인했다. 재분배(REORGANIZE/COALESCE/REMOVE PARTITIONING)가 사용자 `REC_BIGONE` 행을 OOS로 다시 배치해 HOME 레코드로 줄일 때 overflow 전용 MVCC 플래그를 그대로 남긴다. 그래서 직후 비정상 종료하면 debug 빌드는 재시작마다 assert로 죽고, release 빌드는 행에 쓰레기 DELID를 남긴다.

## Issue Triage

**이슈 수행 목적**: 재분배된 행이 실행 중 페이지와 같은 MVCC 머리로 복구되게 한다. 비정상 종료 뒤 재시작이 성공하고, 복구된 행에 의미 없는 DELID나 vacuum이 다시 보지 않는 INSID가 남지 않아야 한다.

**이슈 수행 이유**: develop의 `redistribute_partition_data` 는 모든 행을 `heap_prepare_oos_record` 로 다시 배치한다. 이 함수는 원래 행의 MVCC 머리를 그대로 복사한다. `REC_BIGONE` 머리에는 언제나 INSID 플래그(vacuum 뒤 값은 `MVCCID_ALL_VISIBLE`)와 DELID 플래그(값 NULL)가 있다. 행이 OOS로 줄어 HOME 레코드가 되면 이 두 플래그가 HOME 레코드에 남는다. 삽입 로그(`RVHF_MVCC_INSERT`)는 플래그만 남기고 INSID·DELID 값은 남기지 않는다. 그래서 redo가 실행 중과 다른 머리를 만든다. 사용자 클래스의 `REC_BIGONE` 행은 일반 SQL로는 만들어지지 않지만 SA `compactdb` 가 만든다(CBRD-27924, Confirmed). develop `09a34bf50c` 에서 이 경로로 재현했다.

**영향**:
- **debug 빌드**: 비정상 종료 뒤 `heap_rv_mvcc_redo_insert` 의 `!(record_flags & OR_MVCC_FLAG_VALID_DELID)` assert로 재시작이 매번 실패한다. 서버, SA, checkdb가 모두 실패해 DB를 열 수 없다.
- **release 빌드**: 재시작은 되지만, 복구된 행에 DELID 플래그와 초기화되지 않은 스택 값(관측값 16777442)이 남는다. 지금은 행이 보인다. 다만 코드상 DB의 MVCCID가 그 값을 지나면 행이 삭제된 것으로 판정되어 조회에서 사라진다. 이 결과는 실행으로 확인하지 않았다.
- **같은 원인의 다른 결과**: vacuum 뒤 재분배한 행은 redo가 INSID를 재분배 트랜잭션 MVCCID로 바꿔, checkdb가 "not vacuumed"를 보고한다. 11.4에서 다른 원인 경로로 같은 결과를 낸 것이 CBRD-28463이다.
- **범위**: 현재 알려진 전제 행 생성 경로는 SA `compactdb` 뿐이다. 비정상 종료가 재분배 커밋 직후, 체크포인트 전에 일어나야 한다. 실행 중 UPDATE·DELETE와 checkdb는 정상이다.

**이슈 수행 방안**: TBD - ANALYSIS 단계에서 해결 방안과 구현 범위를 결정한다.

---

## AI-Generated Context

## Description

### 재분배가 행을 옮기는 방식

파티션 재분배는 원래 파티션의 보이는 행을 하나씩 새 파티션에 넣는다. develop에서는 `redistribute_partition_data` 가 모든 행을 `heap_prepare_oos_record` 로 최신 representation과 OOS 배치 규칙에 맞게 다시 만든다. 행의 MVCC 정보를 보존하려고 원래 머리를 복사한다(`UPDATE_INPLACE_OLD_MVCCID`). 원래 행이 HOME 레코드면 문제가 없다. 원래 행이 overflow 레코드(`REC_BIGONE`, 한 페이지를 넘어 overflow 페이지에 저장된 행)면 다르다. 그 머리에는 overflow 레코드 전용으로 항상 채워 두는 INSID·DELID 플래그가 있다. 다시 배치한 행이 OOS 덕분에 한 페이지에 들어가면, 이 플래그가 HOME 레코드에 그대로 남는다.

복구 redo(`heap_rv_mvcc_redo_insert`)는 HOME 레코드 삽입 로그에 DELID 플래그가 없다고 가정한다(debug assert). 그리고 머리를 초기화하지 않은 스택 구조체로 다시 만든다. INSID에는 재분배 트랜잭션 MVCCID를 넣고 DELID는 채우지 않는다.

원인 코드(develop `09a34bf50c`):

```text
redistribute_partition_data (locator_sr.c:15168)
  └ heap_prepare_oos_record (heap_file.c:15136-15167): 원래 머리 복사, HAS_OOS만 다시 계산 (15154-15162)
  └ locator_insert_force (UPDATE_INPLACE_OLD_MVCCID) → heap_mvcc_log_insert (heap_file.c:23343): 플래그만 로그
redo: heap_rv_mvcc_redo_insert (heap_file.c:23412)
  assert (!(record_flags & OR_MVCC_FLAG_VALID_DELID))        (23454)
  MVCC_SET_INSID (&mvcc_rec_header, rcv->mvcc_id)            (23471)
  or_mvcc_add_header (...)  ← DELID 미초기화                 (23476, 선언 23417)
REC_BIGONE 머리: HEAP_MVCC_SET_HEADER_MAXIMUM_SIZE (heap_file.c:156-170), vacuum은 INSID를 ALL_VISIBLE로만 바꿈 (vacuum.c:2495)
```

같은 플래그를 지우는 선례:
- `locator_update_force` 의 `UPDATE_INPLACE_OLD_MVCCID` 분기(develop `locator_sr.c:7787-7815`)는 DELID가 유효하지 않으면 DELID 플래그를 지운다.
- release/11.4의 PR #8690(`locator_rebuild_record_in_latest_rep`)도 옛 representation 행을 다시 만들 때 같은 DELID 플래그와, `MVCCID_ALL_VISIBLE` 인 INSID 플래그를 지운다.

### 전제 행은 어떻게 생기나

develop의 OOS 설계는 사용자 클래스 행이 `REC_BIGONE` 이 되는 쓰기를 거부한다(`heap_file.c:15785` 검사). 큰 가변 값은 OOS로 옮기고, 그래도 크면 오류다. 확인 결과는 다음과 같다.
- 일반 INSERT, `DROP COLUMN`, `STORAGE FORCE_INLINE`, 큰 `BIT(n)`: 전제 행이 생기지 않는다. CHAR(2048)×10 행은 HOME으로 저장되고, FORCE_INLINE 17,000B 값과 `BIT(140000)` 은 INSERT가 거부된다.
- SA `compactdb`: 이 검사를 거치지 않는다(CBRD-27924). lazy default로 ADD한 큰 컬럼이 있는 행을 다시 쓰면 사용자 `REC_BIGONE` 을 만든다.
- 설계 문서에 적힌 다른 예외(HA replica 적용, 시스템 클래스)로는 사용자 파티션 행이 `REC_BIGONE` 이 되지 않는다.

### Test Build

- develop `09a34bf50c` (CUBRID 11.5.0.3197) debug(unit test 끔), release. debug 1/1 재현, release 2/2 재현.
- 비교: release/11.4 `d2048f7c` debug에는 `heap_prepare_oos_record` 가 없다. 11.4에서 같은 모양(옛 representation 행)은 CBRD-28274/PR #8690이 다룬다. 11.4의 INSID 쪽 결과는 CBRD-28463이다(이번에 `d2048f7c` 에서도 재현).

### Repro

CS 모드에서 실행한다. SA 모드는 MVCC insert를 로그하지 않아 재현되지 않는다. `cubrid.conf` 는 `data_buffer_size=64M`, `log_buffer_size=16M`, `auto_restart_server=no`, 나머지는 기본값이다.

```sql
-- setup.sql
create table t (id int, a varchar(100)) partition by range (id) (partition p0 values less than (100));
insert into t (id, a) select rownum, 'a' || rownum from db_class limit 5;
commit;
-- add_column_update_hard_default=no (기본값): 기존 행은 옛 representation으로 남는다
alter table t add column d varchar(30000) default '<압축되지 않는 임의 영숫자 21,000자>';
commit;
```

```sh
cubrid createdb r1109 en_US.utf8
cubrid server start r1109
csql -C -u dba -i setup.sql r1109
cubrid server stop r1109
cubrid compactdb -S -v r1109 dba.t dba.t__p__p0     # 행이 REC_BIGONE (flags 0x7, INSID=ALL_VISIBLE) 으로 다시 쓰인다
cubrid server start r1109
csql -C -u dba r1109 -c "alter table t reorganize partition p0 into (partition q0 values less than (3), partition q1 values less than (100)); commit;"
kill -9 <cub_server pid>                            # 커밋 직후, 체크포인트 전
cubrid server start r1109
cubrid checkdb -S r1109
```

default 값이 반복 문자처럼 잘 압축되면 행이 작아져 `REC_BIGONE` 이 되지 않는다. 압축되지 않는 값을 써야 한다.

### Expected Result

재시작이 성공하고 행 5개와 값이 그대로다. checkdb는 0으로 끝난다. 복구된 행의 머리는 실행 중 페이지와 같고, DELID 플래그가 없다.

### Actual Result

- **debug**:
  - `cubrid server start` exit 1, `cubrid checkdb -S` exit 254.
  - 메시지: `heap_file.c:23454: int heap_rv_mvcc_redo_insert(THREAD_ENTRY*, LOG_RCV*): Assertion '!(record_flags & OR_MVCC_FLAG_VALID_DELID)' failed.`
  - 다시 시작해도 같다.
  - 비정상 종료 없이 정상 종료하면, 재분배된 HOME 행은 디스크에서 flags `0xb` (INSID|DELID|HAS_OOS), INSID=3(`MVCCID_ALL_VISIBLE`), DELID=0이다.
- **release**:
  - 재시작 0, 행 값과 건수는 같다, checkdb 0(2/2).
  - 볼륨에서 직접 읽은 머리: `q1` 의 3행이 flags `0x0b`/`0x0a`, DELID=16777442(0x10000e2)이고, `q0` 의 2행은 DELID=0이다.
  - 한 번은 INSID가 재분배 트랜잭션 MVCCID(7)로 남았다.
- **INSID 쪽**:
  - compactdb 뒤 `ALTER TABLE t CHANGE v v BIGINT` 를 실행한다. 행은 HOME이 되고 flags `0x9`, INSID=3이다.
  - 이어서 REORGANIZE를 하고, vacuum이 로그 블록을 지나게 기다린 뒤 `kill -9` 한다.
  - 결과 INSID=8. checkdb exit 254, `Found not vacuumed HEAP record ... insert_id=8, ... oldest_mvcc_id=11`.

### Additional Information

- release 빌드의 쓰레기 DELID는 초기화되지 않은 스택 값이라 실행마다 다를 수 있다. `mvcc_satisfies_snapshot`(`mvcc.c:156`)은 DELID가 스냅샷의 활성 범위보다 오래되면 행을 `TOO_OLD_FOR_SNAPSHOT`(보이지 않음)으로 판정한다. 그래서 값이 작으면 재시작 직후부터, 크면 그 MVCCID에 도달한 뒤부터 행이 조회에서 사라질 수 있다. 이 결과는 실행으로 확인하지 않았다.
- 비슷한 이슈와의 차이(cubrid-jira-dup 후보 20개 중 확인):
  - CBRD-27924([OOS] SA compact의 representation 재작성에 OOS 배치 정책 적용, Confirmed): 이 이슈의 전제 행을 만드는 경로다. 그 수정이 SA compact가 `REC_BIGONE` 을 쓰지 않게 하면 현재 알려진 재현 경로는 사라진다. 그러나 재분배가 원래 머리를 믿고 복사하는 문제는 남는다.
  - CBRD-28536([OOS] [Survey] Heap Overflow (REC_BIGONE) 잔존 경로 조사, Confirmed): 사용자 테이블에서 `REC_BIGONE` 을 쓰는 경로는 SA `compactdb` 만 남았다고 조사했다. 그리고 "heap 레코드는 `REC_BIGONE` 이 될 수 없다"는 원칙으로 이 경로를 없애려 한다. 이 이슈의 재현 범위가 compactdb 하나라는 근거이고, 이 이슈는 그 원칙이 지켜지기 전의 결과다.
  - CBRD-28463(타입을 바꾼 파티션 테이블 재분배 직후 비정상 종료되면 복구 뒤 checkdb가 불일치를 보고한다, Open): INSID 쪽 결과가 같고 경로가 다르다. 그 이슈는 11.4의 `ALTER ... CHANGE` 경로이고 develop은 영향이 없다고 적었다. 하지만 develop도 compactdb 행에서 같은 결과를 낸다(위 Actual Result).
  - CBRD-28274 / PR #8690: 11.4에서 옛 representation 행을 다시 만들 때 같은 플래그를 지우는 수정이다. develop의 `heap_prepare_oos_record` 에는 해당하지 않는다.
  - CBRD-28107(재분배 로그의 DELID 미초기화): 삭제된 행의 재분배 로그 문제다. 이 이슈는 삭제되지 않은 행의 삽입 로그 문제다.

### ANALYSIS에서 확인할 것

- 고칠 곳:
  - `heap_prepare_oos_record` 가 다시 만든 행이 HOME이면 overflow 전용 플래그를 지울지(#8690, `locator_update_force` 선례).
  - 삽입 로그에 값을 남길지.
  - redo에서 막을지.
- CBRD-27924(또는 CBRD-28536의 후속 작업)와 묶어 처리할지, 재분배 쪽 방어를 따로 둘지. 묶는다면 CBRD-27924의 영향에 이 복구 실패를 추가하는 것이 좋다.
- redo의 초기화되지 않은 `MVCC_REC_HEADER` 를 함께 정리할지.
- `UPDATE_INPLACE_OLD_MVCCID` 로 넣는 다른 develop 경로에도 같은 차이가 있는지.
