https://jira.cubrid.org/browse/CBRD-26659

## Purpose

- OOS 값이 HA master에서 slave로 제대로 복제되는지(copylogdb/applylogdb) 검사하는 TC를 추가합니다.
- AS-IS: develop의 TC 저장소에 OOS 값의 HA 복제를 검사하는 TC가 없습니다.
- TO-BE: `HA/shell/_40_guava`의 6개 케이스가 OOS HA 복제를 검사합니다. 그중 2개는 CBRD-27800, CBRD-27801의 회귀 TC입니다.

## Implementation

- 케이스 6개를 추가했습니다.
  - `cbrd_26659_ha_replication`: DML, 롤백, 저장 정책, OOS PK/FK 복제
  - `cbrd_26659_ha_failover`: failover, 이전 master 재합류, failback
  - `cbrd_26659_ha_queue`, `cbrd_26659_ha_async`: 한 트랜잭션의 여러 OOS 값을 sync/async 전송으로 복제
  - `cbrd_26659_ha_flush_boundary`: CBRD-27800 회귀 TC (한 트랜잭션에서 applier 항목 200개 초과)
  - `cbrd_26659_ha_composite_key`: CBRD-27801 회귀 TC (복합 PK 테이블의 OOS 행 UPDATE)
- 공용 harness `oos_common/`을 추가했습니다. 한 호스트 안에 Linux namespace로 HA 노드 2개를 만들고, 각 노드를 독립 기대값과 비교합니다. 다른 HA 케이스의 공용 master/slave DB는 쓰지 않습니다.
- `cbrd_26659_ha_replication`의 OOS 크기 기대값은 CBRD-27781이 OOS 레코드 헤더에 추가한 8바이트 `next_chunk_stamp`를 반영합니다.

## Remarks

- develop debug 빌드(`11.5.0.3368-dd84074`)와 native `cubrid-testkit`(1 slot, 재시도 없음)으로 6개 모두 통과했습니다(검사 252개 OK).
- 실행 요구 사항: Linux, Bash, `unshare`, `nsenter`, `ifconfig`, Perl. root로 실행하거나 비특권 user namespace를 허용해야 합니다. 환경 준비 실패는 skip이 아니라 실패로 처리합니다.
- QA의 HA 실행 환경에서 이 namespace harness가 도는지는 아직 확인하지 못했습니다. 전용 HA job으로는 실행하지 않았습니다.
- 처음 올린 본문에 적은 private-ex `02d023932`에서 옮겨 온다는 설명은 사실이 아니었습니다. 그 커밋은 어느 브랜치에도 없고, 이 케이스들은 private-ex develop에 들어간 적이 없습니다. 그래서 제목을 "Move"에서 "Add"로 바꾸고, 경로 대조표 `migration.tsv`를 지웠습니다.

🤖 Generated with [Claude Code](https://claude.com/claude-code)
