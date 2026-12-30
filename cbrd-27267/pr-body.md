https://jira.cubrid.org/browse/CBRD-27267

## Purpose

- 페이지 버퍼의 큰 private victim 큐(`big_private_lrus_with_victims`)가 초기 등록과 quota 재조정(할당량 재계산) 뒤에도 비어 있는 문제와, private 큐가 없을 때 통계 출력 인자가 초기화되지 않는 회귀를 수정합니다.
- AS-IS: `pgbuf_lfcq_add_lru_with_victims()`는 큰 private LRU 리스트(교체 대상 페이지를 담는 세션별 목록)도 항상 일반 private 큐(`private_lrus_with_victims`)에만 등록합니다. 이미 큐 플래그(`PGBUF_LRU_VICTIM_LFCQ_FLAG`)가 설정된 리스트는 이후 크기가 커지거나 `pgbuf_adjust_quotas()`로 quota가 줄어도 큰 private 큐로 승격되지 않아, `restricted == true` 경로가 비어 있는 big 큐를 보고 `shared_lrus_with_victims` 탐색으로 넘어가야 했습니다. 또한 `num_private_chains = 0` 또는 `SA_MODE`처럼 private 큐가 `NULL`일 때 `pgbuf_peek_stats()`가 `*lfcq_big_prv_num`, `*lfcq_prv_num`을 0으로 초기화하지 않았습니다.
- TO-BE: 큰 private 조건(`count > 100 && count > 2 * quota && count_vict_cand > 1`)을 만족하는 리스트는 등록 시 `big_private_lrus_with_victims`로 직접 들어가고, `pgbuf_adjust_quotas()` 직후 일반 큐 항목도 유한 개수(`MIN(size, PGBUF_PRIVATE_LRU_COUNT)`)만큼 재분류되어 승격됩니다. `pgbuf_peek_stats()`는 진입 시 두 출력 인자를 항상 0으로 초기화합니다.

## Implementation

- `src/storage/page_buffer.c`:
  - `PBGUF_BIG_PRIVATE_MIN_SIZE` 오타를 `PGBUF_BIG_PRIVATE_MIN_SIZE`로 정리하고 공통 판정 매크로 `PGBUF_LRU_LIST_IS_BIG_PRIVATE(list)`를 추가해 등록·승격·소비 경로의 조건을 통일했습니다.
  - `pgbuf_lfcq_add_lru_with_victims()`가 `PGBUF_LRU_LIST_IS_BIG_PRIVATE()` 조건을 만족하는 private 리스트를 `big_private_lrus_with_victims`에 직접 등록하도록 변경했습니다(실패 시 `PGBUF_LRU_VICTIM_LFCQ_FLAG` 롤백 유지).
  - `pgbuf_lfcq_promote_big_private_lrus()`를 추가하고 `pgbuf_adjust_quotas()`에서 호출해 일반 private 큐의 항목을 유한 개수만큼 재평가하여 big 큐 승격, 일반 큐 유지, 또는 만료 시 플래그 해제를 1-토큰 불변식 안에서 수행합니다.
  - `pgbuf_peek_stats()` 진입 시 `*lfcq_big_prv_num = 0;`, `*lfcq_prv_num = 0;`을 초기화해 CBRD-21799 전환 시 누락된 `NULL` 큐 계약을 복구했습니다.
  - `CUBRID_UNIT_TEST_ENABLED && SERVER_MODE` 전용 `bridge_pgbuf_*` 테스트 헬퍼를 추가했습니다.
- `unit_tests/oos/test_pgbuf_big_private_queue_server.cpp`, `unit_tests/oos/CMakeLists.txt`:
  - 직접 big 라우팅 및 경계값, `pgbuf_adjust_quotas()` 유한 재분류, `restricted == true`/`false` 소비·재등록·강등, `CUBRID_NUM_PRIVATE_CHAINS=0`에서의 `pgbuf_peek_stats()` 0 초기화를 검증하는 결정적 `SERVER_MODE` 단위 테스트 2개 ctest 항목을 추가했습니다.

## Remarks

- `Num_lfcq_big_private_lists`, `Num_lfcq_prv_get_big` 통계 이름·의미와 `extended_statistics_activation` 기본값은 변경하지 않았습니다(CBRD-27266 범위 유지).
- 내부 큐 소속과 `NULL` 큐 출력 계약은 SQL/shell에서 타이밍에 의존하지 않고 결정적으로 검증하기 어려워 `SERVER_MODE` 단위 테스트로 배정했고, 기존 `statdump` shell TC와 호환됩니다.

### Test Plan

- 정적 검사 및 빌드: `.github/workflows/codestyle.sh`, Apache 2.0 라이선스 헤더, `cppcheck --enable=warning` 통과; `release` (`-Werror`, `-DNDEBUG`) 및 `debug` + unit test 빌드 완료.
- 단위 테스트: `ctest --no-tests=error -R "^(oos_setup_db|oos_cleanup_db|test_pgbuf_.*_server)$" --output-on-failure` 7/7 통과.
- `release` 교차 A/B 5쌍 측정 (NVMe 임시 볼륨, `data_buffer_size=32M`, `num_private_chains=4`, `enable_string_compression=no`, `max_parallel_workers=0`, `median (min..max)`):
  - W1 (유휴 big clean 리스트 + `UPDATE t2` 3,000행): `BASE` `0.090s (0.089..0.095)` (`all_fail=198`, `hi_w=6`, `lo_w=187`, `prv_big=96`) vs `OPT1` `0.095s (0.090..0.101)` (`all_fail=72`, `hi_w=6`, `lo_w=66`, `prv_big=149`).
  - W2 (동시 `UPDATE t2`/`t3` + `t_shared` 조회 + `t4` 스캔): `BASE` `0.286s (0.257..0.408)` (`all_fail=4764`, `hi_w=528`, `lo_w=545`, `prv_big=318`) vs `OPT1` `0.311s (0.277..0.328)` (`all_fail=4381`, `hi_w=453`, `lo_w=595`, `prv_big=358`).
  - W3 (유휴 `t1`/`t2` + 동시 `UPDATE t3`/`t4` 800행 + `t_shared` 조회): `BASE` `0.203s (0.193..0.213)` (`all_fail=0`, `hi_w=0`, `lo_w=0`, `prv_big=41`) vs `OPT1` `0.206s (0.184..0.243)` (`all_fail=0`, `hi_w=0`, `lo_w=0`, `prv_big=4`).
- 측정 해석 및 한계:
  - 위 NVMe A/B에서 W1/W2/W3 실행 시간 중앙값 차이는 3~25ms로 반복 오차 범위 내에 있으며, 처리량이나 지연 시간의 성능 개선은 확인되지 않았습니다(성능 향상을 주장하지 않습니다). 이전 공용 홈 디스크 측정에서 보였던 W2/W3 꼬리 지연 스파이크도 NVMe 환경에서는 재현되지 않았습니다.
  - 본 측정은 NVMe 디스크 I/O는 분리했으나 CPU·메모리·스케줄러를 공유하는 다중 컨테이너 개발 서버에서 수행되었으며, 전용 원격 벤치마크 머신(`iusefedorabtw`)은 응답 시간 초과로 재측정하지 못한 한계가 있습니다.
