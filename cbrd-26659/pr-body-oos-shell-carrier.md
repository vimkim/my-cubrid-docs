https://jira.cubrid.org/browse/CBRD-26659

## Purpose

- `CUBRID/cubrid-testcases-private-ex`의 OOS 비HA shell 테스트케이스 33건을 정규 `shell/_40_guava/`에 편입하고 `gha-ci`에서 검증하기 위한 TC 전용 CI-carrier 초안 PR입니다.
- AS-IS: 기존 [PR #5121](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/5121)은 OOS 비HA 38건을 `shell_heavy`에 두었으나 `shell_heavy`가 debug 빌드를 실행하지 않아 실패가 발생해 [PR #5811](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/5811)로 되돌렸습니다. 로컬 측정 결과 38건 모두 13.3~49.8초에 통과합니다.
- TO-BE: `develop`의 기존 6건과 중복되는 5건을 제외한 33건(TDE WAL release 호환 보강 포함)을 `tc/pr-<N>`을 통해 정규 `shell/_40_guava/`에 추가하고 `gha-ci`로 검증합니다.

## Implementation

- 엔진 소스 코드 변경은 없습니다(빈 커밋 1건만 포함한 CI-carrier 브랜치).
- 실제 테스트케이스 추가 및 수정 내용은 `TC Branch Sync`가 생성하는 `CUBRID/cubrid-testcases-private-ex`의 `tc/pr-<N>` 브랜치에 반영합니다.

## Remarks

- 이 Draft 엔진 PR은 `tc/pr-<N>` 브랜치 생성과 `gha-ci` 실행만을 목적으로 합니다.
- 검증과 리뷰가 끝나면 **변경된 `CUBRID/cubrid-testcases-private-ex` TC PR만 병합**하고, **이 Draft 엔진 PR은 병합하지 않고 닫습니다**.
