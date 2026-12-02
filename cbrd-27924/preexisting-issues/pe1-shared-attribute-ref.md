# [compactdb] compactdb -S가 SHARED·CLASS ATTRIBUTE 값의 삭제된 객체 참조를 정리하지 않아, 주소 재사용 후 다른 객체를 가리킨다

**한 줄 요약**: PR #8845(CBRD-27924) 자체 리뷰에서 범위 밖 기존 결함으로 확인된 문제다. `compactdb -S`는 클래스 객체에 저장되는 SHARED 속성과 CLASS ATTRIBUTE 값을 처리하지 않는다. 그래서 이 값이 삭제된 `DONT_REUSE_OID` 인스턴스를 참조하면 compactdb가 그 주소를 회수한 뒤 새로 INSERT한 행을 가리키게 된다. 이 이슈는 compactdb 이후에도 그런 참조가 NULL로 남게 하는 것을 다룬다.

## Issue Triage

**이슈 수행 목적**: compactdb가 삭제된 객체의 주소를 재사용 가능하게 만들기 전에, SHARED 속성과 CLASS ATTRIBUTE에 남은 그 객체 참조도 인스턴스 속성처럼 NULL로 정리되어야 한다.

**이슈 수행 이유**: compactdb pass 1은 각 클래스의 인스턴스를 읽어 삭제된 객체를 가리키는 참조를 NULL로 바꾸고, pass 2는 삭제된 슬롯을 재사용 가능하게 만든다. pass 1은 루트 클래스(클래스 객체들)를 건너뛰므로, 클래스 객체에 저장되는 SHARED·CLASS ATTRIBUTE 값은 검사되지 않는다. 이 상태로 pass 2가 슬롯을 회수하면, 남은 참조가 그 슬롯에 새로 들어온 행을 가리킨다. develop release 빌드와 debug 빌드에서 모두 재현했다.

**영향**: SHARED 속성이나 CLASS ATTRIBUTE로 `DONT_REUSE_OID` 클래스의 객체를 참조하는 스키마에서, 참조 대상 행을 삭제하고 compactdb를 실행한 뒤 같은 클래스에 행을 넣으면, 애플리케이션은 NULL이 아니라 관계없는 새 행을 읽는다. 오류 없이 잘못된 데이터를 돌려주는 데이터 무결성 문제이며, `checkdb`도 이를 검출하지 않는다(exit 0). 이런 스키마가 실제로 얼마나 쓰이는지는 확인하지 않았다.

**이슈 수행 방안**: TBD - ANALYSIS 단계에서 해결 방안과 구현 범위를 결정한다.

---

## AI-Generated Context

## Description

