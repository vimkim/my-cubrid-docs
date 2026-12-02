https://jira.cubrid.org/browse/CBRD-28296

## Purpose

- shell 테스트 `bug_bts_13242`가 develop PR CI에서 간헐적으로 실패합니다. lock 개수는 answer와 같지만 lock holder 줄이 달라집니다.
- AS-IS: lock dump(`cubrid lockdb`)가 SQL 세션의 SELECT 완료 전에 실행될 수 있어 결과가 흔들립니다.
- TO-BE: SQL 세션이 SELECT를 끝낸 뒤에 lock dump를 실행하도록 테스트를 고칩니다.
- 수정은 테스트 케이스만 바꿉니다. 이 Draft PR은 그 TC 변경에 CI를 실행하기 위한 것입니다.

## Implementation

- 엔진 코드는 바꾸지 않습니다. GitHub가 PR을 받도록 빈 커밋 1개만 있습니다.
- TC 변경은 `CUBRID/cubrid-testcases-private-ex`의 `tc/pr-<이 PR 번호>` 브랜치에 있습니다 (`shell/_06_issues/_14_1h/bug_bts_13242/cases/bug_bts_13242.sh`).
  - lock 개수 polling 대신 barrier(`;shell_cmd`)를 씁니다. SQL 세션이 SELECT를 끝낸 뒤 신호를 보내고, lock dump가 끝날 때까지 트랜잭션을 유지합니다.
  - SQL 세션의 오류 출력은 테스트 실패로 보고합니다.
- 이 변경은 이전에 단독 TC PR CUBRID/cubrid-testcases-private-ex#5083 으로 올렸던 것을 옮긴 것입니다.

## Remarks

- 이 Draft PR은 TC 전용 변경을 위해 `tc/pr-<N>`을 만들고 `gha-ci`로 검증하기 위한 CI-carrier PR입니다.
- 비공개 TC PR(`CUBRID/cubrid-testcases-private-ex`의 `tc/pr-<N>`)만 리뷰·머지합니다. 이 Draft 엔진 PR은 TC PR 머지 후 머지 없이 close합니다.
- 공개 TC 저장소(`CUBRID/cubrid-testcases`)의 `tc/pr-<N>`에는 변경이 없으며 Draft로 둡니다.
- 실패는 간헐적(약 4%)이어서 CI 한 번의 PASS로 경합이 사라졌다고 증명할 수는 없습니다. 머지 후 정기 회귀에서 확인이 필요합니다.
