## 목적

[CBRD-26954](https://jira.cubrid.org/browse/CBRD-26954)의 엔진 수정에 대한 회귀 TC를 추가합니다. guava resolved 이슈의 TC 공백 보강(CBRD-28817) 작업입니다.

- 관련 엔진 PR: CUBRID/cubrid#9136 (TC 전용 변경에 `gha-ci`를 실행하기 위한 CI-carrier Draft PR이며, 머지하지 않고 close합니다)
- TC 브랜치: `tc/pr-9136`
- 결함: `oos_find_best_page`가 필요 공간을 `rec_length + sizeof (SPAGE_SLOT)`으로 계산했습니다. `spage_max_space_for_new_record`가 이미 슬롯을 빼고 돌려주므로 슬롯이 두 번 계산되어, 값이 딱 들어갈 OOS 페이지를 건너뛰고 새 페이지를 할당했습니다.

## 내용

- `shell/_40_guava/cbrd_26954/cases/cbrd_26954.sh` (검증 4개)
- 크기 S = 5300..5460바이트마다 S바이트 BIT VARYING 값 3개를 두 가지로 넣고 OOS 페이지 수(`SHOW HEAP OOS`의 `Oos_num_user_pages`)를 비교합니다.
  - `a_S`: 한 행에 컬럼 3개. 한 행의 OOS 값은 한 페이지에 함께 들어가며 결함이 있던 페이지 검색을 거치지 않습니다.
  - `b_S`: 컬럼 1개짜리 행 3개. 두 번째와 세 번째 값은 페이지 검색(`oos_find_best_page`)으로 앞 값이 남긴 페이지를 찾아야 합니다.
- 페이지 수를 하드코딩하지 않고 같은 실행 안의 두 테이블을 비교하므로, 페이지 레이아웃이 바뀌어도 수정 빌드에서 오탐하지 않습니다. 검증 1·3은 범위가 "세 번째 값이 딱 들어가는 경계"를 지나는지와 모든 값이 OOS인지 확인하고, 검증 2·4가 두 테이블의 페이지 수를 비교합니다.
- client-server와 standalone(`csql -S`) 모두에서 실행합니다.
- `SHOW HEAP OOS`는 file id와 header page id를 출력해 결과가 DB 상태에 따라 달라지므로, 페이지 수만 뽑아 비교하는 shell TC로 작성했습니다.

## 검증

- 수정 빌드(develop `dd84074ab8`, debug): 10/10 OK (평균 54초, 최대 82초)
- 수정만 되돌린 debug 빌드(push하지 않은 로컬 커밋): 10/10 NOK. 검증 2(cs)와 4(sa)가 S = 5388..5395에서 `b_S` 3페이지, `a_S` 2페이지로 실패하고 검증 1·3은 OK입니다.
- 수정 빌드(develop `dd84074ab8`, release): 3/3 OK (30~58초)
- CUBRID/cubrid#9136 의 `gha-ci`(`/run shell`)로 검증합니다.

## 참고

- 이슈 본문의 delete/reinsert 시나리오는 vacuum이 OOS 페이지를 회수하는 시점에 달려 있어 CS 모드에서 비결정적입니다. 같은 원인(슬롯 이중 계산)이 INSERT만으로 결정적으로 드러나므로 INSERT 시나리오로 판정합니다.
- 페이지 수는 단일 세션의 INSERT 순서만으로 정해지는 상태값이며 장비 부하에 따라 달라지지 않으므로, `shell_perf` 대상인 시간·자원 측정이 아닙니다.

🤖 Generated with [Claude Code](https://claude.com/claude-code)
