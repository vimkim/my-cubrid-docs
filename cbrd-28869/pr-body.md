https://jira.cubrid.org/browse/CBRD-28869

## Purpose

- shell TC `_enhance_csql03`의 수정본을 머지하기 전에 `gha-ci`에서 돌려 보기 위한 임시 Draft PR입니다. **머지하지 않습니다.**
- AS-IS: 4번 검사가 다른 csql의 로그인이 끝나기 전에 `;k 2`를 실행하면 종료가 거부되어 간헐적으로 NOK가 될 수 있습니다.
- TO-BE: 로그인이 끝난 csql을 찾아 종료하고, 목록에서 사라졌는지 확인합니다.

## Implementation

- 엔진 코드는 바꾸지 않습니다. 이 PR에는 빈 커밋 하나만 있습니다.
- TC 변경은 `cubrid-testcases-private-ex`의 `tc/pr-<이 PR 번호>` 브랜치에 올립니다.
- 바뀌는 파일은 `shell/_01_utility/_38_csql/_enhance_csql03/cases/_enhance_csql03.sh` 하나입니다.

## Remarks

- 로컬에서는 디버그 빌드와 릴리스 빌드 모두 7개 검사가 OK입니다.
- 간헐 실패라서 CI가 한 번 통과해도 문제가 사라졌다는 증명은 아닙니다. 수정본이 CI 환경에서 정상 동작하는지만 확인합니다.
- 확인이 끝나면 이 PR은 머지하지 않고 닫습니다. TC는 별도의 TC 전용 PR로 올립니다.

🤖 Generated with [Claude Code](https://claude.com/claude-code)
