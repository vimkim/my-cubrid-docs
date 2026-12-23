https://jira.cubrid.org/browse/CBRD-29081

## Purpose

- 서버측 loaddb TC `with_dml_1`, `with_dml_2`, `with_ddl_2`가 간헐적으로 NOK가 되는 문제를 고칩니다. 엔진 결함이 아니라 TC 결함입니다.
- AS-IS: TC는 loaddb를 띄운 뒤 2초 자고 `ps`로 프로세스를 찾고 나서 SQL을 보냅니다. 적재가 그보다 빨리 끝나면 SQL이 loaddb와 겹치지 않습니다. 그러면 중단되어야 할 첫 `delete`나 `create index`가 성공해서 answer와 달라집니다.
- TO-BE: 적재 속도와 관계없이 SQL이 항상 loaddb의 잠금을 기다립니다.

첫 SQL이 중단되는 이유는 교착 상태입니다. SQL은 `foo`의 `SCH_S_LOCK`을 쥔 채 loaddb의 `BU_LOCK`이 풀리기를 기다립니다. loaddb가 인덱스를 만들려고 `SCH_M_LOCK`을 요청하면 서로 기다리게 되어 서버가 SQL을 중단합니다.

## Implementation

- 데이터 파일 끝에 테이블 `gate`의 행을 하나 추가하고, 다른 csql 세션이 `gate`를 미리 잠급니다. loaddb는 `foo`를 잠근 채 `gate`에서 멈춥니다.
- `lockdb`에서 SQL이 `foo`를 기다리는 것이 보이면 `gate`를 풉니다.
- 시나리오마다 "loaddb가 `foo`를 `BU_LOCK`으로 잠근 동안 SQL이 기다렸다"는 검사를 하나 추가했습니다. 전에는 인덱스 파일이 없는 시나리오가 겹치지 않아도 통과했습니다.
- 기존 검사와 answer 파일은 그대로입니다.

## Remarks

- 결과: 세 TC 합계로 release OK 28/28, debug OK 28/28
- CI: [CUBRID/cubrid#9458](https://github.com/CUBRID/cubrid/pull/9458)의 `gha-ci`에서 세 TC가 모두 통과했습니다([실행 51295597580](https://github.com/CUBRID/cubrid/actions/runs/51295597580)). `test_shell` job은 다른 TC `cbrd_25817` 하나 때문에 실패했습니다. 이 TC는 12-18부터 다른 PR에서도 같은 증상으로 실패하며 [CBRD-29187](https://jira.cubrid.org/browse/CBRD-29187)에서 다룹니다. 간헐 실패라서 한 번 통과한 것이 문제가 사라졌다는 증명은 아닙니다.
- CI에서 돌린 TC 변경은 [#6122](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/6122)이며, 이 PR과 세 TC의 diff가 같습니다. 엔진 변경이 없어 CUBRID/cubrid#9458은 머지하지 않고 닫으므로, 머지는 이 PR로 합니다.
- 수정 전 TC는 로컬에서 적재가 느려 모두 OK입니다. 대신 loaddb가 끝난 뒤 `delete`를 실행하면 CI 실패와 같은 결과(`1 row affected`, 999999건)가 나옵니다.
- 행을 1,000개나 100,000개로 줄여 적재를 빨리 끝내도 20회 모두 OK입니다. 반대로 `gate`를 바로 풀어 겹침을 없애면 6회 모두 새 검사가 NOK입니다(`with_dml_2` 기준, debug).
- 같은 디렉터리의 `with_ddl_1`도 같은 방식으로 기다리지만, 겹치지 않아도 결과가 같고 CI 실패 이력이 없어 바꾸지 않았습니다.
- [#6122](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/6122)에 같은 변경이 있습니다. #6122는 CI 확인용이라 머지하지 않고, 이 PR로 리뷰하고 머지합니다.

🤖 Generated with [Claude Code](https://claude.com/claude-code)
