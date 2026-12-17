https://jira.cubrid.org/browse/CBRD-27872

- 새 TC `shell/_40_guava/cbrd_27872`: 큰 값 3,000개가 든 OOS 파일을 만들고 서버를 재시작한 뒤, 이어지는 INSERT가 읽는 페이지 수를 확인합니다. 첫 INSERT는 512 이상 1,024 이하여야 하고, 파일 전체 검사가 끝나면 512보다 작아야 합니다.
- 재시작 전에 비운 페이지 2,000개를 다시 쓰는지도 페이지 수와 섹터 수로 확인합니다. 검사 중에는 파일 확장을 한 번까지 허용합니다.
- 빠진 항목: 빈 페이지 목록이 상한을 넘는 경우와 검사 도중 오류는 엔진 단위 테스트 `test_oos_growth_sweep` 이 확인합니다.

| 빌드 | 결과 |
|---|---|
| 수정 전 (develop `71fa3bcf84`, release) | NOK: 첫 INSERT가 3,068페이지를 읽음. 나머지 검사 5개는 OK |
| 수정 후 release | OK 6/6, 첫 INSERT 580페이지 |
| 수정 후 debug | OK 6/6, 첫 INSERT 586페이지 |

TC changes for CUBRID/cubrid#9299. TC Branch: tc/pr-9299

Do not merge or close this PR. Only the bot does.
When CUBRID/cubrid#9299 merges, the bot merges this PR. It closes this PR if it has no change.
To drop a TC change, delete it from tc/pr-9299.

🤖 Generated with [Claude Code](https://claude.com/claude-code)
