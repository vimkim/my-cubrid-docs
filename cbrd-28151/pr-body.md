https://jira.cubrid.org/browse/CBRD-28151

## Purpose

- HA(고가용성) slave에서 `applylogdb`(로그 반영기)가 적용 위치를 `_db_ha_apply_info`에 저장하다 한 번 실패해도 복제가 멈추지 않게 합니다.
- AS-IS: 서버가 살아 있는데 저장 commit만 실패하면 저장 스레드가 끝나고 오류가 계속 남습니다. 그래서 `applylogdb` 프로세스는 살아 있지만 복제가 더 진행되지 않고, `fail_counter`에도 남지 않습니다.
- TO-BE: 서버가 내려간 경우에만 저장 스레드를 끝냅니다. 그 밖의 commit 실패는 되돌리고 `fail_counter`에 더한 뒤 다음 주기에 다시 저장합니다.

## Implementation

- `la_apply_info_store ()`: commit 실패도 UPDATE 실패처럼 abort하고 실패 수를 셉니다. 실패 수는 저장할 때 더하므로, 새 진행이 없는 재시도에도 반영됩니다. commit과 함께 되돌려진 병렬 적용 통계도 다음 저장 때 다시 씁니다.
- `la_apply_info_thread_main ()`: 서버 다운 오류일 때만 끝납니다.
- 저장 스레드를 띄우지 못한 경우: worker 결과를 거두는(retire) 도중에는 DB 작업을 하지 않고 저장 요청만 남깁니다. 메인 루프 맨 위의 `la_coordinator_store_requested_apply_info ()`가 마지막 시도 후 `ha_applylogdb_max_commit_interval_in_msecs`가 지나면 저장합니다. 모든 대기 경로가 이곳을 지나므로 master가 한가해도 저장되고, 실패하면 요청이 남습니다. `ha_replica_delay`나 `ha_replica_time_bound`로 적용을 멈추고 기다리는 동안에도 같은 방식으로 다시 시도합니다.
- `ha_writeset_trace_level` 1에서 저장 단계별 시간(update, 통계, commit, 마커 삭제)을 출력합니다.

## Remarks

- PR #8052에서 이미 저장을 별도 스레드로 옮겼으므로, 이 PR은 그 구조를 유지하고 남은 문제만 고칩니다.
- HA 상태를 바꾸기 전의 저장(`la_change_state ()`)은 지금처럼 commit 오류를 그대로 돌려받아 상태 변경을 알리지 않습니다.
- 검증(로컬):
  - 새 단위 테스트 `test_log_applier_apply_info` 10건 통과. 수정 전 코드에도 있는 함수만 쓰는 검사 4건(저장 스레드 3건, retire 중 DB 작업 1건)은 수정 전에 모두 실패했습니다. 기존 `test_log_applier*` 3개도 통과했습니다.
  - 2노드 HA(debug 빌드, 저장 주기 1초)에서 gdb로 저장 commit을 한 번 실패시키고 5초 뒤 insert: 수정 전에는 12초 동안 slave에 오지 않았고, 수정 후에는 스레드가 있을 때와 없을 때 모두 약 2초 안에 왔으며 `fail_counter`는 1이었습니다.
  - 같은 구성에서 2만 행 insert 후 master를 멈추면 `committed_lsa`가 마지막 트랜잭션까지 저장됐습니다.
  - 무부하 상태의 저장 commit은 초당 1회를 넘지 않았습니다(수정 전 0.70회, 수정 후 0.89회와 0.83회, 15초씩 1회 측정).
- 오류 주입이 있어야 재현되므로 SQL·shell 테스트케이스는 추가하지 않았습니다.
