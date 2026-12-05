https://jira.cubrid.org/browse/CBRD-28273

## Purpose

- `_db_serial` 행을 다시 쓸 때 저장 형태를 유지하는 keep-form(CBRD-28073)에는 두 분기가 있습니다. 하나는 comment가 이미 OOS(행 밖 저장 공간)에 있을 때 24바이트 stub(OOS 위치를 가리키는 참조)을 그대로 쓰는 분기입니다. 다른 하나는 DDL이 쓰는 행에 page의 `current_val`/`started` 를 합치는 분기입니다.
- AS-IS: 기존 serial 테스트 8개는 모두 inline comment에서 시작하고 DDL 행 쓰기와 NEXT VALUE가 겹치지 않습니다. 그래서 두 분기는 수동 시험과 gdb에서만 실행되었고, 깨져도 테스트가 실패하지 않습니다.
- TO-BE: 두 분기를 매번 결정적으로 실행하고, 깨지면 실패하는 테스트가 OOS ctest에 있습니다.

## Implementation

- `unit_tests/oos/sql/test_oos_sql_serial_keep_form.cpp` 를 추가했습니다(SA 모드, 4K page `oosserialdb` fixture 공유). 제품 코드는 바꾸지 않았습니다.
- OOS stub 분기: 서버 쪽에서 `locator_attribute_info_force ()` 로 serial 행을 기본 layout으로 다시 써서, 이전 OOS 빌드가 NEXT VALUE마다 했던 것처럼 comment를 OOS로 옮깁니다. 그 뒤 NEXT VALUE commit, rollback, 재시작 후 NEXT VALUE, cache block 기록, 종료 시 write-back을 실행합니다. 매번 stub 24바이트가 같은지, stub이 유효한 chain을 가리키는지, OOS 레코드 수가 같은지, comment를 읽을 수 있는지 확인합니다.
- DDL 병합 분기: `ALTER SERIAL ... INCREMENT BY 10` 은 READ COMMITTED에서 행을 workspace에 두고 commit 때 씁니다. 그 사이에 `serial_get_next_value ()` 로 서버에서 NEXT VALUE를 실행해 page의 `current_val` 을 앞으로 옮깁니다. commit 뒤 `current_val` 이 page 값(2)이고, 다음 값이 12이며, 행에 HAS_OOS가 없고 OOS 레코드가 늘지 않는지 확인합니다. inline comment 행과 OOS comment 행 두 경우를 다룹니다. 한 번도 발급하지 않은 serial에서는 첫 NEXT VALUE가 `started` 만 0에서 1로 바꾸므로, 이 경우 commit 뒤 `started` 가 1이고 다음 값이 11인지도 확인합니다.
- 테스트는 전제 조건도 확인합니다. 준비한 행에 HAS_OOS와 comment의 IS_OOS가 있는지, commit 전 page 행에 아직 ALTER가 쓰이지 않았는지 확인하므로 분기를 건너뛰면 실패합니다.

## Remarks

- 로컬 검증(debug 빌드, `-DUNIT_TEST_OOS=ON`): `ctest -R test_oos_sql_serial` 의 `test_oos_sql_serial`, `test_oos_sql_serial_rollback`, `test_oos_sql_serial_keep_form` 모두 통과했습니다. 전체 OOS ctest(81개)에서는 아래 두 바이너리에 속한 7개를 빼고 모두 통과했습니다.
- 변이 시험: (1) `heap_attrinfo_keep_column_form ()` 이 `reused_stub` 을 채우지 않으면 stub 테스트 2개가 실패합니다. (2) 병합을 끄면 DDL 테스트 2개가 실패합니다(`current_val` 1, 다음 값 11). (3) 병합 행을 keep-form 대신 기본 layout으로 만들면 DDL 테스트 2개가 실패합니다(HAS_OOS, OOS 레코드 +1). (4) 병합이 `started` 를 page에서 가져오지 않으면 첫 발급 테스트가 실패합니다(`started` 0, 값 1 재발급).
- `gha-ci` 는 ctest를 실행하지 않으므로 이 테스트는 PR CI에서 돌지 않습니다. 두 분기는 SQL만으로 실행할 수 없어 SQL/shell TC를 추가하지 않았습니다. CI 연동은 별도 결정이 필요합니다.
- 현재 `develop` 에서는 `test_oos_vacuum_server`, `test_oos_real_vacuum_server` 가 `heap_alloc_new_pages ()` 인자 변경(#8251)으로 컴파일되지 않습니다. 이 PR과 무관하며 #8895가 고칩니다. 그래서 로컬 ctest에서 해당 테스트는 실행되지 않았습니다(Not Run).
