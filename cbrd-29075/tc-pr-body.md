https://jira.cubrid.org/browse/CBRD-29075

- 새 TC `shell/_06_issues/_26_2h/cbrd_29075`: 서버를 CPU 2개로 제한하고 다음을 확인합니다.
  - A (대조군): `max_request_concurrency=2` 로 시작하고, `SHOW JOB QUEUES` 에 slot 목표 1인 코어 2개가 보입니다.
  - B: 실행 중 `SET SYSTEM PARAMETERS` 가 `max_request_concurrency=1`, `max_request_worker=1` 을 받아들이고, 0은 거부합니다. 바꾼 값은 slot daemon이 약 50 ms 안에 적용하므로 `wait_until` 로 기다려, 두 값이 2가 되고 코어마다 slot 목표가 1인지 확인합니다. 먼저 3으로 바꾸고, daemon이 적용해 slot 목표가 2와 1인 코어가 보일 때까지 기다린 뒤 1로 바꿉니다. 그래서 2가 A에서 남은 값이 아니라 올려진 값임을 보여 줍니다.
  - C: `max_request_concurrency=1` 로 시작하고 값이 2로 올라갑니다.
  - D: `max_request_worker=1`, `max_request_concurrency=3` 으로 시작하고 두 값이 3입니다.
  - E: `max_request_concurrency=0` 이면 `Value is out of range` 로 시작하지 않습니다.
- `shell_perf` 의 `cbrd_28402`, `cbrd_28867`: 코어 수를 "받아들이는 가장 작은 값"이라고 한 주석을 "쓰는 가장 작은 값"으로 고쳤습니다. 동작은 같습니다.
- 빠진 항목: 두 파라미터는 서버 전용이라 standalone 모드 시나리오는 없습니다. 컨테이너 CPU 한도는 TC에서 만들 수 없어 `taskset` 으로 대신했습니다.

| TC | 수정 전 (develop `5c72a93aee`, debug) | 수정 후 debug | 수정 후 release |
|---|---|---|---|
| `cbrd_29075` | NOK 7개 (B에서 1 두 개 거부와 값이 바뀌지 않음 3개, C와 D 시작 실패) | OK 20/20 | OK 20/20 |

🤖 Generated with [Claude Code](https://claude.com/claude-code)
