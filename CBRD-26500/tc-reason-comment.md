[~hikwon] CBRD-26500은 CTP TC를 추가하지 않습니다. 사유와 수정 검증 내용을 남깁니다.

**1. 왜 CTP TC로 판정할 수 없는가**

- `Data_page_buffer_hit_ratio`는 `(fetches - ioreads) * 10000 / fetches`로 계산합니다. 두 카운터는 원자적이지 않게 따로 증가하고 statdump는 둘을 같은 순간에 읽지 않습니다. 읽는 순간 `ioreads`가 `fetches`보다 크면 부호 없는 뺄셈이 넘쳐 `4034632613888.00` 같은 값이 나왔습니다.
- 그 순간은 수정이 빠진 빌드에서도 드뭅니다. 1M × 1M 조인과 `cubrid statdump -i 1`을 약 3분 동시에 실행했을 때 540개 값 중 잘못된 값은 0개였습니다. 이슈 본문은 10M × 10M 조인에서 보았습니다.
- 순서를 고정할 수단이 없습니다. `perf_monitor.c`에는 fault injection 지점이 없고, 비율을 계산하는 `perfmon_server_calc_stats ()`는 static 함수라 SQL이나 유틸리티로 원하는 카운터 값을 넣을 수 없습니다.
- 그래서 TC를 만들어도 수정이 빠진 빌드에서 결정적으로 실패하게 만들 수 없어 회귀 판정에 쓸 수 없습니다. 10M 행 조인을 TC에 넣으면 실행 시간만 늘고 결과는 여전히 확률적입니다.

**2. 수정은 무엇으로 검증했는가**

- 수정 PR [cubrid#7157](https://github.com/CUBRID/cubrid/pull/7157)(develop 머지 2026-10-20, `14b0b1cbd9`). 비율을 계산할 때 뺄셈 전에 음수가 될 차이를 0으로 바꿉니다. 같은 형태인 `Log_page_buffer_hit_ratio`와 `Data_page_allocate_time_ratio`도 함께 고쳤습니다. 카운터 자체는 바뀌지 않습니다.
- 수정 후 1M × 1M 조인과 `cubrid statdump -i 1`을 약 3분 동시에 실행했고, 세 비율의 498개 값이 모두 0.00–100.00 범위였습니다.
- 제한: 수정 전 빌드가 같은 절차에서 실패하는 것(음성 대조)은 1M 규모에서 재현하지 못했습니다. 수정은 코드 리뷰로 확인한 계산식 변경입니다.

**3. 회귀 감시**

- QA 표의 근접 TC `shell/_06_issues/_16_2h/cbrd_20615`은 `cubrid statdump -s hit_ratio`가 출력하는 통계 이름을 비교하고, 값의 범위는 보지 않습니다. 값의 범위를 보는 검사를 더해도 위 이유로 수정 전 빌드에서 실패하지 않으므로 보강하지 않습니다.
