https://jira.cubrid.org/browse/CBRD-29089

## Purpose

- 레코드 안의 OOS stub(행 밖에 저장한 값을 가리키는 24바이트 참조)이 손상됐을 때, 참조를 모으는 함수가 약속한 오류를 설정하지 않는 문제를 고칩니다. #8884(CBRD-26929)부터 생긴 회귀입니다.
- AS-IS: `heap_recdes_get_oos_refs()` 와 `heap_recdes_get_oos_references()` 가 오류를 설정하지 않고 `ER_FAILED`(-1)만 반환합니다. 반환 직후 `ASSERT_ERROR ()` 를 부르는 OOS 정리 코드(UPDATE/DELETE)는 debug 빌드에서 멈춥니다. 단위 시험 `test_oos_vacuum_server` 도 항상 실패합니다.
- TO-BE: 두 함수가 `ER_HEAP_OOS_BAD_INLINE_HEADER`(-1396)를 설정하고 반환합니다. 정상 레코드의 동작은 바뀌지 않습니다.

## Implementation

- `src/storage/heap_file.c` `heap_recdes_get_oos_slots()`: stub 해석에 실패하면 -1396을 설정하고 반환합니다. 두 함수가 모두 이 함수를 거치므로 한 곳만 고쳤습니다.
- stub 파서 `heap_oos_parse_inline_stub()` 은 오류를 설정하지 않는 설계 그대로 두었습니다. `checkdb` 등 다른 호출자는 각자 방식으로 오류를 보고합니다.
- `src/storage/heap_file.h`: 두 함수의 오류 계약이 같다는 주석을 추가했습니다.
- `src/transaction/locator_sr.c` `xlocator_force()`: insert가 실패한 뒤 정리할 Internal LOB 참조를 모으는 호출을 `er_stack_push ()` / `er_stack_pop ()` 으로 감쌌습니다. 이 호출에서 오류가 나도 원래 insert 오류가 바뀌지 않습니다.
- `unit_tests/oos/test_oos_reference_errors.cpp`: 시험 5개를 추가했습니다.
  - 손상된 stub 4개: 참조 수집, 아직 저장하지 않은 stub을 건너뛰는 경로, UPDATE/DELETE 정리 경로, 길이나 종류 값만 잘못된 stub
  - 정상 레코드 1개: 아직 저장하지 않은 stub만 있으면 오류 없이 빈 목록을 반환

## Remarks

- 정상 SQL로는 손상된 stub을 만들 수 없어 SQL/shell TC는 추가하지 않았습니다. TC 저장소 변경은 없습니다.
- 락, 로그/복구, 디스크 형식은 바뀌지 않습니다.
- vacuum은 손상된 stub을 만나면 기존대로 `assert_release` 에 걸립니다. 이 정책은 이 PR의 범위가 아닙니다.

### Test Plan

- debug 빌드(`UNIT_TEST_OOS=ON`), 전체 `ctest`: 101개 모두 통과했습니다. 중간에 멈추던 `test_oos_vacuum_server` 도 19개 시험을 끝까지 실행합니다.
- 참조 수집, 건너뛰는 경로, 정리 경로의 시험 3개는 수정 전 엔진에서 모두 실패합니다. 정리 경로 시험은 debug 빌드에서 `ASSERT_ERROR ()` 로 멈추는 것도 재현합니다.
- release 빌드: 바꾼 파일에서 컴파일 경고가 없고, 추가한 시험 5개가 통과했습니다. 기존 시험 `GrowthFailureDiscardsPartialOutput` 은 release에서 실패하지만, develop 엔진에서도 똑같이 실패합니다.
- `locator_sr.c` 변경은 코드로만 확인했습니다. insert 실패와 참조 수집 오류가 겹치는 상황의 시험은 없습니다.
- 현재 gha-ci는 OOS 단위 시험을 실행하지 않으므로 위 결과는 로컬에서 확인한 것입니다.
