https://jira.cubrid.org/browse/CBRD-28428

backport #9456

## Purpose

- `csql -S --skip-vacuum`에서 실행한 `VACUUM`(지워진 이전 버전 데이터를 정리하는 작업)을 Ctrl-C로 중단하면, 정리가 끝나지 않았는데도 성공으로 표시되는 문제를 release/11.4에서도 고칩니다.
- AS-IS: log block 사이에서 중단되면 `Execute OK`가 출력됩니다. 첫 page fix(페이지를 메모리에 고정하는 동작)가 중단을 받으면 csql이 SIGSEGV로 종료됩니다.
- TO-BE: 처리할 block을 남기고 멈추면 `ERROR: Has been interrupted.`로 끝납니다. 끝낸 block은 저장되고, 남은 block은 다음 vacuum이 처리합니다.

## Implementation

- `src/query/vacuum.c`: #9456과 같은 변경입니다. 충돌 없이 적용됩니다.
- `unit_tests/vacuum`: #9456의 단위 테스트를 옮겼습니다. release/11.4에는 `unit_tests/oos`가 없어 새 디렉터리에 두었고, `-DUNIT_TEST_VACUUM=ON`일 때만 빌드합니다.
  - googletest를 쓰지 않습니다. 테스트 전용 DB를 임시 디렉터리에 만들고 끝나면 지웁니다.
  - release/11.4에 없는 `vacuum_sa_is_complete ()` 대신 로그 헤더의 `mvcc_op_log_lsa`로 완료 여부를 확인합니다.

## Remarks

- 서버 모드의 동작은 바뀌지 않습니다. 바뀐 엔진 코드는 모두 `SA_MODE`에서만 컴파일됩니다.
- 마지막 중단 확인 뒤에 들어온 Ctrl-C는 `VACUUM`을 멈추지 않습니다. 이때는 정리를 모두 끝내고 `Execute OK`로 끝납니다.

### Test Plan

release 빌드에서 gdb로 중단 플래그를 세워 확인했습니다. 수정 전은 `4740732056`입니다.

| 중단 위치 | 수정 전 | 수정 후 |
| --- | --- | --- |
| log block 사이 (첫 번째, 세 번째 확인) | 작업을 남기고 `Execute OK` | 중단 오류 |
| heap 정리 직전 | 모두 처리하고 `Execute OK` | 중단 오류 |
| `xvacuum ()` 시작 | SIGSEGV | 중단 오류 |

- 수정 후에는 모든 경우에 남은 작업이 보존됩니다. 이어서 실행한 `vacuumdb -S`와 `checkdb -S`는 오류가 없습니다.
- `ctest -R test_vacuum_sa_interrupt`: 수정 후 debug와 release에서 통과, 수정 전 release에서 실패(SIGSEGV).
- 기존 shell 테스트케이스 `cbrd_28196`, `cbrd_23712`, `cbrd_23881_vacuumdb_dump`, `cbrd_24882/vacuumdb`: debug 빌드에서 통과.
- SQL·shell 테스트케이스는 추가하지 않았습니다. 중단을 이 시점에 정확히 맞추려면 오류 주입이 필요합니다.

### CI 실패 원인

CircleCI의 `build`는 통과했고 테스트 97건이 실패했습니다. 이 PR이 만든 실패는 아니라고 판단합니다.

- `test_medium` 3건, `test_sql` 92건, `test_plcsql`의 `_01_general_serial`: 숫자 출력 형식만 답지와 다릅니다(예: 답지 `0E-15`, 실제 `0.000000000000000`). CI 설정만 바꾼 #9092에서도 같은 테스트가 같은 메시지로 실패했습니다. #9092는 원인을 테스트 도구 변경(CUBRID/cubrid-testtools#820)으로 설명합니다.
- `test_plcsql`의 `cbrd-27633/05_derived_table_order_by_alias_and_union_group_by_alias`: 원인은 **추정**입니다. #8479(CBRD-27584의 11.4 백포트)가 아직 머지되지 않아 실패하는 것으로 보입니다. [테스트 작성자가 예고한 오류](https://github.com/CUBRID/cubrid-testcases/pull/4155#issuecomment-7372864903)(`-889`, 구문 오류)와 같습니다. #8479를 적용해 확인하지는 않았습니다.
