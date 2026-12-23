https://jira.cubrid.org/browse/CBRD-28428

## Purpose

- `csql -S --skip-vacuum`에서 실행한 `VACUUM`(지워진 이전 버전 데이터를 정리하는 작업)을 Ctrl-C로 중단하면, 정리가 끝나지 않았는데도 성공으로 표시되는 문제를 고칩니다.
- AS-IS: `xvacuum ()`이 log block 사이에서 중단을 확인하면 `NO_ERROR`를 돌려줍니다. csql은 `Execute OK. ... Committed.`를 출력합니다. Ctrl-C가 vacuum 안의 page fix(페이지를 메모리에 고정하는 동작)에 걸리면 csql이 비정상 종료하기도 합니다.
- TO-BE: 처리할 block을 남기고 멈추면 `ERROR: Has been interrupted.`로 끝납니다. 끝낸 block은 저장되고, 남은 block은 다음 vacuum이 처리합니다.

## Implementation

- `src/query/vacuum.c`
  - `xvacuum ()`: log block 사이에서 중단을 확인하면 `ER_INTERRUPTED`를 세우고 돌려줍니다.
  - `xvacuum ()`: 실행하는 동안 암묵적인 중단 확인을 끕니다. 마지막 partial block이 이미 쓰던 방식을 전체로 넓힌 것입니다. 이제 중단은 log block 사이와 로그 레코드 사이, 두 곳에서만 받습니다.
  - `vacuum_process_log_block ()`: partial block은 지금처럼 중단하지 않도록 조건을 `!sa_mode_partial_block`으로 바꿨습니다.
- `unit_tests/oos/test_vacuum_sa_interrupt.cpp`: 중단된 `VACUUM` 문이 실패하고, 같은 세션의 다음 `VACUUM`이 끝까지 처리하는지 확인합니다. 실행 뒤 중단 확인 설정이 복원되는지도 확인합니다. 신호나 시간에 의존하지 않습니다.

## Remarks

- 서버 모드의 동작은 바뀌지 않습니다. 바뀐 코드는 모두 `SA_MODE`에서만 컴파일됩니다.
- 중단 요청은 처리 중인 로그 레코드나 block의 heap 정리가 끝난 뒤에 받습니다. 마지막 확인 뒤에 들어온 Ctrl-C는 `VACUUM`을 멈추지 않습니다. 이때는 정리를 모두 끝내고 `Execute OK`로 끝납니다.

### Test Plan

release 빌드에서 gdb로 중단 플래그를 세워 확인했습니다. 숫자는 `vacuumdb --dump`의 첫 참조 로그 페이지이고, 모두 처리하면 527입니다.

| 중단 위치 | 수정 전 | 수정 후 |
| --- | --- | --- |
| log block 사이 | `Execute OK`, 310 → 310 | 중단 오류, 310 → 310 |
| 첫 page fix | SIGSEGV | 중단 오류, 310 → 310 |
| heap page fix | 모두 처리하고도 중단 오류, 310 → 527 | 중단 오류, 310 → 341 |

- 모든 경우에 이후 `vacuumdb -S`가 527까지 처리했고, `checkdb -S`는 오류가 없습니다.
- `ctest -R test_vacuum_sa_interrupt` (debug): 수정 후 통과, 수정 전 실패.
- 전체 unit test에서 `test_oos_vacuum_server`가 실패합니다. 이 PR의 변경을 뺀 빌드에서도 같은 위치에서 실패합니다.
- SQL·shell 테스트케이스는 추가하지 않았습니다. 중단을 이 시점에 정확히 맞추려면 오류 주입이 필요합니다.
