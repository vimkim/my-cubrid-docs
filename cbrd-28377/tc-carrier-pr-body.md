https://jira.cubrid.org/browse/CBRD-28377

## Purpose

- CBRD-28377 수정(#8757)을 검증하는 shell TC `shell/_40_guava/cbrd_28377`을 `gha-ci`에서 돌리기 위한 PR입니다.
- TC 저장소 PR은 혼자서 `gha-ci`를 실행할 수 없어서, 이 draft 엔진 PR로 `tc/pr-<N>` 브랜치를 만들고 CI를 돌립니다.

## Implementation

- 엔진 코드 변경은 없습니다(빈 커밋 하나).
- TC 변경은 `CUBRID/cubrid-testcases-private-ex`의 `tc/pr-<N>` 브랜치에 있습니다.

## Remarks

- TC PR만 병합합니다. 이 draft 엔진 PR은 TC PR이 병합된 뒤 병합하지 않고 닫습니다.
