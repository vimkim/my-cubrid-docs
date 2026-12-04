https://jira.cubrid.org/browse/CBRD-28074

## Purpose

- SQL trace는 scan 줄에 OOS(행 밖에 저장한 큰 값) 읽기에 쓴 몫을 `(oos time, fetch, ioread)` 로 보여 줍니다. 이 값은 scan의 `time`, `fetch`, `ioread` 의 일부라는 뜻입니다.
- AS-IS: `gather: row by row` 병렬 heap scan에서 `oos time` 이 scan `time` 보다 크게 나올 수 있습니다. 재현에서 3번 중 2번 발생했습니다 (`oos time: 471` > `heap time: 236`).
- TO-BE: `oos time` 은 항상 scan `time` 이하입니다.

## Implementation

- 원인: 병렬 scan의 `oos time` 은 가장 긴 worker의 OOS 읽기 시간이고, scan `time` 은 leader가 scan 안에 머문 시간입니다. `row by row` gather에서 leader는 scan 밖에서 일하는 동안 worker를 기다리지 않으므로, worker의 OOS 읽기 시간이 leader의 scan 시간보다 길 수 있습니다.
- `scan_bound_oos_read_time ()` (`src/query/scan_manager.c`) 을 추가했습니다. OOS 시간이 scan 시간보다 크면 scan 시간으로 줄입니다.
- worker 값을 합치는 두 곳에서 호출합니다: `trace_handler::merge_stats ()` (scan 전체)와 `accumulative_trace_storage::set_last_partition_stats ()` (partition). 두 곳 모두 leader의 마지막 `next ()` 뒤에 실행되므로 scan 시간이 완성되어 있습니다.
- OOS `fetch`, `ioread`, 직렬 scan, `mergeable list` / `buildvalue` gather의 값과 출력 형식은 바뀌지 않습니다.

## Remarks

- 새 test: `unit_tests/oos/test_oos_read_time_bound.cpp` (순수 로직 GoogleTest, `ctest -R test_oos_read_time_bound`).
- 수동 재현(병렬 4, 행마다 5 ms 걸리는 stored function, 행마다 32 KB OOS 값): 수정 전 `oos time` 388/471 > `heap time` 98/236, 수정 후 50/59 = 50/59. OOS fetch 90000, ioread 18000은 같습니다.
- 수정 후 `buildvalue`, `mergeable list`, 직렬 scan은 값이 제한되지 않았고, partition이 있는 `row by row` scan은 scan과 partition 줄 모두 제한되었습니다.
- TC 정답은 trace 시간을 `?` 로 가리므로 바뀌는 정답이 없습니다. `cbrd_28011`, `cbrd_26722_list` (병렬 scan과 OOS trace) SQL TC가 로컬에서 통과했습니다.
- 상세 분석과 재현 절차: https://github.com/vimkim/my-cubrid-docs/blob/main/cbrd-28074/analysis.md
