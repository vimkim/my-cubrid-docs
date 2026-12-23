https://jira.cubrid.org/browse/CBRD-29081

## Purpose

- shell TC `with_dml_1`, `with_dml_2`, `with_ddl_2`의 수정본을 머지하기 전에 `gha-ci`에서 돌려 보기 위한 임시 Draft PR입니다. **머지하지 않습니다.**
- AS-IS: loaddb가 동시에 실행할 SQL보다 먼저 끝나면, 중단되어야 할 `delete`나 `create index`가 성공해서 간헐적으로 NOK가 됩니다.
- TO-BE: SQL이 loaddb의 잠금을 기다리는 것을 확인할 때까지 loaddb가 끝나지 않게 합니다.

## Implementation

- 엔진 코드는 바꾸지 않습니다. 이 PR에는 빈 커밋 하나만 있습니다.
- TC 변경은 `cubrid-testcases-private-ex`의 `tc/pr-<이 PR 번호>` 브랜치에 올립니다.
- 바뀌는 파일은 `shell/_35_cherry/issue_21654_server_side_loaddb/` 아래의 스크립트 3개입니다. answer 파일은 그대로입니다.

## Remarks

- 로컬에서는 디버그 빌드와 릴리스 빌드 모두 세 TC의 28개 검사가 OK입니다.
- 간헐 실패라서 CI가 한 번 통과해도 문제가 사라졌다는 증명은 아닙니다. 수정본이 CI 환경에서 정상 동작하는지만 확인합니다.
- 확인이 끝나면 이 PR은 머지하지 않고 닫습니다. TC는 별도의 TC 전용 PR로 올립니다.

🤖 Generated with [Claude Code](https://claude.com/claude-code)
