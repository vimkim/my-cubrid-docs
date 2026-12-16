https://jira.cubrid.org/browse/CBRD-28918

- 새 TC `shell/_06_issues/_26_2h/cbrd_28918`: 서버를 CPU 2개로 제한하고 `max_connection_worker` 를 2, 3, 8, 2147483647로 바꿔 가며 시작합니다. 매번 서버가 시작하는지, `paramdump` 값과 connection worker 스레드 수가 2인지, 질의에 응답하는지 확인합니다.
- 기존 TC `shell/_40_guava/cbrd_28270`: 엔진 수정으로 사실과 달라지는 설명 문장만 고쳤습니다. 판정은 그대로입니다.
- 빠진 항목: 0을 거부하는 동작은 기존 TC `cbrd_27344` 가 검사합니다. 컨테이너 CPU 한도는 TC에서 만들 수 없어 `taskset` 으로 대신했습니다.

| TC | 수정 전 (develop `5ec2446b1c`, debug) | 수정 후 debug | 수정 후 release |
|---|---|---|---|
| `cbrd_28918` | NOK 3개 (3, 8, 2147483647에서 시작 실패) | OK 16/16 | OK 16/16 |
| `cbrd_28270` | 실행하지 않음 | OK 19/19 | 실행하지 않음 |

🤖 Generated with [Claude Code](https://claude.com/claude-code)
