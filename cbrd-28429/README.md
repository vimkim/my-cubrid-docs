# CBRD-28429

Let the page batch's aggregate, projection, and hash `GROUP BY` read a cached scan's page copy (`heap_page_collect_visible ()`).

Last modified: 2026-12-02, Asia/Seoul.

- Engine PR: [CUBRID/cubrid#8868](https://github.com/CUBRID/cubrid/pull/8868) (author `soheejung-cs`)
- TC PR: [CUBRID/cubrid-testcases#4613](https://github.com/CUBRID/cubrid-testcases/pull/4613) (`tc/pr-8868`)
- JIRA: [CBRD-28429](https://jira.cubrid.org/browse/CBRD-28429)

| File | What it contains | Created | Last modified | Why it was created |
| --- | --- | --- | --- | --- |
| [code-review-pr8868-2b54dce/report.md](code-review-pr8868-2b54dce/report.md) | Heap-focused code review of #8868 at `2b54dce630` vs `7249e2e4b4`: `changes-required` verdict (`[QEB-1]` P2), clean heap-layer verification, safety facts, and Base-vs-Head replay evidence | 2026-12-02 | 2026-12-02 | Record the evidence behind the posted PR review |
| [code-review-pr8868-2b54dce/coverage.md](code-review-pr8868-2b54dce/coverage.md) | Per-file and per-invariant coverage table plus independent Shared Challenge A & B results | 2026-12-02 | 2026-12-02 | Show what each reviewer checked |
| [code-review-pr8868-2b54dce/handoff.md](code-review-pr8868-2b54dce/handoff.md) | Follow-up verification brief for `[QEB-1]` fix and pending `gha-ci: test_shell` | 2026-12-02 | 2026-12-02 | Support re-review after the author updates #8868 |
| [code-review-pr8868-2b54dce/manifest.md](code-review-pr8868-2b54dce/manifest.md) | Pinned SHAs, bounded budget mode, reviewer seats, and shared challenges | 2026-12-02 | 2026-12-02 | Make the review reproducible |
| [code-review-pr8868-bcb1536/report.md](code-review-pr8868-bcb1536/report.md) | Delta review & `[QEB-1]` fix re-verification at `bcb153670b` (`74ef49ad0`) vs `fc874e82ad`: `no-confirmed-findings` verdict, live `LIMIT`/`ROWNUM`/`EXISTS` + `SCH_M_LOCK` + `ESTIMATED_TABLE_ROWS` probes, builds, static checks, and SQL testkit results | 2026-12-02 | 2026-12-02 | Document re-verification behind PR #8868 approval |
| [code-review-pr8868-bcb1536/coverage.md](code-review-pr8868-bcb1536/coverage.md) | Delta per-file and invariant coverage table for `fc874e82ad..bcb153670b` | 2026-12-02 | 2026-12-02 | Track delta verification coverage across `74ef49ad0` and `develop` merge |
| [code-review-pr8868-bcb1536/manifest.md](code-review-pr8868-bcb1536/manifest.md) | Pinned delta SHAs (`fc874e82ad..bcb153670b`) and prior review lineage | 2026-12-02 | 2026-12-02 | Make the delta review reproducible |
