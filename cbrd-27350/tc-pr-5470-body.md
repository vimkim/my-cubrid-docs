https://jira.cubrid.org/browse/CBRD-27350

- Related Engine PR: CUBRID/cubrid#8963
- TC Branch: `tc/pr-8963`

## Purpose

- 엔진 PR은 `cubrid spacedb -p` 의 파일 용도별 표에 `OOS` 행을 추가하고, `FILE_OOS` 공간을 `HEAP` 대신 이 행에 집계합니다.
- 이 TC PR은 새 행을 검증하는 TC를 추가하고, 행 구성이 바뀌어 실패하는 기존 TC 두 개를 고칩니다.

## Implementation

- `shell/_40_guava/cbrd_27350` (신규, 15 verdict): 새 DB의 행 순서와 0인 `OOS` 행, `-` 합계 행, OOS 값 삽입 후 `OOS` 행 증가와 `HEAP` 행 불변, `SHOW HEAP OOS` 의 `Oos_num_user_pages` 와 일치, 모든 `--size-unit`, `-S` 와 `-C` 일치, SA 모드 delete/reinsert를 확인합니다.
- `shell/_06_issues/_17_1h/cbrd_20644` (수정, 15 verdict 유지): 이 TC는 TEMP를 뺀 모든 행의 모든 값이 0보다 커야 한다고 봅니다. 새 `OOS` 행의 file table은 2 페이지라 기본 단위에서 `0.0 M` 으로 출력되어 `cbrd_20644-2`, `-5`, `-12`, `-15` 가 NOK였습니다. 이제 `OOS` 행은 TEMP 행처럼 따로 떼어 `file_count` 가 1이고 `used_size`, `total_size` 가 0보다 큰지만 확인합니다. 바꾸는 김에 description block을 추가하고, `[ ]` 안의 `$unit` 을 따옴표로 감싸고, `cubrid service stop` 을 `cubrid server stop $db` 로 바꾸고, 끝에 작업 파일을 지웁니다.
- `shell/_29_features_920/issue_11161_volume` answer 변경: `test4.answer`, `test5.answer`, `test4_windows.answer`, `test5_windows.answer` 에 `HEAP` 행 다음 줄로 `OOS 0 0 0 0 0` 한 줄만 추가했습니다. 이 TC의 `char(500)` 행은 OOS로 가지 않으므로 OOS 행은 0이 맞고, 다른 줄은 바뀌지 않습니다.
- 리뷰 지적에 따라 `cbrd_27350` 의 `[ ]` 안 명령 치환을 변수로 옮기고, 빈 값끼리 같다고 판정하지 않게 했습니다.

## Remarks

- 결과 (엔진 `179ecf35a1`, TC `ac00b0c23`, 로컬 CTP):
  - release: `cbrd_27350` OK 15/15, `cbrd_20644` OK 15/15, `issue_11161_volume` OK 7/7
  - debug: `cbrd_27350` OK 15/15, `cbrd_20644` OK 15/15, `issue_11161_volume` OK 7/7
  - 수정 전 `cbrd_20644` 는 같은 엔진에서 4/15 NOK였습니다 (CI run 47334819845도 같음).
- 새 기능이라 엔진 변경이 없는 develop 빌드에는 확인할 `OOS` 행이 없어서, `cbrd_27350` 은 변경 빌드에서만 실행했습니다.
- shell TC로 다루지 않은 A/C와 이유:
  - "같은 DB 이미지에서 이전 버전 `HEAP` = 변경 버전 `HEAP + OOS`": 두 빌드를 비교해야 하는데 shell TC는 빌드 간 비교를 하지 않습니다. 엔진 PR에서 같은 DB 이미지로 직접 확인했습니다. 이 TC의 check 5는 OOS 삽입 뒤 `HEAP` 행이 그대로인지 확인합니다.
  - "pack/unpack 왕복이 새 항목을 보존": 엔진 PR의 unit test `test_oos_spacedb` 가 확인합니다.
  - "`SHOW HEAP OOS` schema와 `diagdb -d2` owner 출력 불변": 엔진 PR은 이 두 출력을 바꾸지 않으며, 기존 `shell/_40_guava/cbrd_26659/cbrd_26659_utility` 가 두 출력을 answer와 비교하고 이 PR의 CI에서 통과했습니다.
