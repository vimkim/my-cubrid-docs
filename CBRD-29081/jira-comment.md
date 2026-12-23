[AI 작성] **원인 분석과 수정 결과**: TC 결함입니다. 엔진은 바꾸지 않았고 TC만 고쳤습니다.

**원인**

첫 `delete`는 잠금 대기 시간 초과가 아니라 교착 상태 때문에 중단됩니다.

1. loaddb가 `foo`의 `BU_LOCK`을 얻고, 인덱스를 다 만들 때까지 유지합니다.
2. `delete`는 `foo`의 `SCH_S_LOCK`을 쥔 채 `IX_LOCK`을 기다립니다.
3. loaddb가 인덱스를 만들려고 `SCH_M_LOCK`을 요청하면 서로 기다리게 되고, 서버가 `delete`를 중단합니다.

TC는 loaddb를 띄운 뒤 2초 자고 `ps`로 프로세스만 찾습니다. 적재가 그보다 빨리 끝나면 2번이 일어나지 않아 `delete`가 성공합니다. 내용을 확인한 CI 실패 31건이 모두 이 증상이었습니다. 같은 결함이 있는 `with_dml_1`과 `with_ddl_2`도 함께 고쳤습니다.

**수정** ([cubrid-testcases-private-ex#6130](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/6130), 2026-12-23 머지)

- 데이터 파일 끝에 다른 세션이 미리 잠근 테이블 `gate`의 행을 넣어, loaddb가 `foo`를 잠근 채 멈추게 합니다.
- `lockdb`에서 SQL이 `foo`를 기다리는 것이 보이면 `gate`를 풉니다. 적재 속도는 결과에 영향을 주지 않습니다.
- 시나리오마다 SQL이 실제로 기다렸는지 확인하는 검사를 추가했습니다. 기존 검사와 answer 파일은 그대로입니다.

**검증**

- 로컬: debug와 release 모두 28개 검사가 OK입니다.
- `gha-ci`: 세 TC가 모두 통과했습니다([실행 51295597580](https://github.com/CUBRID/cubrid/actions/runs/51295597580)). `test_shell` job은 다른 TC `cbrd_25817`(CBRD-29187) 때문에 실패했습니다.
- CI에서는 한 번 통과한 것이므로, 간헐 실패가 사라졌는지는 앞으로의 CI 이력으로 확인해야 합니다. 수정 전에 만든 `tc/pr-*` 브랜치에서는 같은 실패가 나올 수 있습니다.
