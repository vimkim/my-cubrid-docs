# CBRD-28275 리뷰 기록

Last modified: 2026-12-02 (Asia/Seoul).

[CBRD-28275](https://jira.cubrid.org/browse/CBRD-28275)는 checkdb가 OOS(out-of-row storage) 참조를 검사하고, 어떤 레코드도 참조하지 않는 OOS 체인을 찾도록 하는 작업이다. 관련 PR은 [CUBRID/cubrid#8866](https://github.com/CUBRID/cubrid/pull/8866)이다.

| File | What it contains | Created | Last modified | Why it was created |
| --- | --- | --- | --- | --- |
| [code-review-pr8866.md](code-review-pr8866.md) | PR #8866(head `493b3fe976`) cubrid-code-review 보고서: 확인된 결함 없음, 비차단 P3 3건과 기존 경로 1건(F-1, gdb 재현), 온라인 부하·크래시 복구 검증 | 2026-12-02 | 2026-12-02 | 리뷰 요청된 PR #8866의 리뷰 결과를 PR에 공유하기 위해 |
