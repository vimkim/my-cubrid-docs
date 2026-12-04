https://jira.cubrid.org/browse/CBRD-27981

## Purpose

- OOS 회수기(reclaimer)는 값 chain을 꼬리 chunk부터 지우고 head chunk를 마지막에 지웁니다. 지운 slot은 바로 다른 chain이 쓸 수 있습니다.
- MVCC snapshot도 heap page latch도 없이 OOS를 읽는 reader가 있습니다. MVCC가 꺼진 `_db_ha_apply_info` 를 join이나 subquery로 읽는 SELECT(applylogdb UPDATE의 commit 회수와 겹침), 그리고 로그 이미지의 OOS 참조를 푸는 CDC·flashback입니다. 이런 reader는 회수 도중에 아직 남은 head를 읽을 수 있습니다.
- AS-IS: reader는 head chunk의 identity stamp만 확인하고, 이어지는 chunk는 링크의 `next_chunk_stamp` 를 비교하지 않고 일반 `pgbuf_fix` 로 읽습니다. 그래서 회수와 겹치면 다른 chain이 재사용한 chunk의 바이트를 오류 없이 값으로 돌려주거나, 해제된 페이지에서 debug 서버가 assert로 멈춥니다(release는 `ER_PB_BAD_PAGEID`).
- TO-BE: 이어지는 chunk도 head와 같이 확인합니다. 지워졌거나, 재사용되었거나, 해제되었거나, OOS page가 아닌 chunk를 만나면 다른 chain의 바이트를 돌려주지 않고 debug·release 모두 `ER_HEAP_OOS_CORRUPTED_RECORD` 로 끝납니다. OOS 명세 §2 "Continuation fixes tolerate deallocated/retyped pages like the head fix"를 지킵니다.

## Implementation

- `src/storage/oos_file.cpp`
  - `oos_read_within_page`: 이어지는 chunk의 페이지를 head와 같은 해제 허용 fix(`oos_fix_page_if_oos`)로 잡고, page type을 slotted page로 읽기 전에 확인합니다.
  - `oos_read_across_pages`, `oos_read`, `oos_read_many`: 앞 chunk의 링크(`next_chunk_oid`, `next_chunk_stamp`)를 다음 chunk의 기대값으로 넘깁니다. 회수기의 `oos_collect_chain_prefix` 가 하는 링크 확인과 같습니다.
  - `oos_check_head_header` 를 `oos_check_chunk_header` 로 일반화했습니다. head와 이어지는 chunk 모두 identity stamp → chunk 순번 → 전체 길이 순으로, payload를 버퍼에 복사하기 전에 확인합니다. 이전에 이어지는 chunk에 있던 순번·길이 assert는 없앴습니다. 회수와 겹친 읽기는 정상 입력이기 때문입니다.
  - 잘못된 전제("head를 확인했으니 chain이 살아 있다")를 적던 주석을 고쳤습니다.
- `src/storage/oos_file.hpp`: `oos_read` 와 `next_chunk_stamp` 설명을 맞췄습니다.
- `unit_tests/oos/test_oos_identity_stamp.cpp`: `OosReadDuringReclaimTest` 5건. 실제 회수를 꼬리 chunk 삭제 직후 멈추는 기존 test hook으로 회수 도중 상태를 만들고 head 참조로 읽습니다.

## Remarks

- 비용: 이어지는 chunk마다 해제 허용 fix의 sector 예약 확인(캐시된 volume page fix 2회)이 더해집니다. head에 대한 같은 비용은 CBRD-28187에서 다루고 있어, 결론이 나면 이어지는 chunk에도 함께 적용됩니다.
- 오류 뒤 행을 다시 읽어 재시도하지는 않습니다. JIRA의 완료 조건대로 오류로 끝납니다.
- CDC·flashback 경로는 CBRD-26939(#8913)가 OOS 값을 로그에서 읽게 바꾸면 이 경로를 더 이상 타지 않습니다. 이 PR은 그와 무관하게 모든 reader를 한 곳에서 막습니다.

### Test Plan

- debug 빌드에서 `ctest -R test_oos_identity_stamp`: 38/38 통과(새 5건 포함).
- 같은 테스트를 수정 전 `oos_file.cpp` 로 실행: 재사용 slot 테스트는 읽기가 `NO_ERROR` 로 다른 chain의 바이트를 돌려주어 실패, 해제 페이지 테스트는 `pgbuf_fix` assert, metadata로 재사용된 페이지 테스트는 `spage_get_record` assert로 중단. 지워진 slot과 온전한 chain 테스트는 수정 전후 모두 통과.
- OOS 단위 테스트 전체(debug): 75/75 통과. develop에서 컴파일되지 않는 `test_oos_vacuum_server`, `test_oos_real_vacuum_server`(#8895에서 수정 중, 이 PR과 무관)의 7개 테스트는 제외했습니다.
- 조사 보고서: https://github.com/vimkim/my-cubrid-docs/blob/main/cbrd-27981/reader-overlap-analysis.md
