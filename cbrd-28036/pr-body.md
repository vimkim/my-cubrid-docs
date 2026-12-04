https://jira.cubrid.org/browse/CBRD-28036

## Purpose

- OOS 파일의 성장(growth lock)을 기다리는 스레드가 질의 취소와 서버 종료에 응답하게 합니다. Growth lock은 한 OOS 파일에서 빈 페이지 회수 검사와 새 페이지 할당을 한 스레드만 하게 하는 파일별 잠금입니다.
- AS-IS: `oos_reclaim_claim_growth ()` 는 다른 성장자가 끝나기를 시간 제한 없는 `pthread_cond_wait ()` 로 기다리고 인터럽트를 확인하지 않습니다. 취소된 질의나 종료 중인 서버의 스레드가 앞선 성장자의 회수 검사와 `file_alloc` 이 끝날 때까지 기다립니다.
- TO-BE: 대기 중인 스레드는 기다리기 전과 100ms마다 트랜잭션의 인터럽트를 확인하고, 인터럽트가 있으면 `ER_INTERRUPTED` 로 대기를 끝냅니다.

## Implementation

- `oos_reclaim_claim_growth ()`: `pthread_cond_timedwait ()` 로 100ms(`OOS_RECLAIM_GROWTH_WAIT_MSECS`)마다 깨어나고, 기다리기 전마다 `logtb_is_interrupted ()` 를 확인합니다. 질의 취소, 질의 timeout, 서버 종료는 모두 트랜잭션의 인터럽트로 전달됩니다.
- 인터럽트 확인(`oos_reclaim_is_interrupted_unlocked ()`)은 모든 OOS 파일이 함께 쓰는 `bestspace_mutex` 를 놓고 합니다. 다시 잡은 뒤 잠금 상태를 다시 확인합니다. `er_set ()` 도 mutex 밖에서 합니다. 시간 제한 대기는 `oos_reclaim_wait_growth_locked ()` 로 분리했습니다.
- 중단한 스레드는 growth lock을 얻지 않은 채 돌아가고, 잠금과 파일별 상태는 잠금을 가진 성장자에게 그대로 남습니다. `oos_alloc_page_with_reclaim ()` 은 이미 `ER_INTERRUPTED` 를 호출자에게 전달합니다.
- 인터럽트를 확인하지 않아야 하는 스레드(`logtb_get_check_interrupt ()` 가 false)는 지금처럼 잠금이 풀릴 때까지 기다립니다.
- 회수 검사부터 `file_alloc` 까지 잠금을 유지하는 보호 범위는 바꾸지 않았습니다. 파일별 조건 변수는 응답성 문제에 필요하지 않아 도입하지 않았습니다.

## Remarks

- 단위 테스트(`unit_tests/oos/test_oos_growth_sweep.cpp`)에 세 경우를 추가했습니다.
  - 대기 중 인터럽트: 약 100ms 안에 `ER_INTERRUPTED` 로 끝나고, 인터럽트를 지우며, 다른 성장자의 잠금은 그대로 남습니다.
  - 대기 전 인터럽트: 기다리지 않고 바로 끝납니다. 잠금이 비어 있으면 인터럽트가 있어도 잠금을 얻습니다.
  - 인터럽트 확인이 꺼진 스레드: 인터럽트를 소비하지 않고 잠금이 풀릴 때까지 기다립니다.
- 수정 전 엔진으로 빌드하면 대기 중 인터럽트 테스트가 실패하고(5초 안에 응답 없음), 수정 후 `test_oos_growth_sweep` 19개 테스트가 5번 연속 통과합니다. `ctest -R '^test_oos' -E vacuum_server` 결과는 78개 중 72개 통과입니다. 나머지 6개는 develop에서 컴파일되지 않는 `test_oos_real_vacuum_server` 의 테스트이며, #8895 (CBRD-28605)가 이를 고칩니다.
- 실제 서버에서 취소·종료 지연을 측정하지는 않았습니다. 대기자의 응답 시간은 최대 한 주기(100ms)입니다. 앞선 성장자의 `file_alloc` 이나 빈 페이지 검사 자체의 시간은 이 PR의 범위가 아닙니다.
- TC 변경은 필요하지 않습니다.
