## 목적

[CBRD-28296](https://jira.cubrid.org/browse/CBRD-28296): shell `bug_bts_13242`가 develop PR CI에서도 간헐적으로 실패합니다(최근 CI 480회 중 18회). lock 개수는 answer와 맞지만 lock holder 줄이 달라지는 실패로, lock dump가 SELECT 완료 전에 실행되는 경합으로 봅니다(추정, 재현하지 않음).

- 관련 엔진 PR: CUBRID/cubrid#8896 (TC 전용 변경에 `gha-ci`를 실행하기 위한 CI-carrier Draft PR이며, 머지하지 않고 close합니다)
- TC 브랜치: `tc/pr-8896`
- 이전 단독 PR #5083 의 두 커밋을 그대로 옮겼습니다.

## 내용

이 수정은 #4360(엔진 CUBRID/cubrid#7925의 TC PR)에 있었지만 develop에 반영되지 않았습니다.

- lock 개수를 기다리는 polling 대신 barrier(`;shell_cmd`)를 씁니다. SQL 세션이 SELECT를 끝낸 뒤 신호를 보내고, lock dump가 끝날 때까지 트랜잭션을 유지합니다.
- SQL 세션의 오류 출력은 실패로 보고합니다.
- answer 파일은 현재 develop 것을 그대로 둡니다(250K lock size #4086, `_db_synonym` holder Count #5241 반영).

## 검증

- develop `de4bb116e5`(debug)에서 5회 실행해 5회 모두 PASS였습니다(각 회차 lockdb 6회 호출). 실패율이 약 4%라서 5회 통과로 경합이 사라졌다고 증명할 수는 없습니다. 머지 후 정기 회귀에서 확인이 필요합니다.
- CUBRID/cubrid#8896 의 `gha-ci`(`/run all`)로 검증합니다.

🤖 Generated with [Claude Code](https://claude.com/claude-code)
