https://jira.cubrid.org/browse/CBRD-28873

## Purpose

- double write buffer(DWB)는 페이지를 DWB 볼륨에 먼저 쓰고, 데이터 볼륨에 쓴 뒤 sync(디스크에 확정)합니다. 데이터 볼륨의 sync가 끝나야 DWB 볼륨을 다음 페이지로 덮어써도 안전합니다.
- AS-IS: DWB를 켜면(기본값) `csql -S`, `loaddb -S` 같은 stand-alone 프로세스가 이 sync를 하지 않습니다. 그런데도 sync가 끝난 것으로 보고 checkpoint를 기록하고, DWB 볼륨을 덮어쓰고, 정상 종료합니다. 이때 전원이 끊기면 커밋된 변경이 오류 없이 사라질 수 있습니다.
- TO-BE: stand-alone 프로세스도 DWB 블록(한 번에 내리는 페이지 묶음)을 쓸 때마다 데이터 볼륨을 sync합니다.

## Implementation

- `src/storage/double_write_buffer.cpp` 의 `dwb_write_block()` 에서 볼륨별로 쓴 페이지 수(`num_pages`)를 세는 코드를 `SERVER_MODE` 조건 밖으로 옮겼습니다. sync helper 스레드를 깨우는 코드만 조건 안에 남았습니다.
- `dwb_flush_block()` 은 `num_pages` 가 0이면 helper 스레드가 이미 sync한 볼륨으로 보고 건너뜁니다. stand-alone 모드에는 helper가 없는데 값이 항상 0이어서 모든 sync를 건너뛰었습니다.
- 서버로 컴파일되는 코드는 바뀌지 않습니다.

## Remarks

- 전원 장애 모사: 40만 행 테이블을 10만 행씩 갱신하며 커밋하고, sync되지 않은 데이터 볼륨 쓰기를 버린 뒤 재시작했습니다.
  - checkpoint 직후: 갱신된 30만 행이 남아야 하는데, 수정 전에는 10만 행만 남았습니다. 수정 후에는 30만 행이 모두 남습니다.
  - 정상 종료 시점: 40만 행이 남아야 하는데, 수정 전에는 0행이었습니다. 수정 후에는 40만 행이 모두 남습니다.
  - 수정 전 유실된 DB도 재시작과 `checkdb -S` 는 성공했습니다.
- 성능(release, NVMe, 부하가 있는 공용 장비, 5회 중앙값): sync가 새로 생기므로 느려집니다. sync가 느린 디스크에서는 차이가 더 커질 수 있습니다.

| 작업 | 수정 전 | 수정 후 | 데이터 볼륨 sync |
|---|---|---|---|
| `loaddb -S` 200만 행 | 35.0초 | 36.8초 (+5%) | 2회 → 532회, 평균 +0.8초 |
| `csql -S` 4만 행 UPDATE | 4.6초 | 5.2초 (+13%) | 2회 → 498회, 평균 +0.7초 |

  부하가 더 컸던 앞선 5회 측정에서는 차이가 더 컸습니다(`loaddb -S` 36.6초 → 48.8초). 같은 측정에서 DWB를 끈 `loaddb -S` 도 36.6~60.9초로 흔들렸습니다.

- 새 shell TC `cbrd_28873` 은 시스템 콜 순서를 검사합니다. 수정 전에는 DWB를 켠 판정 3개가 NOK이고, 수정 후에는 6개 모두 OK입니다(release, debug). `cbrd_27093` 과 단위 테스트 `test_double_write_buffer` 도 통과했습니다.
- 범위 밖: DWB를 켜면 데이터 볼륨 sync의 **실패**가 무시되는 문제는 서버에도 있어 [CBRD-29072](https://jira.cubrid.org/browse/CBRD-29072)로 등록했습니다.

🤖 Generated with [Claude Code](https://claude.com/claude-code)
