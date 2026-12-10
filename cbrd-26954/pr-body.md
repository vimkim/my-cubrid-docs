https://jira.cubrid.org/browse/CBRD-26954

## Purpose

- CBRD-26954의 엔진 수정(OOS 페이지 검색이 남은 공간이 충분한 페이지를 건너뛰던 결함)에는 CTP 회귀 TC가 없습니다. guava resolved 이슈의 TC 공백 보강(CBRD-28817)으로 shell TC를 추가합니다.
- AS-IS: 수정이 빠져도 이를 잡는 CTP TC가 없습니다.
- TO-BE: 수정이 빠지면 shell TC `cbrd_26954`가 NOK를 냅니다.
- 추가는 테스트 케이스만 합니다. 이 Draft PR은 그 TC 변경에 CI를 실행하기 위한 것입니다.

## Implementation

- 엔진 코드는 바꾸지 않습니다. GitHub가 PR을 받도록 빈 커밋 1개만 있습니다.
- TC 변경은 `CUBRID/cubrid-testcases-private-ex`의 `tc/pr-<이 PR 번호>` 브랜치에 있습니다 (`shell/_40_guava/cbrd_26954/cases/cbrd_26954.sh`).
  - 크기 S = 5300..5460바이트마다 같은 값 3개를 "한 행에 컬럼 3개"와 "컬럼 1개 행 3개"로 넣고 OOS 페이지 수를 비교합니다. 앞쪽은 결함이 없는 경로, 뒤쪽은 결함이 있던 페이지 검색 경로입니다.

## Remarks

- 이 Draft PR은 TC 전용 변경을 위해 `tc/pr-<N>`을 만들고 `gha-ci`로 검증하기 위한 CI-carrier PR입니다.
- 비공개 TC PR(`CUBRID/cubrid-testcases-private-ex`의 `tc/pr-<N>`)만 리뷰·머지합니다. 이 Draft 엔진 PR은 TC PR 머지 후 머지 없이 close합니다.
- 공개 TC 저장소(`CUBRID/cubrid-testcases`)의 `tc/pr-<N>`에는 변경이 없으며 Draft로 둡니다.
- 로컬 검증: 수정 빌드 debug 10/10 OK, release 3/3 OK, 수정만 되돌린 debug 빌드 10/10 NOK. 자세한 내용은 TC PR 본문에 있습니다.
