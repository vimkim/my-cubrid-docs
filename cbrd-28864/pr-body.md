https://jira.cubrid.org/browse/CBRD-28864

## Purpose

- HA(고가용성) 서버가 `TO_BE_STANDBY`(standby 전환 대기) 상태일 때 `applylogdb`(로그 반영기) 상태 알림으로 조기에 `STANDBY`로 바뀌지 않고, 연결된 일반 클라이언트가 모두 빠져나간 뒤 안전하게 `STANDBY`로 전환되도록 수정합니다.
- AS-IS:
  - `css_check_ha_log_applier_working`의 조건식(`!= WORKING || != DONE`)이 항상 참이어서, 노드 2대 이상(`ha_Server_num_of_hosts >= 1`)에서는 항상 `false`를 반환하고, 노드 1대(`ha_Server_num_of_hosts == 0`)에서는 반대로 반복문이 돌지 않아 `applylogdb` 알림만으로 일반 클라이언트가 남아 있어도 즉시 `STANDBY`로 전환되고 쓰기가 차단됩니다.
  - 또한 `xboot_unregister_client ()`에서 `logtb_release_tran_index ()` 호출 전에 `CSECT_HA_SERVER_STATE` 보호 없이 `logtb_count_clients () == 1`을 검사하던 기존 경합 때문에, 유휴 클라이언트 2개 이상이 동시에 종료되면 마지막 클라이언트를 놓쳐 서버가 `TO_BE_STANDBY`에 고착될 수 있었습니다(노드 1대 구성에서는 위 `applylogdb` 경로 제거 시 우회 복구 경로까지 사라짐).
## TO-BE

- 2009년 도입 때부터 `#if 0`으로 꺼져 있던 `IDLE -> TO_BE_STANDBY` 경로의 잔여물인 `css_check_ha_log_applier_working`과 두 호출부를 제거하여, 호스트 수와 무관하게 `TO_BE_STANDBY` 상태에서는 일반 클라이언트가 모두 종료될 때까지 대기합니다.
- `css_check_ha_server_state_for_client ()`는 먼저 락 없이 `ha_Server_state`를 확인해 `TO_BE_STANDBY`가 아니면 즉시 반환하고, `tran_index` 해제 후 `TO_BE_STANDBY`이고 `logtb_count_clients (thread_p) == 0`일 때만 `CSECT_HA_SERVER_STATE` writer 래치를 획득해 재확인 후 `STANDBY`로 전이합니다(평시 연결 해제 및 `maintenance` 전환/`sync copylogdb` 커밋 지연 회피). 또한 `logtb_count_clients ()`가 2PC prepared loose end 트랜잭션(`isloose_end`)은 제외해 연결이 끊긴 2PC 트랜잭션 때문에 `TO_BE_STANDBY`에 고착되지 않도록 합니다.

## Implementation

- `src/connection/server_support.h`:
  - 등록/해제 호출 경로를 구분하는 열거형 `CSS_HA_STATE_CHECK_WHENCE` (`CSS_HA_STATE_CHECK_OTHERS`, `CSS_HA_STATE_CHECK_REGISTER_CLIENT`, `CSS_HA_STATE_CHECK_UNREGISTER_CLIENT`)를 정의하고 `css_check_ha_server_state_for_client ()` 인자 타입을 변경했습니다.
