https://jira.cubrid.org/browse/CBRD-29495

## Purpose

엔진 PR은 없습니다(TC만 수정). `_db_partition` 카탈로그 통계의 `Total pages in class heap:` 값이 백그라운드 래치 경합으로 간헐적으로 `5`로 나올 때 `cbrd_24409.sh`가 실패하는 문제를 수정합니다.

- AS-IS: `cbrd_24409.sh` 마지막 판정(`test_update_catalog.log`)에서 `Total pages in class heap`을 고정값 `1`과 비교하므로, 백그라운드 스레드(vacuum, 체크포인트, 페이지 플러셔)가 `_db_partition`의 단일 헤더 페이지 래치를 잡은 순간 `CREATE TABLE ... PARTITION BY`가 실행되면 `bestspace::shard::L1_fix()`가 `LK_FORCE_ZERO_WAIT` 경합(`CONTENDED`)으로 `ALLOC_BATCH_SIZE`(4장)를 할당해 페이지 수가 `5`로 나오며 실패합니다.
- TO-BE: `Total pages in class heap` 값이 1 이상의 양의 정수인지 확인한 뒤 마스킹하여 `1`과 `5` 모두 통과시키고, 기존 5개 판정과 `Total objects: 5` 및 7개 컬럼 NDV 검증은 그대로 유지합니다.

## Implementation

- `shell/_39_fig_cake/cbrd_24044_enhance_optimizer/cbrd_24409/cases/cbrd_24409.sh`:
  - `test_update_catalog.log` 비교 직전에 `sed -i -E 's/^( Total pages in class heap: )[1-9][0-9]*$/\1[Heap pages has been erased]/'`를 적용해 1 이상의 정수(`1`, `5` 등)만 마스킹하고 `0`, 음수, 비숫자, 누락은 마스킹하지 않아 비교에서 실패하도록 유지합니다.
  - 수정 대상 TC 룰북 정합성 보완: 1행 `#!/bin/bash` 및 인용된 `:<<'DESCRIPTION'` 블록, `rm -rf $db` 선행, `cubrid server start` 실패 시 중단 경로(`write_nok` + `deletedb < /dev/null` + `finish` + `exit 1`), `cubrid_rel | grep -c debug` 변수 치환 및 인용, `cubrid deletedb $db < /dev/null` 적용. 기존 5개 판정(`cbrd_24409-1` ~ `cbrd_24409-5`)과 `Total objects: 5`, 7개 컬럼 NDV 검증은 그대로 유지합니다.
- `shell/_39_fig_cake/cbrd_24044_enhance_optimizer/cbrd_24409/cases/test_update_catalog.answer`:
  - 5행 ` Total pages in class heap: 1`을 ` Total pages in class heap: [Heap pages has been erased]`로 변경합니다(경합 시 `bestspace` 배치 할당으로 `5`가 나오는 허용 동작을 마스킹으로 수용하기 위함).

## Remarks

- 엔진 변경 없음 (`CUBRID/cubrid` develop `6d1faa4905` 기준 검증).
- 로컬 재현(`debug_gcc`): `_db_partition`에 대한 백그라운드 `PGBUF_LATCH_READ` 스캔 경합 중 `DROP TABLE` + `CREATE TABLE ... PARTITION BY HASH ... PARTITIONS 4`를 1회 실행하면 `Total pages in class heap: 5`, `Total objects: 5`, `SHOW HEAP CAPACITY`의 `Bestspace_counters`에서 `alloc_batch:1`이 재현됨을 확인했습니다.
- 수정 후 로컬 CTP 실행 결과:
  - `debug` (`debug_gcc`): `OK 5/5` (`cbrd_24409-1` ~ `cbrd_24409-5` 모두 `OK`)
  - `release` (`release_gcc`): `OK 5/5` (`cbrd_24409-1` ~ `cbrd_24409-5` 모두 `OK`)
- 정규식 경계값 확인: `1`, `5`는 `[Heap pages has been erased]`로 치환되고 `0`, `-1`, `abc`, 빈 값은 치환되지 않아 답지 비교에서 실패합니다.
