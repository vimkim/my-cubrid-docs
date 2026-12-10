## 목적

[CBRD-27424](https://jira.cubrid.org/browse/CBRD-27424)(standalone loaddb와 CSQL workspace 쓰기의 OOS 지원)의 TC 공백을 보강합니다. guava resolved 이슈의 TC 공백 보강(CBRD-28817) 작업입니다.

- 관련 엔진 PR: CUBRID/cubrid#9139 (TC 전용 변경에 `gha-ci`를 실행하기 위한 CI-carrier Draft PR이며, 머지하지 않고 close합니다)
- TC 브랜치: `tc/pr-9139`
- CBRD-27424는 standalone 쓰기 두 경로에 OOS 배치 규칙을 적용합니다.
  1. `cubrid loaddb -S`: 기존 `cbrd_26659_utility`의 검사 29-40이 이미 다룹니다.
  2. client workspace가 내려 쓰는 CSQL 쓰기: `insert_execution_mode=0`의 `INSERT ... VALUES`와, 행 트리거 때문에 workspace를 거치는 `UPDATE`. 이 경로를 다루는 TC가 없었습니다.
- 수정 전 `csql -S`는 이 값들을 inline으로 저장했습니다. 값은 맞지만 HAS_OOS인 행이 없고 테이블에 OOS 파일도 없어서, 값만 비교하면 수정이 빠져도 통과합니다.

## 내용

커밋 1개: `Revise testcase for cbrd_26659_utility: check OOS of client workspace writes (CBRD-27424)`

- `cbrd_26659_utility.sh`: 기존 흐름 뒤에 검사 41-48을 추가합니다. CS 모드(`u_ws_c`, 서버 실행 중)와 SA 모드(`u_ws_s`, `csql -S`, 서버 정지)에서 각각:
  - `SET SYSTEM PARAMETERS 'insert_execution_mode=0'` 뒤 `;get`이 `insert_execution_mode=0`을 출력하는지, INSERT 3건이 성공하는지 확인합니다 (41, 45).
  - 값(길이와 MD5), 행별 HAS_OOS, OOS 조각 수를 `cbrd_26659_utility_ws_insert.answer`와 비교합니다: 조각 5개 (42, 46).
  - `BEFORE UPDATE` 행 트리거를 만들고 작은 행을 5107바이트로 키운 뒤, 트리거가 한 번 실행됐는지 확인합니다 (43, 47).
  - `cbrd_26659_utility_ws_update.answer`와 비교합니다: 그 행이 HAS_OOS가 되고 조각 6개 (44, 48).
- answer 파일 2개를 추가합니다. `SHOW HEAP OOS` 출력의 테이블 이름을 `u_ws_?`로 가려 두 모드가 answer 하나를 같이 씁니다.
- 검사 1-40과 기존 answer 파일은 바꾸지 않습니다. SQL은 이 흐름 TC의 나머지와 같이 heredoc으로 둡니다.

## 검증

native cubrid-testkit focused run(격리 slot, `shell_ci.conf`, 케이스 1개), CTP `3c2e99197`, TC 커밋 `3a23fd60b`(이 브랜치의 `5735b0891`와 내용 동일).

| 엔진 | 빌드 | 결과 | 실행 시간 |
| --- | --- | --- | --- |
| develop `dd84074ab8` (수정 포함) | debug | 48/48 OK | 84초 |
| develop `dd84074ab8` (수정 포함) | release | 48/48 OK | 66초 |
| `dd84074ab8` + SA workspace OOS 변환만 되돌린 로컬 커밋(push하지 않음) | debug | 38 OK, 10 NOK | 84초 |

- 되돌린 빌드에서 실패하는 검사: 30-33(`loaddb -S`, 기존 검사), 36-39(`loaddb -S --no-logging`, 기존 검사), 46·48(새 SA workspace 검사: INSERT와 UPDATE 뒤 HAS_OOS 0, OOS 파일 없음).
- 같은 빌드에서 CS 검사 41-44는 모두 OK입니다. 되돌림이 `SA_MODE`만 바꾸므로 예상한 결과입니다. 45·47은 파라미터 적용과 트리거 실행만 확인하므로 OK입니다.
- `cubrid-tc-rules-check`: PASS, 0 error (shell TC는 아직 검사 대상이 아니라 3개 skipped). `shell/rules/writing-rules.md`와 직접 대조했습니다.
- CUBRID/cubrid#9139 의 `gha-ci`(`/run shell`)로 검증합니다.

🤖 Generated with [Claude Code](https://claude.com/claude-code)
