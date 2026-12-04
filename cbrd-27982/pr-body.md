https://jira.cubrid.org/browse/CBRD-27982

## Purpose

- DROP TABLE로 지운 테이블의 heap 파일을 새 테이블이 재사용하면, vacuum이 새 테이블의 로그 레코드를 지운 테이블의 것으로 잘못 보고 건너뛸 수 있습니다.
- vacuum은 dropped-file 목록에 (VFID, D)를 두고, 그 VFID의 레코드 중 MVCCID가 D보다 작은 것은 건너뜁니다. D는 DROP이 커밋될 때의 다음 MVCCID입니다.
- AS-IS: 재사용 여부를 새 heap을 만드는 트랜잭션의 MVCCID로만 판정합니다. DROP 전에 MVCCID를 받고 아직 살아 있는 다른 트랜잭션이 새 테이블에서 OOS 컬럼을 UPDATE하면, vacuum이 그 회수 알림(`RVOOS_NOTIFY_VACUUM`)을 건너뛰고 버려진 OOS chain이 회수되지 않습니다.
- TO-BE: DROP 전에 MVCCID를 받은 트랜잭션이 모두 끝난 뒤에만 그 heap 파일을 재사용합니다. 그 전에는 새 heap 파일을 만듭니다.

## Implementation

- `file_tracker_item_reuse_heap ()` (`src/storage/file_manager.c`)이 dropped-file 판정에 생성 트랜잭션의 MVCCID 대신 전역 oldest visible MVCCID(`log_Gl.mvcc_table.get_global_oldest_visible ()`)를 씁니다.
  - 이 값은 활성 트랜잭션의 MVCCID보다 커지지 않습니다. 따라서 판정이 "지운 파일이 아님"이면, DROP 전에 MVCCID를 받은 활성 트랜잭션이 없습니다.
  - 생성 트랜잭션의 MVCCID 검사는 이 검사에 포함됩니다.
- 대상은 `DONT_REUSE_OID` 테이블(FILE_HEAP)의 heap 파일 재사용 경로입니다. 기본값인 `REUSE_OID` 테이블은 DROP할 때 파일을 없애므로 이 경로를 쓰지 않습니다.

## Remarks

- 회귀 테스트: `unit_tests/oos/test_oos_real_vacuum_server.cpp`에 `OosRealVacuum.PreDropTransactionUpdateInNewHeapIsReclaimed`를 추가하고 ctest `test_oos_real_vacuum_reused_heap`로 등록했습니다.
  - DROP 전 트랜잭션 T가 살아 있는 동안 새 heap이 지운 파일을 재사용하지 않는지, T가 UPDATE로 버린 chain을 vacuum이 회수하는지, T가 끝난 뒤 그 파일을 다시 재사용하는지 확인합니다.
  - 수정 전 코드에서는 새 heap이 지운 파일을 재사용했고, vacuum이 30초 안에 chain을 회수하지 않아 실패했습니다. 수정 후에는 5회 반복 모두 통과했습니다.
- 확인: debug 빌드의 ctest 83개가 모두 통과했습니다. SQL 테스트 `sql/_01_object/_02_class/_004_class_attribute`(36개, `create_table_reuseoid=no`로 테이블을 만들고 지우는 케이스 포함)도 모두 통과했습니다.
- 이 브랜치의 OOS 단위 테스트는 develop에서 빌드되지 않습니다. `heap_alloc_new_pages ()` 인자 변경을 반영하는 #8895가 필요하며, 로컬 확인은 그 패치를 함께 적용해 수행했습니다.
- 범위 밖: `file_create ()`가 지운 파일의 VFID를 새 파일에 다시 줄 때도 생성 트랜잭션의 MVCCID로만 판정합니다. 이 경로는 VFID를 고를 후보가 모두 막히면 파일 생성이 실패하므로, 같은 수정을 그대로 적용하지 않았습니다. 별도 이슈로 다룰 것을 제안합니다.
