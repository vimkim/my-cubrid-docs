https://jira.cubrid.org/browse/CBRD-28573

## Purpose

- `pgbuf_ordered_fix()`와 `pgbuf_ordered_callback()`은 페이지를 정해진 순서로 잡으려고, 이미 잡은 페이지를 잠시 놓았다가 다시 잡습니다. 놓은 동안 vacuum이 그 페이지를 지우지 못하게 BCB(메모리 버퍼 한 칸의 제어 정보)에 해제 방지 보호를 등록합니다.
- AS-IS: 보호를 등록한 BCB가 아니라 "지금 그 페이지를 가진 BCB"에서 보호를 해제합니다. 놓은 사이 버퍼가 교체되면 다른 요청이 건 보호를 빼앗고, 오류로 끝날 때 페이지가 버퍼에 없으면 debug 빌드가 `assert (false)`로 중단됩니다.
- TO-BE: 등록한 BCB를 기억하고, 그 BCB가 아직 같은 페이지를 가질 때만 해제합니다. CBRD-27263(#8820)이 요청 페이지에 넣은 규칙과 같습니다.

## Implementation

- `PGBUF_HOLDER_INFO`의 `prevent_dealloc`(bool)을 등록한 BCB 포인터 `avoid_dealloc_bcb`로 바꿨습니다.
- 다시 잡은 뒤에는 잡은 BCB가 등록한 BCB와 같을 때만 해제합니다.
- 오류 출구에서는 등록한 BCB를 잠그고 페이지가 같을 때만 해제합니다. 두 함수의 hash 재검색과 `assert (false)` 4개는 없앴습니다.
- "잠그고 페이지를 확인한 뒤 해제"는 새 함수 `pgbuf_bcb_release_kept_avoid_dealloc()`에 모았습니다. #8820이 만든 같은 코드 두 곳도 이 함수를 부르며, 동작은 같습니다.
- debug 전용 `pgbuf_fi_move_page()`는 보호를 옮길 때 포인터도 갱신합니다.

## Remarks

- 새 단위 시험 `unit_tests/oos/test_pgbuf_ordered_refix_server.cpp`는 sleep이나 오류 주입 코드 없이 스레드 순서를 고정합니다. 다른 스레드 역할은 #9457이 만든 `test_server_other_thread.hpp`의 `other_thread`를 씁니다.

| 시험 (`ordered_fix`와 `ordered_callback` 각각) | 수정 전 (debug) | 수정 후 |
|---|---|---|
| 다른 BCB에서 다시 잡음 | 다른 요청의 보호가 사라짐 | 유지 |
| 다른 BCB에 실린 뒤 인터럽트로 종료 | 다른 요청의 보호가 사라짐 | 유지 |
| 버퍼에 없을 때 인터럽트로 종료 | `assert (false)`로 중단 | `ER_INTERRUPTED` 반환 |
| BCB가 그대로임 | 자기 보호 해제 | 자기 보호 해제 |

- develop을 머지한 `3bc5d629c8`에서 새 시험 9건이 debug와 release 모두 통과했습니다. 기존 `test_pgbuf_conditional_latch_server`는 release에서 4건 모두, debug에서 3건이 통과했습니다. 나머지 1건은 debug에서 원래 건너뛰는 시험입니다. #9457의 `test_pgbuf_oldest_unflush_lsa_server` 3건도 둘 다 통과했습니다.
- 같은 커밋의 [CI](https://github.com/CUBRID/cubrid/actions/runs/52245653896)는 빌드 2개와 `test_shell`, `test_sql`, `test_medium`, `test_sql_by_cci`가 모두 통과했습니다.
- 전체 `ctest`는 머지 전 `c48dc6c21a`(debug)에서 돌렸고 108개 중 104개가 통과했습니다. 머지 뒤에는 다시 돌리지 않았습니다. 실패 4건의 원인은 다음과 같습니다.
  - `test_oos_concurrent_insert_1`~`_3`: 시험 DB를 둔 디스크가 거의 포화 상태여서 1번이 60초 제한을 넘겼고, 2번과 3번은 1번이 남긴 서버 때문에 시작하지 못했습니다. 여유 있는 디스크에서는 세 번 돌려 모두 13~16초에 통과했습니다.
  - `test_oos_vacuum_server`: 이 수정이 없는 develop에서도 실패하던 두 사례입니다. #9389(CBRD-29089)가 develop에서 원인을 고쳤고, `3bc5d629c8`(debug)에서는 19건이 모두 통과했습니다.
- 남은 제한: 같은 BCB에 같은 페이지가 다시 실리면 구별하지 못합니다. #8820과 같이 받아들인 위험이며 코드 주석에 적었습니다.
- 먼저 병합된 #8972(CBRD-28571)와 두 함수의 오류 출구에서 충돌해 `8e1e35a28e`에서 풀었습니다. 이 PR은 그 자리의 hash 재검색을 없애므로, #8972가 거기에 넣은 `trylock_failed` 처리도 함께 빠집니다. #8972의 나머지 변경은 그대로입니다.
- #9457(CBRD-28528)과는 단위 시험 파일 두 개만 충돌해 `3bc5d629c8`에서 풀었습니다. 새 시험은 양쪽 모두 남겼고, 내용이 같은 헤더는 #9457의 것만 남겼습니다.
- 회귀 시험 저장소 변경은 없습니다. 이 결함은 내부 카운터에만 나타나 SQL이나 shell로 확정적으로 재현할 수 없습니다.

🤖 Generated with [Claude Code](https://claude.com/claude-code)
