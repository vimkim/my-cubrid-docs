https://jira.cubrid.org/browse/CBRD-28051

## Purpose

- 고정 길이 컬럼(`BIT(n)`, `INT`, `BIGINT` 등)은 값이 NULL이어도 행 안에서 자기 크기만큼 자리를 차지하고, OOS(큰 값을 행 밖 파일로 옮기는 저장 방식)로 옮길 수도 없습니다. 그래서 고정 길이 컬럼만으로 한 페이지(16K 페이지에서 16236바이트)를 넘는 테이블에는 어떤 행도 쓸 수 없습니다.
- AS-IS: `CREATE TABLE`, `ALTER ... ADD/MODIFY/CHANGE`, `CREATE ... UNDER/LIKE/AS SELECT` 가 이런 스키마를 받아 줍니다. 그 뒤 INSERT와 UPDATE가 모두 `ER_HEAP_OOS_OVERPASS_MAXOBJ_SIZE` (-1397)로 실패합니다. `STORAGE FORCE_INLINE` 값이 큰 행이 있는 테이블에 `ADD COLUMN` 을 하거나, 상속 DDL(`ADD SUPERCLASS`, `INHERIT`, `DROP SUPERCLASS`, 상위 클래스의 `DROP TABLE` 등)로 고정 길이 부분이 커지면, 그 행의 UPDATE와 unloaddb/loaddb도 실패합니다.
- TO-BE: 이런 DDL은 DDL 시점에 실패하고 스키마는 바뀌지 않습니다.

## Implementation

- `update_class` (`src/object/schema_manager.c`): 템플릿을 flatten한 뒤, 아무것도 설치하기 전에 클래스와 모든 하위 클래스의 "최소 행 크기"를 계산합니다. 가변 컬럼 값이 모두 NULL인 행의 크기이고, heap 쓰기 검사와 같은 식(MVCC 헤더 32 + 가변 오프셋 테이블 + NULL 비트 + 고정 컬럼 크기 합)입니다. 자기 자신을 가리키는 OBJECT 컬럼은 OID 크기(8바이트)로 셉니다. 올림을 하지 않으므로 한도와 같은 스키마는 허용합니다. 상위 클래스를 DROP하면 하위 클래스가 다른 상위 클래스의 더 넓은 같은 이름 컬럼을 상속할 수 있어, `sm_delete_class` 도 하위 클래스를 같은 방식으로 검사합니다.
- 이 크기가 서버 한도(`heap_get_maxslotted_reclength`)를 넘고, 변경 전 크기보다 커질 때만 새 오류 `ER_SM_FIXED_PART_EXCEEDS_MAX_RECORD_SIZE` (-1428)로 거부합니다. 그래서 예전 버전이 만든 한도 초과 테이블의 `ADD INDEX`, `DROP COLUMN`, 컬럼 이름 변경은 계속 됩니다. 시스템 클래스와 VIEW는 검사하지 않습니다.
- `ALTER ... ADD COLUMN` (`src/query/execute_schema.c`): 클래스나 하위 클래스에 `STORAGE FORCE_INLINE` 컬럼이 있으면, 기존 행이 새 스키마로 한 페이지에 들어가는지 쓰지 않고 검사합니다(MODIFY/CHANGE가 쓰는 `do_run_upgrade_instances_domain` 의 check-only 모드). 들어가지 않으면 ALTER를 되돌리고 -1397을 돌려줍니다. 다중 상속으로 여러 경로에서 닿는 하위 클래스도 한 번만 검사합니다. FORCE_INLINE 컬럼이 없는 테이블은 행을 읽지 않습니다.
- 행을 다시 쓰지 않고 상속받는 컬럼을 넓힐 수 있는 다른 DDL에도 같은 검사를 합니다: `ALTER ... ADD SUPERCLASS`, `INHERIT x OF y`(단독, 또는 `ADD COLUMN ... INHERIT x OF y` 처럼 다른 절에 붙은 경우), `DROP SUPERCLASS`, 상위 클래스 컬럼의 `DROP COLUMN`/`RENAME COLUMN`(하위 클래스가 다른 상위 클래스의 더 넓은 컬럼으로 다시 해석되는 경우), 상위 클래스의 `DROP TABLE`. DDL 전에 대상 클래스와 그 아래 모든 클래스의 최소 행 크기를 저장해 두고, 새 표현이 설치된 뒤 크기가 커진 클래스만 check-only로 검사합니다. 들어가지 않는 행이 있으면 -1397을 돌려주고, ALTER는 새 savepoint로(`ADD COLUMN ... INHERIT` 은 새 컬럼도 남지 않도록 ADD의 savepoint로), `DROP TABLE` 은 기존 DROP savepoint로 되돌립니다. `DROP TABLE` 은 문장의 모든 클래스를 지운 뒤 한 번 검사하므로, 같은 문장에서 함께 지우는 하위 클래스는 검사하지 않습니다.
- `-1428` 메시지를 `en_US`, `ko_KR` 메시지 카탈로그에 추가했습니다.

## Remarks

- Reviewer decisions:
  - DDL 시점 거부에는 새 오류 코드 -1428을 씁니다(-1425~-1427은 `develop` 의 다른 오류가 먼저 썼습니다). -1397은 쓰기 시점 문구라 DDL에 맞지 않습니다.
  - `ADD COLUMN` 의 기존 행 검사는 MODIFY/CHANGE와 같이 -1397을 돌려줍니다.
  - 한도 초과 기존 테이블은 "최소 행 크기를 키우는 변경만 거부"합니다.
  - `ADD COLUMN` 기존 행 검사는 FORCE_INLINE 컬럼이 있는 클래스만 전체 스캔합니다.
  - 리뷰 요청에 따라 `ADD SUPERCLASS` 뿐 아니라 상속 컬럼을 넓힐 수 있는 모든 DDL에 같은 행 검사를 넣고, 최소 행 크기가 커지는 클래스만 검사합니다.
