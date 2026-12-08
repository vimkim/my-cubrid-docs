# CBRD-27801

[CBRD-27801](https://jira.cubrid.org/browse/CBRD-27801): 기본 키가 여러 컬럼인 테이블에서 OOS 값이 있는 행을 UPDATE하면 HA slave의 applylogdb가 그 복제 항목에서 멈춘다. Related PRs: [CUBRID/cubrid#9004](https://github.com/CUBRID/cubrid/pull/9004) (author H2SU), TC [CUBRID/cubrid-testcases#4789](https://github.com/CUBRID/cubrid-testcases/pull/4789).

| File | What it contains | Created | Last modified | Why it was created |
| --- | --- | --- | --- | --- |
| [code-review-pr9004-ef65826/report.md](code-review-pr9004-ef65826/report.md) | Code review of PR #9004 at head `ef65826` with TC PR #4789 at `0d7fd88`: no confirmed findings. Runtime log probe: 0 of 37 OOS replication items empty at head, 13 of 27 empty at base. Coordinator replay: 0 of 19 empty. Non-blocking notes N1–N3 and TC suggestions T1–T7 | 2026-12-08 | 2026-12-08 | Reviewer-requested first review (vimkim) |
| [code-review-pr9004-ef65826/coverage.md](code-review-pr9004-ef65826/coverage.md) | Per-path and per-invariant coverage of that review | 2026-12-08 | 2026-12-08 | Show what each reviewer checked and with which evidence |
| [code-review-pr9004-ef65826/manifest.md](code-review-pr9004-ef65826/manifest.md) | Pinned snapshot, budget and reviewer seats | 2026-12-08 | 2026-12-08 | Make the review reproducible |
