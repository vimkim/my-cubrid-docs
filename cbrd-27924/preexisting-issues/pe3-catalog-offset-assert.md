# [compactdb] 컬럼 도메인으로 쓰이던 테이블을 DROP한 뒤 compactdb -S를 실행하면 debug 빌드가 catalog_class.c:3375 assertion으로 종료된다

**한 줄 요약**: PR #8845(CBRD-27924) 자체 리뷰에서 범위 밖 기존 결함으로 확인된 문제다. compactdb pass 1이 시스템 카탈로그 `_db_domain` 행을 1-byte 가변 오프셋 형식으로 다시 쓰는데, 서버의 카탈로그 읽기 함수는 2·4-byte 오프셋만 허용하는 assert를 둔다. 그래서 debug 빌드의 compactdb가 매번 SIGABRT로 끝난다. 이 이슈는 두 쪽의 형식 약속을 맞추는 것을 다룬다.

## Issue Triage

**이슈 수행 목적**: 컬럼 도메인으로 쓰이던 클래스를 삭제한 데이터베이스에서도 debug 빌드의 `compactdb -S`가 끝까지 실행되어야 한다. 또 compactdb가 다시 쓴 카탈로그 행의 형식이 카탈로그 읽기 함수의 약속과 일치해야 한다.

**이슈 수행 이유**: `create table b (k int, o p, v1 bit varying)`처럼 다른 테이블 `p`를 컬럼 도메인으로 쓰고 BIT VARYING 컬럼도 가진 테이블이 있는 상태에서 `p`를 DROP하고 `compactdb -S`를 실행하면, pass 1 커밋 중 `catcls_get_or_value_from_buffer`의 assert가 실패한다. debug 빌드에서 재현했고, 두 번째 실행에서도 같은 assert가 실패한다.

**영향**: debug 빌드를 쓰는 개발자와 QA는 이 조건을 만족하는 데이터베이스에서 compactdb를 끝까지 실행할 수 없다. 실패한 실행은 회복으로 되돌려지고 데이터와 `checkdb` 결과는 정상이다. release 빌드(develop `09a34bf50c`)에서는 같은 재현이 rc=0으로 끝났고, 데이터, 카탈로그 조회, `checkdb`, 두 번째 compactdb 모두 정상이었다. 사용자에게 보이는 증상은 아직 관찰되지 않았다.

**이슈 수행 방안**: TBD - ANALYSIS 단계에서 해결 방안과 구현 범위를 결정한다.

---

## AI-Generated Context

## Description

### 무엇이 일어나는가

