https://jira.cubrid.org/browse/CBRD-28268

## Purpose

- `oos_trigger_threshold`의 허용 범위는 DB 페이지 크기에 따라 다릅니다(4K는 988~3948, 16K는 4060~16236, 0은 자동값).
- AS-IS: `createdb -r`(같은 이름의 기존 DB를 지우고 새로 만드는 옵션)은 기존 DB 볼륨을 먼저 지운 뒤에 이 범위를 검사합니다. 값이 범위를 벗어나면 새 DB는 만들어지지 않고, `databases.txt`에는 열 수 없는 항목만 남습니다. 콘솔에는 "Unable to create volumes"만 나옵니다.
- TO-BE: `createdb`는 무엇을 지우거나 만들기 전에, 새 DB의 페이지 크기로 범위를 검사합니다. 범위를 벗어나면 파라미터 이름이 담긴 오류로 실패하고, 기존 DB와 `databases.txt`는 그대로 남습니다.

## Implementation

- `src/storage/heap_file.c`: 범위 계산(자동 목표값과 heap 페이지 최대 레코드 길이)이 페이지 크기를 인자로 받도록 나눴습니다. 기존 함수는 현재 페이지 크기로 이 계산을 그대로 부릅니다. 같은 식을 새로 쓰지 않았습니다.
- 새 함수 `heap_oos_check_trigger_threshold_for_page_size (io_page_size)`를 추가했습니다. 이를 위해 `spage_max_record_size_for_page_size ()`(`slotted_page.c`)와 `db_user_page_size_for_io_page_size ()`(`storage_common.c`)를 추가했고, 기존 `spage_max_record_size ()`와 `db_set_page_size ()`는 이 함수를 씁니다.
- `xboot_initialize_server ()`(`src/transaction/boot_sr.c`): 시스템 파라미터를 읽은 직후, `boot_remove_all_volumes ()`보다 먼저 `db_desired_pagesize`로 검사합니다. `boot_create_all_volumes ()` 안의 기존 검사는 그대로 둡니다.
- `createdb -r`은 새 함수 `boot_load_new_db_parameters ()`로 새 DB의 페이지 크기를 설정하고 `[common]`과 `[@DB명]` 파라미터를 읽습니다. 기존 DB를 지우기 전에 한 번 불러, 새 DB에 맞지 않는 값(예: 4K 페이지에서 범위를 벗어나는 `index_scan_oid_buffer_size=256K`)이면 그때 멈춥니다. 지운 뒤에 한 번 더 부릅니다. `boot_remove_all_volumes ()`가 기존 DB의 페이지 크기를 설정하고 DB 이름 없이 파라미터를 다시 읽어 `[common]` 값이 `[@DB명]` 값을 덮어쓰기 때문입니다. `boot_remove_all_volumes ()` 자체는 바꾸지 않았습니다. `deletedb`, `copydb -r`도 이 함수를 쓰기 때문입니다.
- `unit_tests/oos/scripts/test_oos_trigger_threshold.sh`에 `replace` 모드와 ctest `test_oos_trigger_threshold_replace`를 추가했습니다.

## Remarks

- 새 테스트는 다음을 확인합니다. (1) 4K DB에 3949로 `createdb -r` 하면(`[common]`이든 `[@DB명]`이든) 실패하고, 출력에 `oos_trigger_threshold`가 나오며, `databases.txt`가 바뀌지 않고, 기존 DB와 행이 그대로 열립니다. (2) `-r` 없는 `createdb`도 3949로 실패하고 DB를 등록하지 않습니다. (3) `[common]`이 8192이고 `[@DB명]`이 2000이면 4K DB 교체가 성공합니다. (4) 8192(4K에서는 범위 밖, 16K에서는 범위 안)로 4K DB를 `--db-page-size=16K`로 교체하면 성공합니다. 즉 교체될 DB가 아니라 새 DB의 페이지 크기로 검사합니다. (5) `[@DB명]`의 `index_scan_oid_buffer_size=256K`로 4K DB를 16K DB로 교체하면 성공하고, 반대로 16K DB를 4K DB로 교체하면 실패하고 16K DB가 남습니다. (6) `copydb -r`은 대상 DB의 `[@DB명]` 값이 원본 DB에 맞지 않아도 성공합니다(`test_oos_trigger_threshold_copy`).
- debug 빌드에서 `test_oos_trigger_threshold`, `_system`, `_replace`, `_copy`가 모두 통과했습니다. 사전 검사를 되돌리면 (1)이, 다시 읽기를 빼면 (3)이 실패하는 것도 확인했습니다.
- `-r`이 없는 `createdb`도 이제 볼륨을 만들기 전에 같은 오류 코드로 실패합니다. 전에는 볼륨을 만든 뒤 실패하고 정리했습니다.
- Reviewer decisions: `ER_PRM_BAD_VALUE` 메시지에 페이지 크기별 허용 범위를 넣는 것(리뷰 F4)은 범위 밖으로 두었습니다. 새 오류 코드가 필요하기 때문입니다.
