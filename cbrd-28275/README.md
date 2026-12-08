# CBRD-28275 리뷰 기록

Last modified: 2026-12-08 (Asia/Seoul).

[CBRD-28275](https://jira.cubrid.org/browse/CBRD-28275)는 checkdb가 OOS(out-of-row storage) 참조를 검사하고, 어떤 레코드도 참조하지 않는 OOS 체인을 찾도록 하는 작업이다. 관련 PR은 [CUBRID/cubrid#8866](https://github.com/CUBRID/cubrid/pull/8866)과 TC PR [CUBRID/cubrid-testcases-private-ex#5317](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/5317)이다.

| File | What it contains | Created | Last modified | Why it was created |
| --- | --- | --- | --- | --- |
| [code-review-pr8866.md](code-review-pr8866.md) | PR #8866(head `493b3fe976`) cubrid-code-review 보고서: 확인된 결함 없음, 비차단 P3 3건과 기존 경로 1건(F-1, gdb 재현), 온라인 부하·크래시 복구 검증 | 2026-12-02 | 2026-12-02 | 리뷰 요청된 PR #8866의 리뷰 결과를 PR에 공유하기 위해 |
| [code-review-pr5317.md](code-review-pr5317.md) | TC PR #5317(head `b1f372ddc6`, `cbrd_28275`) cubrid-code-review 보고서: 오판정 결함 없음, P3 6건(T-1 오류 시나리오가 `oos_check_chain ()`에 닿지 않음, T-2 `_40_guava/` 배치, T-3 `WINDOWS_NOT_SUPPORTED`, T-4 중단 경로·셋업 검사, T-5 PR 본문 실행 결과, T-6 사소) | 2026-12-03 | 2026-12-03 | 리뷰 요청된 TC PR #5317의 리뷰 결과를 공유하기 위해 |
| [code-review-pr5317-r2.md](code-review-pr5317-r2.md) | TC PR #5317 2차 리뷰(head `1cd0bec5ad`, 1차 head `b1f372ddc6` 이후 변경분): 확인된 결함 없음, T-1~T-6 모두 반영 확인, release 빌드 실행 4/4 OK와 `oos_check_chain ()` 변이 빌드에서 검사 3·4 NOK 재현, 비차단 N-1~N-4 | 2026-12-08 | 2026-12-08 | 작성자의 재검토 요청에 따라 변경분과 1차 지적 반영 여부를 공유하기 위해 |
