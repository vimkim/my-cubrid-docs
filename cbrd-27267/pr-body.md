https://jira.cubrid.org/browse/CBRD-27267

## Purpose

- private 큐가 없을 때 `pgbuf_peek_stats()`가 두 출력 인자를 초기화하지 않는 회귀를 수정합니다.
- AS-IS: `num_private_chains = 0`이면 private victim 큐가 `NULL`이고, `pgbuf_peek_stats()`는 `*lfcq_big_prv_num`과 `*lfcq_prv_num`에 값을 쓰지 않습니다. 원래 있던 0 대입이 CBRD-21799의 큐 교체 때 빠졌습니다.
- TO-BE: 함수에 들어올 때 두 인자를 항상 0으로 초기화합니다.

## Implementation

- `src/storage/page_buffer.c`: `pgbuf_peek_stats()`의 초기화 목록에 두 인자를 추가했습니다. 테스트에서 private 큐가 `NULL`인지 확인하는 `bridge_pgbuf_private_queues_are_null()`도 추가했습니다.
- `unit_tests/oos`: `CUBRID_NUM_PRIVATE_CHAINS=0`에서 두 인자가 0이 되는지 확인하는 `SERVER_MODE` 테스트를 추가했습니다.

## Remarks

- `statdump` 출력은 바뀌지 않습니다. 현재 호출자인 `perf_monitor.c`는 0으로 초기화된 버퍼를 넘깁니다.
- big private victim 큐의 등록과 승격 정책은 바꾸지 않습니다. 이 PR의 초기 버전에는 정책 변경이 있었지만, A/B 측정에서 유의한 개선이 확인되지 않아 제외했습니다. 측정 결과는 JIRA 이슈와 [리뷰 보고서](https://github.com/vimkim/my-cubrid-docs/blob/main/cbrd-27267/code-review-pr9657-9e3241483f.md)에 있습니다.
