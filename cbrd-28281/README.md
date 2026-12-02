# CBRD-28281 조사·PR 기록

Last modified: 2026-11-30 (Asia/Seoul).

[CBRD-28281](https://jira.cubrid.org/browse/CBRD-28281)는 ADR-0011(빈 OOS 페이지를 반환하지 않고 제자리에서 재사용, vacuum fast path 제거)의 채택 여부를 판단하는 이슈다. 관련 PR은 [PR #8493](https://github.com/CUBRID/cubrid/pull/8493)(Draft)이다.

| File | What it contains | Created | Last modified | Why it was created |
| --- | --- | --- | --- | --- |
| [pr-body-8493.md](pr-body-8493.md) | Draft PR #8493의 한국어 본문(목적, 구현 요약, 검증 및 남은 점) | 2026-11-23 | 2026-11-23 | PR #8493을 CBRD-28281 기준으로 갱신해 리뷰·triage에 공유하기 위해 |
| [pr-context-8493.md](pr-context-8493.md) | PR #8493 개정 이력, 기준 커밋, 기존 본문 SHA-256, 발행 절차 기록 | 2026-11-23 | 2026-11-23 | PR #8493 본문 갱신·검토 추적성을 남기기 위해 |
| [adr-0011-technical-verification.md](adr-0011-technical-verification.md) | vacuum drain 지연(`0.34 s → 2.4 s`) 원인 규명, 연속 churn 3종 측정, 빈 OOS 페이지 undo 전수 감사, 재초기화~INSERT 사이 crash 복구 테스트 검증 보고서 | 2026-11-23 | 2026-11-23 | CBRD-28281 채택 판단에 남아 있던 기술적 미검증 항목 2건을 닫기 위해 |
| [code-review-pr8493.md](code-review-pr8493.md) | PR #8493 cubrid-code-review 보고서: 첫 스냅샷 `0d362998e8`(incomplete, U-1)과 delta `5ab9901540`(확인된 결함 없음, U-1 해소, SYS-1·CC-N1·R-1·SYS-2 수정 확인) | 2026-11-30 | 2026-11-30 | cubrid-pr-flow self-review gate의 코드 리뷰 결과를 PR에 공유하기 위해 |
| [ci-analysis-run46863051590.md](ci-analysis-run46863051590.md) | PR #8493 head `d9603f814c` run 46863051590 CI 분석(경고 보고서): `cbrd_28455.sql`은 엔진 head에 develop 수정 `9a1f70b2ab`가 없어 실패, `cbrd_27139.sh`는 develop 전체 실패, `/run rerun` 불가 | 2026-12-03 | 2026-12-03 | Commander 지시로 run 46863051590 실패 원인과 rerun 가능 여부를 판단하기 위해 |
