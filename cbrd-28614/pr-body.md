https://jira.cubrid.org/browse/CBRD-28614

## Purpose

- 파티션 테이블에서 OOS 컬럼을 바꾸지 않는 UPDATE가 OOS 값을 매번 다시 쓰지 않게 합니다.
- AS-IS: 일반 테이블은 UPDATE가 대입하지 않은 OOS 컬럼의 스텁(24바이트 참조)을 그대로 복사하지만(CBRD-27230), 파티션 테이블은 이 재사용에서 빠져 있어 `SET n = n + 1` 만 해도 행의 OOS 값 전체를 새로 씁니다. 그만큼 로그와 OOS 공간이 늘어납니다.
- TO-BE: 행이 같은 파티션에 남으면 일반 테이블처럼 스텁을 재사용합니다. 행이 다른 파티션으로 옮겨 가면 지금처럼 값을 대상 파티션의 OOS 파일에 새로 씁니다.

## Implementation

- `locator_attribute_info_force ()`: MVCC UPDATE이면 파티션 여부와 관계없이 `reuse_oos_stubs` 를 켭니다.
- `heap_oos_finalize_record ()`: 재사용한 스텁이 가리키는 OOS 파일의 클래스와 행이 실제로 들어갈 클래스가 다르면(파티션 이동 등), 그 값을 읽어 대상 클래스의 OOS 파일에 새 체인으로 씁니다. 옛 버전이 체인을 붙잡고 있고 행은 잠겨 있으므로 읽는 동안 체인이 회수되지 않습니다. 재사용 표시가 없는 디스크 스텁은 지금처럼 거부합니다.
- 같은 파티션은 같은 heap이므로 버려진 체인의 회수(postpone → vacuum)와 HA 복제의 재사용 마커는 일반 테이블 경로를 그대로 탑니다.
- `heap_pending_record::reuses_stubs ()` 를 추가하고 관련 주석을 고쳤습니다.

## Remarks

- 재현(debug 빌드, 100,000바이트 무작위 `BIT VARYING`, `UPDATE t SET n = n + 1 WHERE id = 1` 10번, `SHOW LOG HEADER` 의 `Current_append` 페이지 차이):

  | 테이블 | 수정 전 | 수정 후 |
  | --- | --- | --- |
  | 일반 | 0쪽 | 0~1쪽 |
  | HASH / RANGE / LIST 2 파티션 | 66 / 67 / 69쪽 | 0 / 0 / 0쪽 |

  행을 다른 파티션으로 옮긴 뒤와 vacuum 뒤에도 모든 값이 원본과 같고, `cubrid checkdb` 가 통과합니다.
- 단위 테스트(`unit_tests/oos/test_oos_update_reuse_server.cpp`): 기존 `PartitionedClassWritesNewChains` 를 HASH/RANGE/LIST 재사용 테스트로 바꾸고, 같은 파티션 안의 파티션 키 변경, 파티션 이동, vacuum 회수, HA 복제 항목 테스트를 추가했습니다. 수정 전 빌드에서는 재사용 테스트 6개가 실패하고, 수정 후 `ctest` 82개가 모두 통과합니다.
- 로컬 `ctest` 빌드에는 develop에서 컴파일되지 않는 OOS vacuum 단위 테스트 2개를 고치는 #8895 (CBRD-28605)를 임시로 적용했습니다. 이 PR에는 포함하지 않았습니다.
- SQL 회귀: `cubrid-testcases` `sql/_01_object/_09_partition/_004_manipulation` (파티션 DML 867개, UPDATE와 파티션 이동 포함)이 모두 통과했습니다. 전체 회귀는 PR CI로 확인합니다.
- `INSERT ... ON DUPLICATE KEY UPDATE` 는 파티션 테이블에서 루트 클래스의 속성 정보로 행을 만들므로 위의 복사 경로를 타고 지금처럼 값을 새로 씁니다. 같은 파티션과 파티션 이동 모두 값이 원본과 같음을 확인했습니다. 이 경로의 재사용은 후속 과제입니다.
- TC 변경은 필요하지 않습니다.
