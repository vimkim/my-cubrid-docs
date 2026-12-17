https://jira.cubrid.org/browse/CBRD-29074

## Purpose

- 레코드 안의 OOS stub(행 밖에 저장한 값을 가리키는 24바이트 참조) 위치를 검사하는 식이 정수 overflow로 통과할 수 있습니다. 손상된 레코드에서 레코드 밖 메모리를 읽게 되므로 고칩니다.
- AS-IS: 4바이트 가변 offset(VOT 항목)이 `INT_MAX` 근처로 손상되면 `header_size + next_offset` 또는 `next_offset - this_offset` 이 넘칩니다. 그러면 `heap_recdes_get_oos_inline_stub()` 이 레코드에서 약 2GB 떨어진 주소를 `NO_ERROR` 와 함께 돌려줍니다. OOS 레코드 펼치기 경로도 같은 방식으로 레코드 밖을 읽거나 약 2GB 복사를 시도합니다.
- TO-BE: offset 값이 무엇이든 넘치는 식이 없고, 레코드 밖을 가리키는 offset은 오류로 거부합니다. 정상 레코드의 판정은 바뀌지 않습니다.

## Implementation

- `src/storage/heap_file.c` `heap_recdes_get_oos_inline_stub()`: 시작 offset을 먼저 "레코드에 남은 바이트 - 24" 이하로 제한하고, 끝 offset은 "시작 + 24" 와 같아야 하도록 바꿨습니다. overflow가 없는 입력에서는 기존 식과 같은 판정입니다.
- `src/storage/heap_oos.cpp` `heap_oos_parse_stubs()`: stub을 읽기 전에 위 함수로 위치를 먼저 검사합니다. 이전에는 `header_size + offset` 위치를 검사 없이 읽었습니다.
- `src/storage/heap_oos.cpp` `heap_oos_compute_layout()`: offset끼리 빼거나 더하기 전에 크기를 먼저 비교합니다.
- `unit_tests/oos/test_oos_boundaries.cpp`: 테스트 2개를 추가했습니다.
  - stub 위치 검사: 정상 stub, 1바이트 잘린 stub, overflow 입력 3가지
  - 레코드 펼치기: 정상, 레코드 앞쪽 stub offset, `INT_MAX` 근처 끝 offset

## Remarks

- 정상 SQL로는 이런 offset을 만들 수 없습니다. 레코드가 손상된 경우에만 해당하므로 SQL/shell TC는 추가하지 않았고, TC 저장소 변경도 없습니다.
- 락, 로그/복구, 디스크 형식, 에러 코드는 바뀌지 않습니다.
- `heap_oos_compute_layout()` 의 거부 경로는 기존대로 `assert_release` 를 씁니다. 그래서 debug 빌드에서는 해당 경우를 death test로 확인합니다.

### Test Plan

- `ctest -R '^test_oos_boundaries$'` (debug, `UNIT_TEST_OOS=ON`): 수정 전 바이너리에서는 새 stub 위치 테스트가 실패하고 펼치기 테스트는 SegFault로 끝났습니다. 수정 후에는 10개 테스트가 모두 통과합니다.
- `heap_oos_compute_layout()` 수정만 되돌리면 death test가 실패합니다(assert 메시지 없이 복사 중에 비정상 종료). 따라서 이 테스트는 새 검사를 구분합니다.
- 설정된 전체 단위 테스트(`ctest`, 100개): 97개 통과. 실패 3개는 이 변경과 관계가 없습니다.
  - `test_oos_trigger_threshold` 와 `test_oos_concurrent_insert_3` 은 호스트 부하로 60초 제한을 넘겼고, 다시 실행하자 통과했습니다.
  - `test_oos_vacuum_server` 의 `HeapRecdesGetOosRefsRejectsShortFieldBeforeAnotherAttribute` 는 `ER_HEAP_OOS_BAD_INLINE_HEADER` 를 기대하지만 `ER_FAILED` 를 받습니다. 코드를 확인한 결과 #8884가 `heap_recdes_get_oos_slots()` 의 오류 반환을 바꾼 뒤로 develop에서도 같은 결과가 나옵니다. 이 입력에서는 수정 전과 후의 stub 검사가 모두 `ER_FAILED` 를 반환하므로, 이 PR은 결과를 바꾸지 않습니다.
