https://jira.cubrid.org/browse/CBRD-28550

## Purpose

- 서버는 OOS(행 밖에 따로 저장한 긴 값) 레코드를 클라이언트로 보낼 때, 행 안의 inline stub(값의 위치와 전체 길이를 담은 작은 참조)을 실제 값으로 바꿔 copy area(클라이언트로 보내는 버퍼)에 담습니다.
- AS-IS: `heap_record_replace_oos_oids ()`는 OOS chunk를 모두 읽은 뒤에야 copy area 크기와 비교해 `S_DOESNT_FIT`을 반환합니다. 클라이언트는 area를 키워 다시 요청하므로, copy area보다 큰 행은 같은 chain을 두 번 읽습니다.
- TO-BE: inline stub의 값 길이로 확장 크기를 먼저 계산합니다. 맞지 않으면 chunk를 읽기 전에 `S_DOESNT_FIT`을 반환하고, chain은 재시도에서 한 번만 읽습니다.

## Implementation

- `src/storage/heap_oos.cpp`
  - `heap_oos_parse_stubs ()`: stub에서 chain 참조와 값 길이만 읽습니다. chunk는 읽지 않습니다.
  - `heap_oos_compute_layout ()`: stub의 길이로 확장된 레코드 길이를 계산합니다.
  - `heap_oos_expansion_doesnt_fit ()`: `S_DOESNT_FIT` 조건을 한 곳에 모았습니다. 기존 `heap_oos_build_record ()`의 두 분기와 같은 조건이며, 이제 chunk를 읽기 전에 검사합니다. `heap_oos_build_record ()`는 이 조건을 assert로만 확인합니다.
  - `heap_oos_read_values ()`: 레코드가 area에 맞을 때만 `oos_read_many ()`를 호출합니다.
- 확장 결과 바이트와 `S_DOESNT_FIT` 프로토콜(필요한 크기를 음수 `recdes.length`로 반환)은 바뀌지 않습니다.

## Remarks

- 테스트: `unit_tests/oos/sql/test_oos_sql_visible_version.cpp`에 테스트 2개를 추가하고 1개를 보강했습니다.
  - `S_DOESNT_FIT`일 때 chain을 읽지 않는지, 알려 준 크기가 실제 확장 길이와 같은지 확인합니다.
  - 재시도 결과가 scan cache 영역에 확장한 결과와 바이트 단위로 같은지 확인합니다.
  - `db_get` (`xlocator_fetch`)으로 64KB OOS 행을 가져올 때 `oos_read_many ()`가 한 번만 호출되는지 확인합니다.
  - 수정 전 코드에서는 이 세 테스트가 실패합니다.
- 로컬 검증 (debug 빌드): ctest 80개(대부분 `UNIT_TEST_OOS` 테스트와 fixture) 통과, OOS SQL 회귀 `sql/_36_guava/cbrd_26659` 28개 통과, OOS shell 회귀 6개 통과.
- 측정 (CS 모드, 64KB OOS 값을 가진 행 100개, 서버의 `oos_read_many ()` 호출 수):
  - UPDATE trigger가 있는 테이블의 UPDATE (클라이언트가 행마다 객체를 fetch): 400 → 200회, data page fetch 약 41.8K → 37.2K
  - `cubrid unloaddb -C`: 104 → 100회, data page fetch 3900 → 3828, unload 결과 파일은 동일
- 동작 차이: area에 맞지 않는 행의 chain이 손상되어 있으면, 오류가 첫 시도가 아니라 재시도에서 보고됩니다. 호출자가 받는 최종 결과(`S_ERROR`)는 같습니다.
