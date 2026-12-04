# CBRD-28074: 병렬 heap scan trace의 `oos time` 이 scan `time` 보다 큰 문제

- Ticket: [CBRD-28074](https://jira.cubrid.org/browse/CBRD-28074) (parent CBRD-26978, related CBRD-28011)
- 기준 소스: `CUBRID/cubrid` `develop` `a76b0c0f68` (2026-12-04)
- 수정 commit: `6fee3dfbf6` (branch `CBRD-28074`)
- 분석일: 2026-12-04 (Asia/Seoul)
- 이전 근거: [CBRD-28011 code review R-1](../cbrd-28011/code-review.md)

## Purpose

- PR #8491(CBRD-28011)은 SQL trace의 scan 줄에 OOS 값을 읽은 몫을 `(oos time, fetch, ioread)` 로 보여 준다. `SCAN_STATS::oos_reads` 의 주석은 이 값이 scan의 `elapsed_scan`, `num_fetches`, `num_ioreads` 의 일부라고 정의한다.
- AS-IS: `gather: row by row` 병렬 heap scan에서 `oos time` 이 scan의 `time` 보다 크게 출력된다. 이번 재현에서 3번 중 2번 발생했다 (388 > 98, 471 > 236 ms).
- TO-BE: `oos time` 은 항상 scan `time` 이하이다. OOS `fetch`, `ioread` 와 다른 gather 방식, 직렬 scan의 출력은 바뀌지 않는다.

## Implementation

### 원인

- 병렬 scan의 `oos time` 은 `trace_handler::merge_stats ()` 가 worker 중 가장 긴 OOS 읽기 시간을 leader의 `scan_stats->oos_reads.elapsed` 에 더한 값이다 (`src/query/parallel/px_scan/px_scan_trace_handler.cpp`). partition은 `accumulative_trace_storage::set_last_partition_stats ()` 가 같은 방식으로 더한다.
- scan의 `time` 은 leader가 `scan_next_scan_local ()` 안에 머문 시간이다 (`src/query/scan_manager.c`).
- `mergeable list`, `buildvalue` gather에서는 leader가 모든 worker가 끝날 때까지 scan 안에서 기다린다. 그래서 worker의 시간은 leader의 scan 시간 안에 들어간다.
- `row by row` gather(`XASL_SNAPSHOT`)에서는 worker가 자기 list file에 행을 미리 쓴다. leader는 읽을 page가 없을 때만 scan 안에서 기다린다. leader가 scan 밖에서 오래 일하면(예: 행마다 stored function 실행), worker는 그 사이에 OOS를 다 읽고 끝난다. 이때 leader의 scan 시간은 list를 읽는 짧은 시간뿐이다.
- 기준 스레드가 다른 두 시간을 비교 없이 합쳐서, `oos time` 이 scan `time` 의 일부라는 정의가 깨진다.

### 이전 재현이 실패한 이유

CBRD-28011 리뷰의 재현 4번은 모두 `oos time` 이 scan `time` 이하였다. worker의 list는 첫 page가 다 차거나 list가 닫힌 뒤에야 leader가 읽을 수 있다. 출력 행이 작으면 한 page가 worker 전체 실행에 가깝게 늦게 차므로, leader가 그동안 scan 안에서 기다린다. 이번 재현은 출력 행을 크게(`char(1500)`) 만들어 page가 빨리 차게 했다. 또한 10행 중 1행만 조건을 만족하게 하고, leader가 행마다 5 ms씩 scan 밖에서 머물게 했다.

### 수정

- `scan_bound_oos_read_time ()` (`src/query/scan_manager.c`) 은 `oos_reads.elapsed` 가 scan 시간보다 크면 scan 시간으로 줄인다. scan 시간 중 OOS 읽기에 쓴 몫은 scan 시간보다 클 수 없기 때문이다.
- 이 함수는 worker 값을 합치는 두 곳에서만 호출한다.
  - `trace_handler::merge_stats ()`: scan 전체.
  - `accumulative_trace_storage::set_last_partition_stats ()`: partition 하나.
- 두 곳 모두 그 scan(또는 partition)의 마지막 `next ()` 뒤에 실행된다. 그래서 비교하는 scan 시간은 완성된 값이다.
- 직렬 scan, `mergeable list`, `buildvalue` 에서는 `oos time` 이 원래 scan 시간 이하이므로 값이 바뀌지 않는다. OOS `fetch`, `ioread` 는 건드리지 않는다. 출력 형식과 TC 정답 형식도 바뀌지 않는다.

### 검토한 다른 방안

| 방안 | 판단 |
| --- | --- |
| `parallel workers` 줄에 worker별 OOS 시간 범위 추가 | 기준 스레드는 맞다. 그러나 출력 형식이 바뀌고, `oos time` 과 `parallel workers` 를 함께 출력하는 기존 TC 정답 7개(`cbrd_25717_*`, `cbrd_26719_03_*`, `cbrd_26722_list`, `cbrd_26795`, `cbrd_28345_*`)가 바뀐다. 필요하면 후속 작업으로 한다 |
| 문서로만 "병렬 scan의 `oos time` 은 가장 긴 worker의 시간" 이라고 설명 | 코드 주석의 정의("scan 시간의 일부")와 어긋나는 출력이 남는다 |
| 출력 시점(`scan_print_stats_text/json`)에서만 제한 | 저장된 `SCAN_STATS` 값은 계속 정의를 어긴다. 합치는 시점에서 제한하는 편이 정의와 맞다 |

제한하면 worker의 실제 OOS 읽기 시간은 scan 줄에서 보이지 않는다. worker 쪽 전체 시간은 기존 `parallel workers` 줄의 `heap time` 범위로 계속 볼 수 있다.

## Remarks

### Test Plan

환경: debug build(`-O0`), page 16 KiB, `parallelism=4`, `enable_string_compression=no` (값을 OOS에 저장하기 위해). 매 실행 전에 server를 재시작해 buffer를 비웠다.

```sql
create table t28074 (id int, pad char(1500), big varchar);
insert into t28074 select rownum, 'p', repeat('x', 32768)
  from db_class a, db_class b, db_class c limit 6000;
create or replace function f28074b (x int) return int as
  n int;
begin
  select sleep (0.005) into n from dual;
  return x;
end;
set trace on;
select /*+ parallel(4) */ f28074b (id), pad from t28074 where mod (id, 10) = 0 or length (big) < 0;
show trace;
```

`length (big) < 0` 은 항상 거짓이지만 worker가 모든 행의 OOS 값을 읽게 한다.

| 빌드 | 실행 | scan `heap time` | `oos time` | worker `heap time` | OOS fetch / ioread |
| --- | --- | --- | --- | --- | --- |
| develop `a76b0c0f68` | 1 | 98 | **388** | 380..544 | 90000 / 18000 |
| develop `a76b0c0f68` | 2 | 236 | **471** | 544..772 | 90000 / 18000 |
| develop `a76b0c0f68` | 3 | 210 | 192 | 343..415 | 90000 / 18000 |
| 수정 `b0846fe357` | 1 | 50 | 50 | 104..150 | 90000 / 18000 |
| 수정 `b0846fe357` | 2 | 59 | 59 | 114..168 | 90000 / 18000 |
| 수정 `b0846fe357` | 3 | 201 | 97 | 265..303 | 90000 / 18000 |
| 수정 `6fee3dfbf6` | 1 | 77 | 77 | 230..338 | 90000 / 18000 |
| 수정 `6fee3dfbf6` | 2 | 47 | 47 | 112..159 | 90000 / 18000 |

`b0846fe357` 은 같은 제한을 `timercmp ()` 로 비교한 첫 버전이다. `6fee3dfbf6` 은 비교를 기존 `perfmon_update_min_timeval ()` 로 바꾸었다 (cppcheck가 `timercmp (…, >)` 를 해석하지 못해 `scan_manager.c` 전체 분석을 건너뛰지 않도록). 동작은 같다.

수정 빌드(`b0846fe357`)에서 다른 경로의 출력(ms):

| 경로 | scan `heap time` | `oos time` | 제한 여부 |
| --- | --- | --- | --- |
| 병렬 4, `buildvalue` (`count(*)`) | 138 | 111 | 제한 안 됨 |
| 병렬 4, `mergeable list` (top-N sort) | 143 | 111 | 제한 안 됨 |
| 직렬 (`parallel(1)`) | 350 | 258 | 제한 안 됨 |
| 병렬 4, `row by row`, partition 2개 (scan) | 54 | 54 | 제한됨 |
| 위 partition p1 / p2 | 25 / 29 | 25 / 29 | 제한됨 |

모든 경로에서 OOS fetch는 90000(partition은 45000 + 45000)으로 기준 빌드와 같다.

자동 test:

- `unit_tests/oos/test_oos_read_time_bound.cpp`: `scan_bound_oos_read_time ()` 의 순수 로직 GoogleTest 5개(초과값 제한, 작은 값과 같은 값 유지, 초와 마이크로초 비교 순서, 0 유지).
- `ctest` (`-DUNIT_TEST_OOS=ON`, debug, `b0846fe357`): 82개 중 76개 통과. `6fee3dfbf6` 에서는 `test_oos_read_time_bound` 를 다시 실행해 5개 모두 통과했다. 실행되지 않은 6개(`test_oos_real_vacuum_*`)는 `test_oos_real_vacuum_server.cpp` 가 develop에서 이미 compile되지 않기 때문이다. CBRD-27761(#8251)이 `heap_alloc_new_pages ()` 에 인자를 추가했지만 이 test와 `test_oos_vacuum_server.cpp` 는 갱신되지 않았다. 이번 변경과 관계없다.

SQL 회귀 TC (`cubrid-testcases` `develop` `8cb80a6046`, `6fee3dfbf6` 설치본, native testkit 단독 실행):

| TC | 결과 | trace 줄 |
| --- | --- | --- |
| `sql/_13_issues/_26_2h/cbrd_28011.sql` | 통과 (1/1) | `oos time` 5줄 |
| `sql/_36_guava/cbrd_26722/cbrd_26722_list.sql` | 통과 (1/1) | `oos time` 4줄, `parallel workers` 49줄 |

### 한계

- 재현은 시간에 의존한다. 같은 조건에서도 3번 중 1번은 제한이 필요 없었다. 그래서 회귀 TC는 시간 값이 아니라 순수 로직 unit test로 고정했다.
- SQL TC의 trace 정답은 시간을 `?` 로 가리므로, 이번 변경으로 바뀌는 TC 정답은 없다.
