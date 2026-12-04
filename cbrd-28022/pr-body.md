https://jira.cubrid.org/browse/CBRD-28022

## Purpose

- vacuum은 OOS 값이 있는 행을 지울 때, 하나의 시스템 연산(sysop) 안에서 힙 슬롯을 비우고 OOS 체인 회수 의도(reclaim intent)를 기록합니다. 회수(체인의 모든 청크 삭제)는 sysop commit의 postpone으로 실행됩니다.
- AS-IS: vacuum은 회수가 끝날 때까지 행의 home 페이지(relocation 행이면 forward 페이지도)를 쓰기 래치로 쥐고 있습니다. home 페이지가 힙 헤더 페이지이면, 새 힙 페이지를 할당하거나 bestspace를 동기화하는 INSERT가 회수가 끝날 때까지 기다립니다.
- TO-BE: vacuum은 sysop을 되돌릴 수 없게 되는 시점(`LOG_SYSOP_START_POSTPONE` 기록 직후)에 힙 페이지를 놓고, 그다음 회수를 실행합니다. 회수 중에도 같은 테이블의 INSERT가 기다리지 않습니다.

## Implementation

- `log_sysop_commit_and_release ()` 를 추가했습니다. `log_sysop_commit ()` 과 같이 sysop을 commit하고, 호출자가 넘긴 해제 함수를 `LOG_SYSOP_START_POSTPONE` 직후, postpone 실행 전에 한 번 부릅니다. postpone이 없으면 `LOG_SYSOP_END` 뒤에 부릅니다.
- `vacuum_heap_record ()` 는 OOS가 있는 REC_HOME / REC_RELOCATION 행의 sysop을 이 함수로 commit합니다. 해제 함수가 home 페이지와 forward 페이지를 unfix하고, commit이 끝나면 다음 행과 페이지 vacuum 상태 확인을 위해 home 페이지를 다시 fix합니다.
- 안전성: 페이지 래치는 sysop이 abort나 재시작 undo로 지운 레코드를 같은 슬롯에 다시 쓸 수 있는 동안만 필요합니다(CBRD-27858). `LOG_SYSOP_START_POSTPONE` 뒤에는 abort가 없고, 재시작 복구는 postpone을 끝까지 다시 실행합니다. 다른 트랜잭션이 그 뒤에 남기는 로그는 이 레코드보다 뒤에 있으므로, 이 레코드 없이 디스크에 남을 수 없습니다. 로그 내용은 바뀌지 않습니다.
- OOS가 없는 relocation 행과 REC_BIGONE 경로는 바뀌지 않습니다.

## Remarks

- 테스트: `unit_tests/oos/test_oos_real_vacuum_server.cpp` 에 `OosRealVacuumReclaimHold` 두 케이스를 추가했습니다(ctest `test_oos_real_vacuum_reclaim_hold`). unit test 전용 hook으로 vacuum 워커를 회수 직전에 멈추고, 그동안 헤더(home) 페이지와 forward 페이지에 조건부 쓰기 래치가 잡히는지, 새 힙 페이지 할당과 INSERT가 끝나는지 확인합니다. 수정 전 코드에서는 두 케이스 모두 실패하고, 수정 후에는 통과합니다.
- 함께 고친 것: `develop` 의 OOS unit test가 컴파일되지 않았습니다. CBRD-27761이 `heap_alloc_new_pages ()` 에 `bestspace` 인자를 추가했기 때문이며, 테스트 호출에 `NULL` 을 넘기도록 고쳤습니다.
- 리뷰 포인트: `log_sysop_do_postpone ()` 에서 해제 함수를 부르는 위치, 그리고 home 페이지를 놓았다가 다시 fix하는 사이에 다른 트랜잭션이 같은 페이지를 바꿀 수 있다는 점입니다. 다시 fix한 뒤의 코드는 페이지를 새로 읽으며, 이미 있는 "다른 스레드에 래치 양보" 경로와 같은 방식입니다.
- 범위 밖: UPDATE 경로의 `RVOOS_NOTIFY_VACUUM` 회수는 원래 힙 페이지를 쥐지 않습니다.

### Test Plan

- debug 빌드에서 `ctest` 전체 실행: 83개 모두 통과.
- `cubrid-testcases` 의 `sql/_36_guava/cbrd_26659` (OOS 케이스 28개) 실행: 모두 통과.
- PR CI: `/run all`.

🤖 Generated with [Claude Code](https://claude.com/claude-code)