- `src/connection/server_support.c`:
  - `css_check_ha_log_applier_working` 선언 및 정의를 제거했습니다.
  - `css_transit_ha_server_state`의 전이표에서 `#if 0`으로 꺼져 있던 `HA_SERVER_STATE_IDLE -> HA_SERVER_STATE_TO_BE_STANDBY` 분기를 정리하고 `HA_SERVER_STATE_IDLE -> HA_SERVER_STATE_STANDBY`만 남겼습니다.
  - `css_change_ha_server_state`의 `HA_SERVER_STATE_STANDBY` 처리에서 무효였던 `orig_state == HA_SERVER_STATE_IDLE` 분기를 제거하고, `state == HA_SERVER_STATE_TO_BE_STANDBY && logtb_count_clients (thread_p) == 0` 조건으로 통일했습니다.
  - `css_notify_ha_log_applier_state`에서 `css_check_ha_log_applier_working ()` 호출 블록을 제거했습니다(`TO_BE_ACTIVE -> ACTIVE` 승격에 쓰이는 `css_check_ha_log_applier_done ()`은 유지).
  - `css_check_ha_server_state_for_client`에서 `ha_Server_state`를 락 없이 먼저 확인한 뒤 `HA_SERVER_STATE_TO_BE_STANDBY`일 때만 처리하고, `CSS_HA_STATE_CHECK_UNREGISTER_CLIENT` 경로는 `logtb_count_clients (thread_p) == 0`일 때 `CSECT_HA_SERVER_STATE` 아래에서 재확인 후 `HA_SERVER_STATE_STANDBY`로 전이하도록 변경했습니다.
- `src/transaction/boot_sr.c`:
  - `#if defined(SERVER_MODE)` 헬퍼 `boot_recheck_ha_state_after_release ()`를 추가해 `LOG_SYSTEM_TRAN_INDEX` 문맥에서(호출자 오류 스택 보존 옵션 포함) `css_check_ha_server_state_for_client (thread_p, CSS_HA_STATE_CHECK_UNREGISTER_CLIENT)`를 호출하도록 했습니다.
  - `xboot_unregister_client ()`에서 `BOOT_NORMAL_CLIENT_TYPE` 여부를 기록한 뒤 `logtb_release_tran_index ()` 이후에 재확인하도록 순서를 옮기고, `xboot_register_client ()`의 조기 `logtb_release_tran_index ()` 반환 경로 3곳(`status != CONN_OPEN`, `!claim_tran_index`, `CSS_HA_STATE_CHECK_REGISTER_CLIENT` 거절)에서도 동일하게 재확인하도록 보완했습니다.
- `src/transaction/log_tran_table.c`:
  - `logtb_count_clients ()`에서 `!tdes->isloose_end`를 함께 검사해, 클라이언트가 끊기며 남긴 2PC prepared loose end 트랜잭션을 일반 클라이언트 수에 포함하지 않도록 수정했습니다.

## Remarks

- `||`를 `&&`로 고치는 대안을 선택하지 않은 이유: `MAINTENANCE -> TO_BE_STANDBY` 전환 중에도 `applylogdb`는 서버에 연결해 `WORKING` 알림을 보낼 수 있으므로, `&&`로 바꾸면 유지보수용 일반 클라이언트가 트랜잭션을 끝내기 전에 조기 `STANDBY` 전환과 `logtb_disable_update ()`가 일어납니다.
- 검증(로컬 debug 및 release 빌드):
  - 신규 shell 테스트케이스 `cbrd_28864` (1-host `UNREGISTERED` 알림 및 2-host `WORKING` 알림 중 `to-be-standby` 유지, 클라이언트 종료·16개 유휴 `csql` 동시 종료·2PC prepared loose end 연결 종료 후 `standby` 전환, 클라이언트 0개 즉시 전환, `SYNCHRONIZED` 대기 및 조기 종료 `applylogdb` 재시도, access 로그 접속 증거 및 cleanup 확인): 수정 전 `0c73a2bab5` `debug` 빌드에서 Verdict 6(`to-be-standby` 고착) 실패 및 `683b9d6af798` `debug` 빌드에서 기존 항목 실패, 수정 후 `205ee22842` `debug` 3회 연속 및 `release` 빌드에서 8/8 항목 모두 통과.
  - F2(`max_connection_worker=4`, `ACCESS_MODE=RO` CAS 16개 열림 상태에서 `changemode -m maintenance`): `5.151초` 완료, 미종료 경고 0건.
  - F3(`max_connection_worker=1`, active 1-node + `copylogdb -m sync` + `csql` 동시 접속/해제 6루프, 20초): `713 commits`, `0 stalls`, `max_gap_sec=0.253`.
  - 기존 HA 회귀 shell 테스트케이스 `cbrd_28251` 통과(`debug` 빌드).
