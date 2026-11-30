https://jira.cubrid.org/browse/CBRD-28012

## Purpose

- non-MVCC heap UPDATE·DELETE(예: `ALTER ... CHANGE/MODIFY` 의 in-place UPDATE)는 버린 OOS chain의 회수 의도(reclaim intent)를 기록할 때 OOS 파일 ID(VFID)를 heap header 페이지에서 읽습니다.
- 이때 호출자는 heap 데이터 페이지(home, relocation이면 forward도)를 WRITE로 쥐고 있습니다. 반대로 `heap_alloc_new_pages`·`heap_remove_page_on_vacuum` 은 header를 먼저 잡고 데이터 페이지를 잡습니다. page latch에는 deadlock 탐지가 없어서 두 스레드가 latch timeout까지 서로를 기다릴 수 있습니다.
- AS-IS: `heap_oos_delete_unreferenced` 가 데이터 페이지를 쥔 채 heap header를 무조건(unconditional) 기다립니다.
- TO-BE: DML은 페이지를 더 잡지 않고 회수 의도에 heap 파일 ID(HFID)만 남깁니다. OOS VFID는 페이지를 쥐지 않은 commit 시점의 postpone이 찾습니다.

## Implementation

- 이슈의 두 후보 중 ①(MVCC 경로 `oos_log_update_drop_intent` 처럼 HFID를 넣고 나중에 VFID를 찾음)을 택했습니다. 회수 의도 payload(`oos_reclaim_intent_header`)에는 이미 `heap_hfid` 필드가 있어서 log record 형식은 바뀌지 않습니다. ②(nowait 시도 후 페이지를 놓고 다시 잡기)는 slot을 읽은 뒤인 update·delete 4개 경로 중간에서 페이지를 놓고 다시 검증해야 해서 훨씬 침습적입니다.
- `oos_log_heap_reclaim_intent` (새 함수): VFID 없이 HFID를 담은 `RVOOS_RECLAIM_POSTPONE` 을 기록합니다. `heap_oos_delete_unreferenced` 가 이 함수를 쓰고, header를 읽던 `heap_oos_resolve_vfid` 는 지웠습니다.
- `oos_rv_reclaim_on_postpone`: VFID가 비어 있으면 heap header에서 찾은 뒤 회수합니다. interrupt를 끄고 latch 대기를 강제한 기존 구간 안에서 찾습니다. header 읽기 실패는 다른 회수 실패처럼 fail-stop(재시작 시 postpone 재실행)이고, heap에 OOS 파일이 없으면 malformed intent처럼 보고만 하고 chain을 남깁니다.
- 회수 시점·대상은 그대로입니다. 같은 unit이 commit하면 같은 chain을 회수하고, abort·savepoint rollback은 의도를 버립니다. vacuum REMOVE 의도(VFID를 이미 가짐)는 바뀌지 않습니다.

## Remarks

- 확인한 전제: postpone은 transaction commit 또는 restart recovery에서 실행되므로 heap 데이터 페이지를 쥐지 않습니다. non-MVCC heap UPDATE·DELETE를 감싼 채 일찍 commit하는 system operation은 찾지 못했습니다(`locator_sr.c`, `serial.c` 확인). 같은 transaction의 DROP TABLE은 heap 파일을 더 나중의 postpone으로 지우므로 찾는 시점에 heap header가 남아 있습니다.
- Reviewer decisions: 의도에 VFID가 없는 `RVOOS_RECLAIM_POSTPONE` 을 이 변경 이전 바이너리는 해석하지 못합니다. OOS가 아직 릴리스 전이라 호환 처리는 넣지 않았습니다.
- 테스트: `unit_tests/oos/test_oos_eager_diagnostics.cpp` 의 interrupt 테스트를 바꿨습니다. interrupt가 걸린 스레드도 `heap_oos_delete_unreferenced` 가 성공하므로(페이지 fix가 없다는 증거) commit이 chain을 회수합니다. OOS 파일이 없는 heap을 가리키는 의도는 fail-stop 없이 보고되고 chain이 남는 테스트를 추가했습니다.
- 검증: debug 빌드(`UNIT_TEST_OOS=ON`)에서 등록된 ctest 74개를 실행해 73개가 통과했습니다. 실패한 1개(`test_oos_update_reuse_rollback` 의 `TransactionRollbackKeepsTheChains`)는 이 변경이 지나지 않는 MVCC UPDATE 경로입니다. 차이는 vacuum이 지운 insert MVCCID뿐이었고, 같은 테스트를 3번 다시 실행해 모두 통과했습니다. 회귀 suite는 CI(`/run all`)로 확인합니다.
