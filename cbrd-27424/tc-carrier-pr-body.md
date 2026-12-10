https://jira.cubrid.org/browse/CBRD-27424

## Purpose

- CBRD-27424(standalone loaddb와 CSQL workspace 쓰기의 OOS 지원)의 기존 TC `shell/_40_guava/cbrd_26659/cbrd_26659_utility`는 `loaddb -S`만 검사하고, `csql -S`에서 client workspace가 내려 쓰는 INSERT/UPDATE는 검사하지 않습니다. guava resolved 이슈의 TC 공백 보강(CBRD-28817)으로 이 경로의 검사를 추가합니다.
- AS-IS: `csql -S`의 workspace 쓰기에서 OOS 변환이 빠져도 이를 잡는 CTP TC가 없습니다.
- TO-BE: 그 변환이 빠지면 `cbrd_26659_utility`의 새 검사 46·48이 NOK를 냅니다.
- 변경은 테스트 케이스뿐입니다. 이 Draft PR은 그 TC 변경에 CI를 실행하기 위한 것입니다.

## Implementation

- 엔진 코드는 바꾸지 않습니다. GitHub가 PR을 받도록 빈 커밋 1개만 있습니다.
- TC 변경은 `CUBRID/cubrid-testcases-private-ex`의 `tc/pr-<이 PR 번호>` 브랜치에 있습니다 (`shell/_40_guava/cbrd_26659/cbrd_26659_utility/cases/`).
  - CS와 SA(`csql -S`) 각각에서 `insert_execution_mode=0`으로 OOS 크기 값을 INSERT하고, 행 트리거로 workspace를 거치는 UPDATE를 한 뒤 값, 행별 HAS_OOS, OOS 조각 수를 answer와 비교합니다 (검사 41-48).

## Remarks

- 이 Draft PR은 TC 전용 변경을 위해 `tc/pr-<N>`을 만들고 `gha-ci`로 검증하기 위한 CI-carrier PR입니다.
- 비공개 TC PR(`CUBRID/cubrid-testcases-private-ex`의 `tc/pr-<N>`)만 리뷰·머지합니다. 이 Draft 엔진 PR은 TC PR 머지 후 머지 없이 close합니다.
- 공개 TC 저장소(`CUBRID/cubrid-testcases`)의 `tc/pr-<N>`에는 변경이 없으며 Draft로 둡니다.
- 로컬 검증: 수정 빌드 debug·release 48/48 OK, SA workspace OOS 변환만 되돌린 debug 빌드 38 OK / 10 NOK. 자세한 내용은 TC PR 본문에 있습니다.

🤖 Generated with [Claude Code](https://claude.com/claude-code)
