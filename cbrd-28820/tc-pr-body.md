https://jira.cubrid.org/browse/CBRD-28820

- `shell/_40_guava/cbrd_28820` 을 추가합니다. 실패하거나 취소된 UPDATE가 OOS 값(행 밖에 따로 저장한 큰 값)을 남기거나 잃지 않는지 확인합니다.
  - 시나리오 1, 3: 여러 행 UPDATE가 unique 위반으로 실패한 뒤 COMMIT합니다(client-server, standalone).
  - 시나리오 2, 4: 다른 페이지로 옮겨진 행을 UPDATE하고 ROLLBACK합니다(client-server, standalone). 행이 같은 페이지에 남는 경우, 원래 페이지로 돌아오는 경우, 또 다른 페이지로 옮기는 경우를 나눠 확인합니다.
- 시나리오마다 같은 UPDATE를 커밋하는 테이블을 함께 둡니다. OOS 레코드 수는 트랜잭션 안, 트랜잭션 종료 뒤, `vacuumdb -S` 뒤에 비교하고, 행 값과 `checkdb` 결과도 확인합니다.
- 이 TC가 잡는 엔진 결함은 지금 없습니다. 빠져 있던 경로의 회귀를 막는 TC입니다.
- 이슈의 세 번째 경로(회수 의도 기록 실패)는 장애 주입과 실행 순서 제어가 필요해 엔진 PR의 unit test로 확인합니다.
- 검증: debug와 release 빌드에서 판정 17개가 모두 OK입니다.
