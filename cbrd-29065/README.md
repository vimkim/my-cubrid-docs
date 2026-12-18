# CBRD-29065 Committed OOS reclaim meets a permanent read error

[CBRD-29065](https://jira.cubrid.org/browse/CBRD-29065): 커밋된 OOS 회수가 디스크 읽기 오류(`ER_IO_READ`)를 만나면 서버가 멈추고(vacuum 알림 경로는 재기동마다 반복), 재기동 복구의 재실행은 오류를 삼켜 chain을 보고 없이 남기던 문제. 수정은 `CUBRID/cubrid` 브랜치 `CBRD-29065`(현재 head `28e0ce64f9`, develop 병합 포함), draft PR [#9315](https://github.com/CUBRID/cubrid/pull/9315). 정책 개정안은 OOS-ADR-0013(proposed, cubrid-oos-context, 승인 전 미게시).

Last modified: 2026-12-18, Asia/Seoul.

| File | What it contains | Created | Last modified | Why it was created |
| --- | --- | --- | --- | --- |
| [pr-body.md](pr-body.md) | 엔진 draft PR 본문 | 2026-12-17 | 2026-12-17 | PR을 만들기 전에 본문을 남기도록 작성 |
| [pr-context.md](pr-context.md) | PR의 소스 커밋, 대상, 게시 작업, 정적 검사와 기존 실패 기록 | 2026-12-17 | 2026-12-17 | PR 게시를 이어서 하거나 다시 확인할 수 있도록 작성 |
| [pr-9315-review.md](pr-9315-review.md) | PR #9315 head `4eeae1f7a8` 코드 리뷰: 결정 필요(ADR-0013), 확인된 결함 없음, 비차단 개선점 5건, TC 검사 | 2026-12-17 | 2026-12-17 | cubrid-pr-flow 자체 리뷰 결과를 PR 독자에게 남기도록 작성 |
| [pr-9315-review-attempt3.md](pr-9315-review-attempt3.md) | PR #9315 head `28e0ce64f9`(develop 병합 뒤) 3차 코드 리뷰: 결정 필요(ADR-0013 미승인), 확인된 결함 없음, 병합 후 안전 사실 S1~S8 재확인, 비차단 개선점 3건, TC 검사 | 2026-12-18 | 2026-12-18 | cubrid-pr-flow 3차 자체 리뷰 결과를 PR 독자에게 남기도록 작성 |
