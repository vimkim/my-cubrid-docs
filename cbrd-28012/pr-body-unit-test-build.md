https://jira.cubrid.org/browse/CBRD-28012

## Purpose

- develop에서 OOS unit test가 컴파일되지 않습니다. 두 PR이 각자는 맞았지만 병합 순서 때문에 서로 어긋났습니다.
- AS-IS: #8251(CBRD-27761)이 `heap_alloc_new_pages`에 `cubstorage::bestspace *` 인자를 더했습니다. 그 전에 rebase한 #8841(CBRD-28012)의 테스트는 예전 인자 5개로 이 함수를 불러, unit test를 켠 빌드가 실패합니다.
- TO-BE: 테스트의 호출 4곳이 새 인자를 넘겨 unit test 빌드가 다시 성공합니다.

## Implementation

- `unit_tests/oos/test_oos_vacuum_server.cpp`(1곳)와 `unit_tests/oos/test_oos_real_vacuum_server.cpp`(3곳)의 `heap_alloc_new_pages` 호출에 `NULL`을 넘깁니다.
- 이 테스트들은 heap 헤더와 heap 페이지의 latch 순서만 재현합니다. 새 페이지를 bestspace map에 등록할 필요가 없고, 함수는 `bestspace`가 `NULL`이면 map을 쓰지 않습니다.
- 엔진 코드는 바꾸지 않습니다.

## Remarks

- gha-ci는 unit test를 빌드하지 않아 develop CI에서는 이 오류가 드러나지 않았습니다.
- 검증: unit test를 켠 debug 빌드가 성공하고, ctest 82개가 모두 통과했습니다(`test_oos_vacuum_server`, `test_oos_real_vacuum_server` 포함).
- 같은 수정이 CUBRID/cubrid#8493의 develop 병합 커밋에도 들어 있습니다. 어느 쪽이 먼저 병합되어도 다른 쪽은 충돌 없이 같은 내용이 됩니다.
