# CBRD-28280 리뷰 기록

Last modified: 2026-12-08 (Asia/Seoul).

[CBRD-28280](https://jira.cubrid.org/browse/CBRD-28280)은 stand-alone vacuum이 끝나지 않은 원본을 copydb가 복사해 OOS 사슬 등 vacuum 작업을 잃는 문제를 다룬다. 관련 PR은 [CUBRID/cubrid#8864](https://github.com/CUBRID/cubrid/pull/8864)와 TC PR [CUBRID/cubrid-testcases-private-ex#5314](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/5314)다.

| File | What it contains | Created | Last modified | Why it was created |
| --- | --- | --- | --- | --- |
| [code-review-pr8864.md](code-review-pr8864.md) | PR #8864(head `97a3437219`)와 TC PR #5314(head `0027793`) cubrid-code-review 보고서: 확인된 결함 없음, P3 nit 2건, TC 수정 전 실패·수정 후 통과 실행 검증 | 2026-12-02 | 2026-12-02 | 리뷰 요청된 PR #8864와 TC PR의 리뷰 결과를 PR에 공유하기 위해 |
| [tc-review-pr5314-round2.md](tc-review-pr5314-round2.md) | TC PR #5314 2차 리뷰(head `4b29c57`, 기준 `0027793`): 1차 인라인 2건 반영 확인, 확인된 결함 없음, 룰북 비차단 3건(R1–R3), head 디버그 3/3·릴리스 1/1 OK와 수정 전 엔진의 검사 2 NOK 실행 검증 | 2026-12-08 | 2026-12-08 | 작성자 재요청에 따른 변경분 재검토 결과를 공유하기 위해 |