1. `DROP TABLE p` 뒤에도 `_db_domain` 행(`b.o`의 도메인)은 삭제된 `p`의 `_db_class` 행을 참조로 들고 있다.
2. `compactdb -S`의 pass 1은 시스템 카탈로그 클래스의 인스턴스도 처리한다. 삭제된 객체를 가리키는 이 참조를 NULL로 바꾸어 `_db_domain` 행을 다시 쓴다. release 빌드의 `-v` 출력에 `Class _db_domain` 아래 `Updating object.`가 한 번 찍힌다.
3. pass 1 커밋에서 클라이언트가 클래스 `dba.b`를 flush하면 서버는 `catcls_update_catalog_classes`로 카탈로그를 갱신한다. 이때 `_db_attribute`의 하위 `_db_domain` 행을 옛 레코드에서 읽는다(`catcls_update_instance` → `catcls_get_or_value_from_record`).
4. 이 레코드의 가변 오프셋 크기는 1-byte다(gdb: `offset_size = 1`). [`catalog_class.c:3375`](https://github.com/CUBRID/cubrid/blob/09a34bf50ca317cba348ee11144a18094b6ddddf/src/storage/catalog_class.c#L3372-L3375)의 `assert (offset_size == BIG_VAR_OFFSET_SIZE || offset_size == SHORT_VAR_OFFSET_SIZE)`가 실패한다.

카탈로그 쓰기 함수 `catcls_put_or_value_into_buffer`는 항상 4-byte 오프셋을 쓴다([`catalog_class.c:3250`](https://github.com/CUBRID/cubrid/blob/09a34bf50ca317cba348ee11144a18094b6ddddf/src/storage/catalog_class.c#L3250)). 일반 객체 직렬화는 레코드가 작으면 1-byte 오프셋을 고른다([`transform_cl.c:666`](https://github.com/CUBRID/cubrid/blob/09a34bf50ca317cba348ee11144a18094b6ddddf/src/object/transform_cl.c#L655-L700)). 그래서 1-byte 오프셋을 가진 `_db_domain` 행은 compactdb pass 1이 일반 객체 경로로 다시 쓴 행으로 추정한다. 이는 위 `-v` 출력과 gdb 관찰에 근거한 추론이며, 쓰기 지점을 직접 추적하지는 않았다. 읽기 쪽은 assert 뒤에서 `offset_size`를 `or_get_var_table_internal`에 넘기고, 이 함수는 1-byte 오프셋도 해석한다. release 빌드에서 문제가 보이지 않은 것은 이 때문으로 보인다.

### Test Build

- CUBRID 11.5.0.3186-7249e2e (64bit debug build for Linux), develop `7249e2e4b4`: 재현됨
- CUBRID 11.5.0.3197-09a34bf (64bit release build for Linux), develop `09a34bf50c`: 증상 없음. `compactdb.c`, `catalog_class.c`, `transform_cl.c`는 두 커밋 사이에 바뀌지 않았다.

### Repro

```sql
-- csql -S -u dba <db>
create table p (id int) dont_reuse_oid;
insert into p values (1),(2),(3);
create table b (k int, o p, v1 bit varying) dont_reuse_oid;
insert into b select 1, p, cast('AA' as bit varying) from p where id = 2;
drop table p;
```

```sh
cubrid compactdb -S -v <db>     # debug build
```

전체 스크립트: [`repro-pe3-drop-domain.sh`](https://github.com/vimkim/my-cubrid-docs/blob/main/cbrd-27924/preexisting-issues/evidence/repro-pe3-drop-domain.sh)

### Expected Result

compactdb가 rc=0으로 끝나고, `b.o`는 NULL이 되며, 다시 실행해도 같은 결과를 낸다.

### Actual Result

debug 빌드:

```text
compactdb_rc=254
cubrid: .../src/storage/catalog_class.c:3375: int catcls_get_or_value_from_buffer(THREAD_ENTRY*, OR_BUF*, OR_VALUE*, DISK_REPR*): Assertion `offset_size == BIG_VAR_OFFSET_SIZE || offset_size == SHORT_VAR_OFFSET_SIZE' failed.
checkdb_rc=0
compactdb_second_rc=254
```

assert 시점의 호출 경로는 다음과 같다.

```text
compactdb_start (compactdb.c, pass 1 db_commit_transaction)
 -> tran_commit -> locator_all_flush -> locator_class_to_disk (dba.b) -> xlocator_force -> locator_update_force
 -> catcls_update_catalog_classes ("dba.b") -> catcls_update_instance (_db_class)
 -> catcls_update_subset -> catcls_update_instance (_db_attribute 0|1416|44)
 -> catcls_update_subset -> catcls_update_instance (_db_domain 0|1605|30)
 -> catcls_get_or_value_from_record -> catcls_get_or_value_from_buffer: offset_size = 1 -> assert
```

### Additional Information

- **처음 관찰한 곳**: PR #8845(CBRD-27924) 자체 리뷰(head `495191f6e1`)에서 base `7249e2e4b4`와 head 모두 rc=254로 같은 assert가 실패했다. 이 PR이 만든 결함이 아니다. 리뷰에서 확인한 조건은 다음과 같다.
  - `DROP`이 없으면 재현되지 않는다.
  - `b`에 BIT VARYING 컬럼이 없으면 재현되지 않는다.
  - `DROP` 뒤 일반 `ALTER`·`UPDATE`만으로는 재현되지 않는다.
- **관련 이슈**: [CBRD-24505](https://jira.cubrid.org/browse/CBRD-24505)는 같은 assert가 4-byte만 허용하던 것을, SQL로 바뀐 카탈로그 행의 2-byte 오프셋도 허용하도록 넓혔다(11.2). 이번에는 1-byte 오프셋 행이 같은 assert에 걸린다.
- **영향 버전**: 11.5(develop) debug 빌드에서만 실행으로 확인했다. 현재 형태의 assert는 `release/11.2`부터 develop까지 있고, `release/10.2`에는 4-byte만 허용하는 더 엄격한 assert가 있다. 이전 버전은 실행하지 않았다. OOS 변경과는 관계가 없다.
- **ANALYSIS 확인 사항**:
  - 1-byte 오프셋 `_db_domain` 행을 쓰는 지점이 compactdb pass 1의 `disk_update_instance`인지 확인한다.
  - 해결 방향을 정한다. 카탈로그 행을 compactdb가 다시 쓸 때 형식을 맞출지, 카탈로그 읽기 쪽 assert가 1-byte도 받아들일지 정한다. 1-byte 오프셋 카탈로그 행을 다른 카탈로그 읽기 경로가 모두 올바르게 해석하는지도 함께 본다.
  - BIT VARYING 컬럼이 있을 때만 `dba.b` 클래스 flush가 카탈로그 갱신까지 가는 이유를 확인한다.
