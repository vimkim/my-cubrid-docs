# CBRD-28278

PR #7990 최종 리뷰 후속 OOS 성능 개선([CBRD-28278](https://jira.cubrid.org/browse/CBRD-28278)) 관련 분석 및 PR 자료. 관련 PR: [CUBRID/cubrid#9040](https://github.com/CUBRID/cubrid/pull/9040).

| File | What it contains | Created | Last modified | Why it was created |
| --- | --- | --- | --- | --- |
| [perf-report.md](perf-report.md) | 전항목(#1~#8) 구현 내역, 설계 보류 사유(#3A ADR-0008, #7 `CBRD-28274`), Release A/B 벤치마크 및 검증 결과 | 2026-12-08 | 2026-12-08 | 변경 전후 성능과 보류 항목의 정량 근거 기록 |
| [pr-body.md](pr-body.md) | Draft PR 본문 | 2026-12-08 | 2026-12-08 | PR #9040 본문 준비 |
| [pr-context.md](pr-context.md) | PR 메타데이터 및 커밋/링크 기록 | 2026-12-08 | 2026-12-08 | PR 진행 기록 |
| [code-review-pr9040-00bdddb/report.md](code-review-pr9040-00bdddb/report.md) | Code review of PR #9040 at head `00bdddb`: no blocking defect (P0-P2 0); 1 confirmed P3 (F1: deferred OOS header-hint flush `er_clear`s the error a failing `oos_delete` returns, replayed) and minor items M1-M8; ctest 82/82 pass | 2026-12-08 | 2026-12-08 | Self-review gate of cubrid-pr-flow, attempt 1 |
| [code-review-pr9040-00bdddb/coverage.md](code-review-pr9040-00bdddb/coverage.md) | Per-path and per-invariant coverage of that review | 2026-12-08 | 2026-12-08 | Show what each reviewer checked and with which evidence |
| [code-review-pr9040-ea5ffbd/report.md](code-review-pr9040-ea5ffbd/report.md) | Delta code review of PR #9040 at head `ea5ffbd` (after `00bdddb`): no confirmed defect (P0-P3 0); F1 fixed and verified before/after with the new regression test; M1-M7 resolved or partly resolved; minor items N1-N5; ctest 82/82 pass | 2026-12-08 | 2026-12-08 | Self-review gate of cubrid-pr-flow, attempt 2 |
| [code-review-pr9040-ea5ffbd/coverage.md](code-review-pr9040-ea5ffbd/coverage.md) | Per-path and per-invariant coverage of the attempt-2 delta review | 2026-12-08 | 2026-12-08 | Show what each reviewer checked and with which evidence |
