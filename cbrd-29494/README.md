# CBRD-29494

- JIRA: [CBRD-29494](https://jira.cubrid.org/browse/CBRD-29494) (`[TC][flaky] cbrd_26923_forms.sh: 서버 종료 중 DWB 블록을 기다리던 cub_server가 thread_prepare_suspension assert로 core를 남긴다`)
- Draft PR: [CUBRID/cubrid#9651](https://github.com/CUBRID/cubrid/pull/9651)

## Documents

| File | What it contains | Created | Last modified | Why it was created |
| --- | --- | --- | --- | --- |
| [pr-body.md](pr-body.md) | `CUBRID/cubrid` Draft PR `#9651` 본문 | 2026-12-30 | 2026-12-30 | PR 설명 게시 |
| [pr-context.md](pr-context.md) | PR 타겟·소스 커밋(`1da5ff608f`) 및 검증·게시 기록 | 2026-12-30 | 2026-12-30 | PR 게시 이력 확인 |
| [code-review.md](code-review.md) | PR `#9651` 코드 리뷰 보고서 (전체 검토 `1da5ff608f`, 추가 커밋 확인 `f1a1efd51a`, CI 코어 분석과 서버 종료 재현 결과 포함) | 2026-12-30 | 2026-12-30 | 리뷰 결과와 실행 증거 기록 |
| [ci-analysis.md](ci-analysis.md) | PR `#9651` CI 분석 (`f1a1efd51a`, run 52721800045): `test_shell` 실패 2건은 PR과 무관한 알려진 flaky | 2026-12-30 | 2026-12-30 | 실패 원인과 rerun 판단 기록 |
