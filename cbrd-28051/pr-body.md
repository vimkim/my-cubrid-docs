https://jira.cubrid.org/browse/CBRD-28051

## Purpose

- 고정 길이 컬럼(`BIT(n)`, `INT`, `BIGINT` 등)은 값이 NULL이어도 행 안에서 자기 크기만큼 자리를 차지하고, OOS(큰 값을 행 밖 파일로 옮기는 저장 방식)로 옮길 수도 없습니다. 그래서 고정 길이 컬럼만으로 한 페이지(16K 페이지에서 16236바이트)를 넘는 테이블에는 어떤 행도 쓸 수 없습니다.
- AS-IS: `CREATE TABLE`, `ALTER ... ADD/MODIFY/CHANGE`, `CREATE ... UNDER/LIKE/AS SELECT` 가 이런 스키마를 받아 줍니다. 그 뒤 INSERT와 UPDATE가 모두 `ER_HEAP_OOS_OVERPASS_MAXOBJ_SIZE` (-1397)로 실패합니다. `STORAGE FORCE_INLINE` 값이 큰 행이 있는 테이블에 `ADD COLUMN` 을 하면, 그 행의 UPDATE와 unloaddb/loaddb도 실패합니다.
- TO-BE: 이런 DDL은 DDL 시점에 실패하고 스키마는 바뀌지 않습니다.

## Implementation

- `update_class` (`src/object/schema_manager.c`): 템플릿을 flatten한 뒤, 아무것도 설치하기 전에 클래스와 모든 하위 클래스의 "최소 행 크기"를 계산합니다. 가변 컬럼 값이 모두 NULL인 행의 크기이고, heap 쓰기 검사와 같은 식(MVCC 헤더 32 + 가변 오프셋 테이블 + NULL 비트 + 고정 컬럼 크기 합)입니다. 올림을 하지 않으므로 한도와 같은 스키마는 허용합니다.
- 이 크기가 서버 한도(`heap_get_maxslotted_reclength`)를 넘고, 변경 전 크기보다 커질 때만 새 오류 `ER_SM_FIXED_PART_EXCEEDS_MAX_RECORD_SIZE` (-1425)로 거부합니다. 그래서 예전 버전이 만든 한도 초과 테이블의 `ADD INDEX`, `DROP COLUMN`, 컬럼 이름 변경은 계속 됩니다. 시스템 클래스와 VIEW는 검사하지 않습니다.
- `ALTER ... ADD COLUMN` (`src/query/execute_schema.c`): 클래스나 하위 클래스에 `STORAGE FORCE_INLINE` 컬럼이 있으면, 기존 행이 새 스키마로 한 페이지에 들어가는지 쓰지 않고 검사합니다(MODIFY/CHANGE가 쓰는 `do_run_upgrade_instances_domain` 의 check-only 모드). 들어가지 않으면 ALTER를 되돌리고 -1397을 돌려줍니다. FORCE_INLINE 컬럼이 없는 테이블은 행을 읽지 않습니다.
- `-1425` 메시지를 `en_US`, `ko_KR` 메시지 카탈로그에 추가했습니다.

## Remarks

- Reviewer decisions:
  - DDL 시점 거부에는 새 오류 코드 -1425를 씁니다. -1397은 쓰기 시점 문구라 DDL에 맞지 않습니다.
  - `ADD COLUMN` 의 기존 행 검사는 MODIFY/CHANGE와 같이 -1397을 돌려줍니다.
  - 한도 초과 기존 테이블은 "최소 행 크기를 키우는 변경만 거부"합니다.
  - `ADD COLUMN` 기존 행 검사는 FORCE_INLINE 컬럼이 있는 클래스만 전체 스캔합니다.
- 검증(debug 빌드): 새 SQL TC 2개가 통과합니다. CREATE, ADD, MODIFY, CHANGE, UNDER, 상위 클래스 ADD로 하위 클래스가 넘는 경우, LIKE, AS SELECT, 경계값(16236 허용, 16237 거부), VIEW, 그리고 FORCE_INLINE 행에 대한 ADD COLUMN(고정 길이 컬럼, 큰 DEFAULT, 파티션, 하위 클래스, 대조군)을 다룹니다. CS 모드에서도 -1425를 확인했습니다. 검사를 끈 임시 빌드로 만든 한도 초과 테이블에서 `ADD INDEX`, `RENAME COLUMN`, `DROP COLUMN` 은 성공하고, 크기를 키우는 ALTER는 거부됩니다. `ctest` 74개가 모두 통과합니다.
- 테스트 변경: OOS SQL GoogleTest 3개(`test_oos_sql_bigone`, `test_oos_sql_storage`)가 한도를 넘는 `BIT(n)` 테이블로 쓰기 거부를 검사했습니다. 이제 CREATE에서 -1425를 기대하거나, 큰 FORCE_INLINE 값으로 같은 쓰기 거부를 만듭니다. SQL TC `sql/_01_object/_01_type/_002_bit_varbit/cases/1003.sql` 은 `BIT(1073741823)` 테이블을 만들므로 answer를 -1425로 바꿉니다. 새 TC와 함께 TC PR에 반영합니다.
- 페이지 크기에 따라 한도가 다르므로 DDL마다 서버에서 한도를 받습니다(최소 행 크기가 커지는 DDL만).
- HA(추정, 실행하지 않음): DDL은 SQL 문장으로 복제됩니다. 새 master는 이런 DDL을 거부하므로 복제할 문장이 생기지 않습니다. 업그레이드 중 예전 master가 받아 준 DDL은 새 slave가 거부해 복제가 멈출 수 있습니다.
- 기존 FORCE_INLINE 값이 없는 행에서, OOS로 옮겨도 NULL이 아닌 가변 컬럼마다 OOS 참조(stub)가 행에 남습니다. 가변 컬럼이 아주 많으면 이 stub 합으로 한도를 넘을 수 있으나, 이번 검사 대상이 아닙니다.
