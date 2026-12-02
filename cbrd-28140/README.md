# CBRD-28140 — 서버-마스터 handshake 실패 시 서버 기동 실패 처리, 소켓 누수 및 무지연 재시도 수정

[CBRD-28140](https://jira.cubrid.org/browse/CBRD-28140) 관련 분석 및 PR 리뷰 문서. 관련 PR: [CUBRID/cubrid#8792](https://github.com/CUBRID/cubrid/pull/8792).

| File | What it contains | Created | Last modified | Why it was created |
| --- | --- | --- | --- | --- |
| [code-review-pr8792.md](code-review-pr8792.md) | `CUBRID/cubrid#8792` 코드 리뷰 보고서 (`cc845fa345` 기준; 커넥터 실패 경로·마스터 자동 재기동 정책 교차 검토, debug 설치본 런타임 검증 P1–P6, 정적 분석 포함) | 2026-11-27 | 2026-11-27 | PR #8792 검토 결과(확인된 결함 없음)와 기존 결함(PE-1~PE-4) 및 비차단 의견을 기록 |
| [tc-5216-review.md](tc-5216-review.md) | `CUBRID/cubrid-testcases-private-ex#5216` TC 리뷰 보고서 (`676db2f3fc` 기준; cbrd_28140·cbrd_28140_execv·cbrd_28313 신규 shell TC와 CBRD-24741 TC 3종 수정 검토, 엔진 #8792 `fa5c597ba2` gha-ci 결과, 제안 GitHub 리뷰 APPROVE) | 2026-12-02 | 2026-12-02 | TC PR이 placeholder가 아닌 실제 TC인지, 수정 전/후를 구분하는지, suite 규칙과 정리를 지키는지 확인하고 비차단 의견 2건을 기록 |