`compactdb -S`의 pass 1은 `class_mops[i] != sm_Root_class_mop`인 클래스에 대해서만 `process_class`를 호출하고, `process_class`는 그 클래스의 인스턴스 heap만 읽는다([`compactdb.c:249`](https://github.com/CUBRID/cubrid/blob/09a34bf50ca317cba348ee11144a18094b6ddddf/src/executables/compactdb.c#L246-L254)). SHARED 속성과 CLASS ATTRIBUTE 값은 행이 아니라 클래스 객체에 저장된다. 따라서 pass 1은 이 값에 든 객체 참조를 보지 못한다. 이어서 pass 2의 `heap_reclaim_addresses`([`compactdb.c:306`](https://github.com/CUBRID/cubrid/blob/09a34bf50ca317cba348ee11144a18094b6ddddf/src/executables/compactdb.c#L281-L306))는 삭제된 슬롯을 재사용 가능하게 만들고, 다음 INSERT가 그 슬롯을 받는다.

compactdb 전에는 삭제된 객체를 가리키는 참조를 읽으면 NULL이 나온다. 아래 재현의 "after delete" 결과가 그렇다. compactdb가 이 정리를 건너뛰고 주소만 회수하는 것이 문제다.

### Test Build

- CUBRID 11.5.0.3197-09a34bf (64bit release build for Linux), develop `09a34bf50c`
- CUBRID 11.5.0.3186-7249e2e (64bit debug build for Linux), develop `7249e2e4b4`. `compactdb.c`는 두 커밋 사이에 바뀌지 않았다.

### Repro

```sql
-- csql -S -u dba <db>
create table ps (id int) dont_reuse_oid;
insert into ps values (1),(2),(3);
create class sh (id int, so ps shared null);
insert into sh (id) values (1);
update sh set so = (select x from ps x where x.id = 2);
create class ca class attribute (co ps) (id int);
insert into ca values (1);
update class ca set co = (select x from ps x where x.id = 2);

delete from ps where id = 2;
select id, so.id as so_id from sh;      -- so_id NULL
select co.id as co_id from class ca;    -- co_id NULL
```

```sh
cubrid compactdb -S -v <db>
```

```sql
insert into ps values (4),(5),(6),(7);
select id, so.id as so_id from sh;
select co.id as co_id from class ca;
```

전체 스크립트: [`repro-pe1-shared-ref.sh`](https://github.com/vimkim/my-cubrid-docs/blob/main/cbrd-27924/preexisting-issues/evidence/repro-pe1-shared-ref.sh)

### Expected Result

compactdb와 INSERT 뒤에도 `so_id`와 `co_id`는 NULL이다.

### Actual Result

두 빌드에서 결과가 같다. compactdb는 rc=0으로 끝나고, SHARED·CLASS ATTRIBUTE 참조 모두 새로 들어온 `id = 4` 행을 가리킨다. `checkdb -S`는 exit 0이다.

```text
-- after delete (expected: so_id NULL, co_id NULL)
           id        so_id
            1         NULL
        co_id
         NULL
compactdb_rc=0
-- after compactdb + insert 4..7 (expected: so_id NULL, co_id NULL)
           id        so_id
            1            4
        co_id
            4
checkdb_rc=0
```

### Additional Information

- **처음 관찰한 곳**: PR #8845(CBRD-27924) 자체 리뷰(head `495191f6e1`)에서 base `7249e2e4b4`와 head 모두 같은 결과(`so_id = 4`)를 냈다. 이 PR이 만든 결함이 아니다.
- **영향 버전**: 11.5(develop)에서만 실행으로 확인했다. `release/10.2`의 `compactdb.c`에도 SHARED·CLASS ATTRIBUTE 처리가 없어서 이전 버전도 영향을 받을 가능성이 있지만 실행하지 않았다.
- **관련 이슈**:
  - [CBRD-27090](https://jira.cubrid.org/browse/CBRD-27090)(Won't Fix)도 SHARED·CLASS ATTRIBUTE 값이 클래스 객체에 저장되어 행 단위 경로에서 빠지는 구조에서 생긴 문제다. 그 이슈는 HA 복제 누락을 다루고, 이 이슈는 compactdb의 참조 정리를 다룬다.
  - [CBRD-28103](https://jira.cubrid.org/browse/CBRD-28103)은 같은 compactdb 참조 정리 경로에서 살아 있는 객체 참조를 잘못 NULL로 바꾸던 문제다.
  - [CBRD-28285](https://jira.cubrid.org/browse/CBRD-28285)(Open, POC)은 SHARED·CLASS ATTRIBUTE의 deprecate·제거를 검토하며, 이 기능 때문에 생긴 결함 목록을 모은다. 이 이슈도 그 목록에 해당한다. 두 기능을 제거하기로 하면 이 이슈의 해결 방법과 우선순위가 달라지므로, triage에서 함께 판단할 필요가 있다.
- **같은 리뷰에서 본 인접 노출**: 클래스 목록을 준 실행(`compactdb -S <db> <class>`)은 지정한 클래스의 슬롯만 회수하고 그 클래스를 참조하는 다른 클래스는 처리하지 않아 같은 종류의 재지정이 생긴다. 이 이슈와는 원인이 다르므로 범위에 넣지 않았다.
- **ANALYSIS 확인 사항**: 클래스 객체를 pass 1에서 처리하는 방법(클래스 객체 갱신 경로와 카탈로그 갱신), 상속된 SHARED 속성, 컬렉션 안의 참조가 정리 대상에 포함되는지.
