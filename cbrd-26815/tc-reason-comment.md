[~hikwon] CBRD-26815는 새 TC를 머지하지 않습니다. 이 결함은 이미 있는 TC가 검증하므로, 열려 있던 draft TC PR 4개는 머지하지 않고 닫았습니다.

**1. draft TC PR 4개에는 TC 변경이 없습니다**

- cubrid-testcases [#2779](https://github.com/CUBRID/cubrid-testcases/pull/2779)·[#2785](https://github.com/CUBRID/cubrid-testcases/pull/2785)와 cubrid-testcases-private-ex [#3329](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/3329)·[#3335](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/3335)는 엔진 PR [cubrid#7193](https://github.com/CUBRID/cubrid/pull/7193)·[cubrid#7195](https://github.com/CUBRID/cubrid/pull/7195)을 열 때 TC 동기화 봇이 자동으로 만든 PR입니다.
- 네 브랜치(`tc/pr-7193`, `tc/pr-7195`)에는 봇의 초기화 커밋 1개만 있고 바뀐 파일이 없습니다. 머지해도 TC가 추가되지 않습니다.
- 결함 수정은 두 엔진 PR이 아니라 [cubrid#7392](https://github.com/CUBRID/cubrid/pull/7392)(`bceac0ddc7`)로 feat/oos에 들어갔고, OOS 머지 [cubrid#7990](https://github.com/CUBRID/cubrid/pull/7990)으로 develop에 반영됐습니다. 그래서 cubrid#7193도 머지하지 않고 닫았습니다(cubrid#7195는 2026-07-01에 이미 닫힘).

**2. 결함은 기존 TC가 검증합니다**

- 이 이슈는 cubrid-testcases-private-ex의 `shell/_35_cherry/issue_21654_server_side_loaddb/bigPageSize/cases/bigPageSize.sh`가 실패해서 발견됐습니다(이슈 제목의 "bigPageSize.sh 2 - json").
- 이 TC는 JSON·CLOB·BLOB·긴 VARCHAR 컬럼을 가진 행을 넣고, `unloaddb`로 내린 뒤 `loaddb -C`로 다른 DB에 올리고, 두 DB의 조회 결과(`json_extract(j,'$[500]')` 포함)를 비교합니다. 수정 전에는 `unloaddb`가 OOS로 저장된 JSON 값을 읽다 역직렬화 assertion으로 종료해 NOK였습니다.
- 이 TC는 develop의 shell 테스트에 포함되어 있습니다. 2026-12-10에 develop 기반 PR 8건의 gha-ci `test_shell`에서 모두 통과했습니다(같은 실행의 다른 TC 실패와는 무관).
- OOS 머지 때 이 TC에서 바뀐 것은 조회 결과 순서를 고정하는 `ORDER BY ... , id` 한 줄뿐이라 판정 기준은 그대로입니다(cubrid-testcases-private-ex [#5015](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/5015)).