- 검증(debug 빌드): 새 SQL TC 4개가 통과합니다. 네 번째 TC `cbrd_28051_force_inline_inheritance.sql` 은 위 상속 DDL 7종(`ADD COLUMN ... INHERIT` 포함)이 큰 FORCE_INLINE 행 때문에 -1397로 거부되고 스키마와 행 UPDATE가 그대로임을, 그리고 행이 들어가면 허용됨을 확인합니다. 기존 SQL TC `sql/_01_object/_07_alteration` 70개도 통과합니다. CREATE, ADD, MODIFY, CHANGE, UNDER, 상위 클래스 ADD로 하위 클래스가 넘는 경우, LIKE, AS SELECT, 경계값(16236 허용, 16237 거부), VIEW, 자기 참조 컬럼, 상위 클래스 DROP, 그리고 FORCE_INLINE 행에 대한 ADD COLUMN(고정 길이 컬럼, 큰 DEFAULT, 파티션, 하위 클래스, 대조군)을 다룹니다. CS 모드에서도 -1428을 확인했습니다. 검사를 끈 임시 빌드로 만든 한도 초과 테이블에서 `ADD INDEX`, `RENAME COLUMN`, `DROP COLUMN` 은 성공하고, 크기를 키우는 ALTER는 거부됩니다. `develop` 을 병합한 뒤 `ctest` 82개가 모두 통과합니다.
- 테스트 변경: OOS GoogleTest 4개(`test_oos_sql_bigone`, `test_oos_sql_storage`, `test_oos_workspace`)가 한도를 넘는 `BIT(n)` 테이블로 쓰기 거부를 검사했습니다. 이제 CREATE에서 -1428을 기대하거나, 큰 FORCE_INLINE 값으로 같은 쓰기 거부를 만듭니다. `OosWorkspaceTest.LoaderRejectsEveryBigoneUserRecord` 는 ctest 필터 이름 오타로 실행되지 않고 있어서, 필터도 고쳤습니다(`unit_tests/oos/CMakeLists.txt`). SQL TC `sql/_01_object/_01_type/_002_bit_varbit/cases/1003.sql` 은 `BIT(1073741823)` 테이블을 만들므로 answer를 -1428로 바꿉니다. `develop` 의 `sql/_36_guava/cbrd_26659/cases/cbrd_26659_oos_bigone.sql` 은 `BIT(140000)` 테이블의 쓰기 거부를 검사했으나 이제 CREATE가 -1428로 실패하므로, 그 결과에 맞게 answer를 바꾸고 마지막 DROP을 `IF EXISTS` 로 바꿉니다. CREATE 때 서버에 한도를 묻는 요청이 하나 늘어, 통신 히스토그램을 비교하는 shell TC `cbrd_20145_1` 의 answer에 `HEAP_GET_MAXSLOTTED_RECLENGTH` 행을 추가합니다. 새 TC와 함께 TC PR에 반영합니다.
- 페이지 크기에 따라 한도가 다르므로 DDL마다 서버에서 한도를 받습니다(최소 행 크기가 커지는 DDL만).
- HA(소스 분석, 실행하지 않음): DDL은 SQL 문장으로 복제됩니다. 새 master는 이런 DDL을 거부하므로 복제할 문장이 생기지 않습니다. 업그레이드 중 예전 master가 받아 준 DDL은 새 slave에서 실패합니다. slave의 `applylogdb` 는 실패한 문장을 로그에 남기고 건너뛰므로 복제는 멈추지 않지만, 그 테이블의 스키마가 master와 달라집니다.
- 릴리스 노트 후보: 예전 버전에서 만든 한도 초과 테이블은 `unloaddb` 후 `loaddb -s` 에서 그 CREATE가 -1428로 실패합니다. 여러 절이 있는 ALTER는 절 순서대로 검사하므로 `ADD x, DROP y` 는 거부되고 `DROP y, ADD x` 는 허용될 수 있습니다.
- 상위 클래스 `DROP` 이 거부되면 메시지는 크기를 넘는 하위 클래스 이름으로 "Cannot define class"를 알립니다. `DROP` 은 하위 클래스를 다시 정의하기 때문입니다.
- 검사 범위 밖: FORCE_INLINE 컬럼이 없는 테이블의 `ADD COLUMN` 은 행을 읽지 않습니다. 24바이트(`OR_OOS_INLINE_SIZE`) 이하 가변 값과 OOS 참조(stub)는 행에 남으므로, 한도에 가까운 행은 `ADD COLUMN` 뒤 UPDATE가 -1397로 실패할 수 있습니다. 모든 테이블을 스캔하는 비용 때문에 이번 범위에서 제외합니다.
- FORCE_INLINE 계층의 `ADD COLUMN` 과 크기를 키우는 상속 DDL은 기존 check-only 경로를 재사용하므로 행 수에 비례하여 시간이 걸리고, 그 경로의 vacuum과 잠금 동작도 그대로 따릅니다. 특히 상위 클래스의 `DROP TABLE` 이 하위 클래스의 최소 행 크기를 키우면, FORCE_INLINE 컬럼이 있는 그 하위 클래스의 행을 읽습니다. 크기 저장을 위해 `DROP TABLE` 과 상속 ALTER는 하위 클래스의 스키마 정보를 조금 일찍 읽습니다(SCH_S).
