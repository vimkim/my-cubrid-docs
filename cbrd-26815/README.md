# CBRD-26815

OOS 행을 unloaddb로 읽을 때 JSON 역직렬화가 죽던 회귀(bigPageSize.sh 2 - json). 수정은 cubrid#7392(`bceac0ddc7`)로 feat/oos에 들어가 OOS 머지 cubrid#7990으로 develop에 반영됐다.

| 문서 | 용도 |
|---|---|
| [tc-reason-comment.md](tc-reason-comment.md) | CBRD-28817 TC 공백 보강: 빈 draft TC PR 4개를 닫고 기존 TC `bigPageSize`가 결함을 검증한다는 JIRA 댓글(QA 멘션), 2026-12-11 |
| [tc-pr-cleanup-plan.md](tc-pr-cleanup-plan.md) | draft TC PR 4개와 엔진 PR cubrid#7193 정리 작업 목록과 닫기 댓글 문안 |
