https://jira.cubrid.org/browse/CBRD-29075

- 새 TC `shell/_06_issues/_26_2h/cbrd_29075`: 서버를 CPU 2개로 제한하고 다음을 확인합니다.
  - A (대조군): `max_request_concurrency=2` 로 시작하고, `SHOW JOB QUEUES` 에 slot 목표 1인 코어 2개가 보입니다.
  - B: 실행 중 `SET SYSTEM PARAMETERS` 가 `max_request_concurrency=1`, `max_request_worker=1` 을 받아들이고, 0은 거부합니다.
  - C: `max_request_concurrency=1` 로 시작하고 값이 2로 올라갑니다.
  - D: `max_request_worker=1`, `max_request_concurrency=3` 으로 시작하고 두 값이 3입니다.
  - E: `max_request_concurrency=0` 이면 `Value is out of range` 로 시작하지 않습니다.
- 빠진 항목: 실행 중 바꾼 값을 slot daemon이 코어 수로 올리는 동작은 50 ms 주기를 기다려야 하므로 엔진의 unit test `unit_tests/system_parameter/test_request_parameters.cpp` 가 검사합니다. 두 파라미터는 서버 전용이라 standalone 모드 시나리오는 없습니다. 컨테이너 CPU 한도는 TC에서 만들 수 없어 `taskset` 으로 대신했습니다.

| TC | 수정 전 (develop `5c72a93aee`, debug) | 수정 후 debug | 수정 후 release |
|---|---|---|---|
| `cbrd_29075` | NOK 4개 (B의 1 두 개 거부, C와 D 시작 실패) | OK 14/14 | OK 14/14 |

🤖 Generated with [Claude Code](https://claude.com/claude-code)
