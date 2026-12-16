https://jira.cubrid.org/browse/CBRD-29070

## Purpose

- OOS 동시 삽입 단위 테스트가 종료된 뒤 `cub_master` 프로세스가 남아 후속 설치와 재실행을 방해하지 않도록 정리합니다.
- AS-IS: `test_oos_concurrent_insert.py`가 `cubrid server start` 호출로 `cub_master`를 함께 기동한 뒤 `finally`에서 `cubrid server stop`만 실행해, 테스트가 끝난 뒤에도 `cub_master`가 남아 있습니다.
- TO-BE: 테스트가 직접 기동한 `cub_master`이고 실행 중인 다른 DB 서버가 없을 때만 `cub_commdb -A`로 `cub_master`를 종료하며, 기존에 실행 중이던 `cub_master`와 타 서버는 보존합니다.

## Implementation

- `unit_tests/oos/scripts/test_oos_concurrent_insert.py`:
  - `master_not_running()`, `running_servers()`, `status_with_output()`를 추가해 서버 기동 전 `cubrid server status` 출력(영문·한글 메시지 포함)으로 `cub_master` 기존 실행 여부를 기록합니다.
  - `finally` 정리 블록에서 `cubrid server stop` 후 테스트 전 `cub_master`가 꺼져 있었고 현재 실행 중인 다른 서버가 없으면 `cub_commdb -A`로 `cub_master`를 종료하고 종료 여부를 확인합니다.
  - `cubrid server start` 도중 실패한 경우에도 테스트가 띄운 `cub_master`가 남아 있으면 동일하게 정리합니다.
- `unit_tests/oos/scripts/test_oos_concurrent_insert_driver.py`:
  - 상태 파싱, 테스트 기동 마스터 종료, 기존 마스터 보존, 타 서버 실행 시 마스터 보존, 서버 시작 실패 시 마스터 정리까지 단위 테스트 5건(총 11건)을 추가했습니다.

## Remarks

- `unit_tests/oos/scripts/` 하위 파일만 수정했습니다.

### Test Plan

- `python3 -B unit_tests/oos/scripts/test_oos_concurrent_insert_driver.py -v`: 11 tests OK
- `ctest --test-dir build_preset_debug_gcc_unit -R 'test_oos_concurrent_insert|test_oos_fixture_lifecycle' --output-on-failure`: 7/7 passed (`test_oos_fixture_lifecycle`, `oos_setup_concurrent_db`, `test_oos_concurrent_insert_1..3`, `oos_cleanup_concurrent_db`, `test_oos_concurrent_insert_driver`), 종료 후 해당 설치 경로의 잔존 `cub_master` 없음 및 재설치(`cmake --install`) 정상 완료 확인
