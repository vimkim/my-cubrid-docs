# CBRD-27266

- JIRA: [CBRD-27266](https://jira.cubrid.org/browse/CBRD-27266)
- Engine PR: [CUBRID/cubrid#9655](https://github.com/CUBRID/cubrid/pull/9655) (Draft)
- TC PR: [CUBRID/cubrid-testcases-private-ex#6394](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/6394) (`tc/pr-9655`)
- Scope: 페이지 버퍼(`page_buffer.c`, `double_write_buffer.cpp`, `show_meta.c`)의 논리 플러시·물리 디스크 I/O·교체 후보 통계 의미 정리 및 단위/shell TC 추가

| File | What it contains | Created | Last modified | Why it was created |
| --- | --- | --- | --- | --- |
| [pr-body.md](pr-body.md) | `CUBRID/cubrid` 엔진 PR 본문 | 2026-12-30 | 2026-12-30 | 엔진 Draft PR 본문 관리 및 검증 |
| [pr-context.md](pr-context.md) | PR·TC PR·JIRA·CI/리뷰 게이트 실행 이력 컨텍스트 | 2026-12-30 | 2026-12-30 | PR 생성·리베이스·후속 작업 실행 상태 기록 |
| [code-review.md](code-review.md) | PR #9655 코드 리뷰 보고서 (head `3ccc813130`, 엔진 결함 없음, TC 규칙 위반 3건) | 2026-12-30 | 2026-12-30 | 리뷰 판정 근거와 TC 수정 항목 기록 |
| [code-review-2.md](code-review-2.md) | PR #9655 2차 코드 리뷰 보고서 (엔진 head `3ccc813130`, TC head `17ce291223`, 차단 2건: T-4, T-5) | 2026-12-30 | 2026-12-30 | TC 수정본 재검토 결과와 남은 수정 항목 기록 |
| [code-review-3.md](code-review-3.md) | PR #9655 3차 코드 리뷰 보고서 (엔진 head `3ccc813130`, TC head `bc366bd012`, 차단 1건: T-6) | 2026-12-30 | 2026-12-30 | TC 2차 수정본 재검토 결과와 남은 수정 항목 기록 |
| [code-review-4.md](code-review-4.md) | PR #9655 4차 코드 리뷰 보고서 (엔진 head `3ccc813130`, TC head `7773693855`, 확인된 결함 없음) | 2026-12-30 | 2026-12-30 | TC 3차 수정본 재검토 결과와 병합 시 확인할 조건 기록 |
| [ci-analysis.md](ci-analysis.md) | PR #9655 CI 분석 (head `3ccc813130`, run 52722932420, 실패 1건 `cbrd_28971.sh` 는 CBRD-29318) | 2026-12-30 | 2026-12-30 | CI 실패가 PR과 무관하다는 근거와 rerun 판단 기록 |
