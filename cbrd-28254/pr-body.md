https://jira.cubrid.org/browse/CBRD-28254

## Purpose

- CBRD-28254의 회귀 TC를 gha-ci로 검증하기 위한 CI 실행용 draft PR입니다.
- AS-IS: CBRD-28254 수정(#7990)에는 단위 테스트만 있고 CTP SQL TC가 없습니다.
- TO-BE: 자동 생성되는 `tc/pr-<N>` 브랜치에 SQL TC를 올리고, 이 PR로 gha-ci를 실행합니다.

## Implementation

- 엔진 코드 변경은 없습니다. GitHub가 PR을 받도록 빈 커밋 하나만 있습니다.
- TC 변경은 `CUBRID/cubrid-testcases`의 TC PR에 있습니다: `sql/_36_guava/cbrd_28254`.

## Remarks

- TC PR만 머지하고, 이 엔진 PR은 머지하지 않고 닫습니다.
- TC PR이 열려 있는 동안 `TC Merge Gate`는 blocked로 표시됩니다. 이 PR은 머지하지 않으므로 영향이 없습니다.
