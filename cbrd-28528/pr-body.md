https://jira.cubrid.org/browse/CBRD-28528

## Purpose

- 페이지 쓰기(flush)가 실패하는 순간에 다른 스레드가 같은 페이지를 수정하면, 장애 뒤 커밋된 변경이 사라질 수 있는 문제를 고칩니다.
- 버퍼 관리 정보(BCB)의 `oldest_unflush_lsa` 는 아직 디스크에 없는 가장 오래된 변경의 로그 위치(LSA)입니다. checkpoint는 이 값으로 복구 시작점을 정합니다.
- AS-IS: `pgbuf_set_lsa()` 가 잠금 없이 값이 비었는지 보고 새 LSA(L2)를 넣습니다. 그 사이에 실패한 쓰기가 옛 LSA(L1)를 되돌려 놓으면 L2가 L1을 덮습니다. 그러면 복구 시작점이 L1보다 뒤로 갈 수 있고, 장애가 나면 L1의 변경이 복구되지 않습니다.
- TO-BE: 두 동작의 순서와 관계없이 L1이 남습니다.

## Implementation

- `src/storage/page_buffer.c` 의 `pgbuf_set_lsa()`: 값이 비어 있으면 BCB mutex를 잡고 다시 확인한 뒤 넣습니다. 실패한 쓰기도 같은 mutex 아래에서 값을 되돌립니다.
- 값이 이미 있으면 지금처럼 mutex를 잡지 않습니다. mutex는 페이지를 쓴 뒤 첫 수정에서만 잡습니다.
- 단위 테스트 `test_pgbuf_oldest_unflush_lsa_server` 를 추가했습니다. 이 테스트가 쓰는 함수 2개는 단위 테스트 빌드에만 들어갑니다. 기존 `test_pgbuf_conditional_latch_server` 의 `other_thread` 는 두 테스트가 함께 쓰도록 헤더로 옮겼습니다.

## Remarks

- 새 단위 테스트 3개 중 확인과 대입 사이에 쓰기가 실패하는 경우는 수정 전에 실패하고 수정 후에 통과합니다. 나머지 2개는 수정 전에도 통과하는 확인용입니다.
- 이슈에 첨부된 재현을 Release 빌드에서 3번씩 실행했습니다(gdb로 두 스레드의 순서를 맞추고 쓰기 실패를 넣음). 수정 전에는 3번 모두 먼저 커밋한 변경이 재시작 뒤 사라졌고, 수정 후에는 3번 모두 남았습니다.
- 전체 debug ctest는 108개 중 107개가 통과했습니다. 실패한 `test_oos_vacuum_server` 는 이 수정을 뺀 빌드에서도 똑같이 실패하며 #9389(CBRD-29089)에서 고칩니다.
- lock 순서: `pgbuf_set_lsa()` 호출자는 페이지 latch만 잡고 있고 BCB mutex는 잡고 있지 않습니다. `log_skip_logging_set_lsa()` 는 `prior_lsa_mutex` 를 잡고 부르지만 호출하는 곳이 없습니다. BCB mutex를 잡은 채 `prior_lsa_mutex` 나 `LOG_CS` 를 잡는 곳도 없습니다.
- 두 스레드의 순서를 맞추고 쓰기 오류를 넣어야 재현되므로 SQL·shell TC는 추가하지 않았습니다.
- checkpoint와 대기 스레드 쪽의 관련 결함은 #9341(CBRD-28527)과 #9342(CBRD-28526)에서 다룹니다. 이 PR은 두 PR과 독립적입니다.

🤖 Generated with [Claude Code](https://claude.com/claude-code)
