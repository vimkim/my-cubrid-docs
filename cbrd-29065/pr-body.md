https://jira.cubrid.org/browse/CBRD-29065

## Purpose

- 커밋된 삭제의 OOS chain을 회수(reclaim)하다 디스크에서 page를 읽지 못하면(`ER_IO_READ`, -13) 서버가 멈췄습니다(fail-stop, OOS-ADR-0008). 같은 page는 다시 읽어도 실패하므로 재실행으로 끝나지 않습니다.
- AS-IS: vacuum의 UPDATE 알림 회수는 재기동할 때마다 같은 page에서 다시 멈춥니다. 재기동 복구가 다시 실행하는 회수는 읽기 실패를 "해제된 page"로 보고 chain을 보고 없이 건너뛰거나, 앞부분만 지우고 뒷부분을 연결 없이 남깁니다.
- TO-BE: 그 chain은 통째로 남기고 오류 로그에 보고하며, 같은 작업의 다른 chain은 회수합니다. 서버와 재기동 복구는 멈추지 않습니다.

## Implementation

- `oos_reclaim_skip_if_permanent ()`: `ER_IO_READ` 를 재실행해도 같은 오류가 나는 오류로 분류했습니다. 기존의 malformed chain처럼 chain을 남기고, OOS 파일·head OID·identity stamp를 보고합니다. heap header를 읽지 못한 intent도 같은 처리를 받습니다.
- `oos_fix_page_if_oos ()`: 재기동 복구의 analysis·redo 단계에서는 `pgbuf_fix_if_not_deallocated ()` 가 모든 fix 실패를 해제된 page로 돌려줍니다. 이때 `ER_IO_READ` 만 오류로 되돌려 회수가 chain을 보고하게 했습니다(`oos_fix_page_if_not_deallocated_in_redo ()`). page buffer의 공통 규칙은 바꾸지 않았습니다.
- 그 밖의 오류는 지금처럼 서버를 멈추고, vacuum의 일시적 오류는 지금처럼 블록을 나중에 다시 처리합니다(CBRD-28377).
- 단위 시험 전용 hook `pgbuf_test_fail_reads_of_page ()` 를 추가했습니다. 지정한 page를 volume에서 읽을 때 `ER_IO_READ` 로 실패시킵니다(`CUBRID_UNIT_TEST_ENABLED` 빌드에서만).
- 로그 레코드, 디스크 형식, 시스템 파라미터는 바뀌지 않습니다.

## Remarks

- 새 단위 시험(`unit_tests/oos/`)은 모두 수정 전에 실패하고 수정 후에 통과합니다.
  - `test_oos_reclaim`: 커밋 postpone 회수에서 head·중간·tail chunk를 읽지 못할 때와 그 재실행.
  - `test_oos_sql_crash_recovery`: 멈춘 커밋 회수를 재기동 복구가 다시 실행할 때. 수정 전에는 보고 0건, 남은 chunk 3개(기대 4개)였습니다.
  - `test_oos_vacuum_server`: vacuum 알림 회수, heap header를 읽지 못하는 intent.
- 남긴 chain의 공간은 OOS 파일이 drop될 때까지 회수되지 않습니다. 일시적인 읽기 오류였어도 남습니다.
- OOS-ADR-0008 decision 3(fail-stop)을 바꾸는 변경입니다. 개정안 OOS-ADR-0013(proposed)은 팀장 승인 후 사양 저장소에 게시합니다.
- 기존 시험 `test_oos_vacuum_server` 의 `HeapRecdesGetOosRefsRejectsShortFieldBeforeAnotherAttribute`, `HeapRecdesGetOosRefsRejectsStubFieldPastRecordEnd` 는 base `5c72a93aee` 에서도 같은 단정으로 실패합니다. 이 PR과 무관합니다.
- SQL·shell TC는 추가하지 않았습니다. 디스크 읽기 오류를 결정적으로 만들려면 오류 주입이 필요해 단위 시험으로 검증했습니다.
