https://jira.cubrid.org/browse/CBRD-27874

## Purpose

- OOS 레코드를 다루는 두 경로가 가변 offset table(VOT, 가변 길이 컬럼의 시작 위치 표)을 레코드 길이 검사 없이 읽습니다.
- AS-IS: `heap_midxkey_get_oos_extra_size()`와 `locator_fixup_oos_oids_in_recdes()`는 경계를 검사하는 stub 접근 함수보다 먼저 `OR_VAR_IS_NULL()`을 호출합니다. 복제 경로는 header와 VOT 엔트리도 검사 없이 읽습니다. 잘린 레코드가 들어오면 레코드 밖을 읽을 수 있습니다.
- TO-BE: 두 경로 모두 header와 컬럼 양끝의 VOT 엔트리 두 개가 레코드 안에 있는지 먼저 확인한 뒤 NULL·OOS 여부를 판정합니다.

## Implementation

- 두 경로가 다른 OOS 경로에서 이미 쓰는 `heap_recdes_get_var_offset_pair()`로 VOT 엔트리를 읽습니다. 이 함수는 header, offset 크기, 두 엔트리의 위치를 검사합니다.
- 검사에 실패하면 각 함수의 기존 계약을 따릅니다.
  - `heap_midxkey_get_oos_extra_size()`: 0을 반환합니다. 기존의 잘못된 stub 처리와 같고, 손상은 값을 실제로 읽을 때 오류로 보고됩니다.
  - `locator_fixup_oos_oids_in_recdes()`: `ER_HA_GENERIC_ERROR`("malformed variable offset table ...")로 실패하고 레코드를 수정하지 않습니다.
- 정상 레코드의 NULL 판정(flag를 제거한 offset이 같음)과 OOS 판정은 바뀌지 않습니다.
- 복제 경로에서 byte/short offset만 처리하던 switch를 없앴습니다. 4바이트 offset VOT도 공용 reader로 처리합니다.
- 단위 테스트 연결 함수 `bridge_heap_midxkey_get_oos_extra_size()`(`CUBRID_UNIT_TEST_ENABLED` 전용)를 추가했습니다.

## Remarks

- 새 단위 테스트(`unit_tests/oos/test_oos_server.cpp`):
  - `ReplicaFixupRejectsTruncatedVariableOffsetTable`: VOT 중간, header 끝, header 중간에서 잘린 레코드를 오류로 거부하고 바이트를 바꾸지 않는지 확인합니다.
  - `MidxkeyOosExtraSizeChecksVariableOffsetTableBounds`: 정상 레코드는 OOS 길이(1000)와 NULL(0)을 그대로 돌려주고, 잘린 레코드는 0을 돌려주는지 확인합니다.
- 검증: debug 빌드에서 `ctest --no-tests=error -R oos` 실행 결과 73개 테스트 모두 통과(새 테스트 2개 포함).
- 범위 밖: JIRA 댓글에 적힌 midxkey 크기 `int` 합산 overflow는 이 PR에서 다루지 않습니다. ADD COLUMN 뒤 최신 representation 위치로 읽는 문제는 CBRD-28254가 이미 고쳤습니다.
