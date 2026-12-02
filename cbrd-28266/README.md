# CBRD-28266

The server now checks a client's request to change system parameters (`NET_SERVER_PRM_SET_PARAMETERS`) before it applies the request. The checks cover changeability, scope, value limits, value shape and DBA-group membership.

Last modified: 2026-12-02, Asia/Seoul.

- Engine PR: [CUBRID/cubrid#8832](https://github.com/CUBRID/cubrid/pull/8832) (author `hornetmj`)
- TC PRs: [CUBRID/cubrid-testcases#4568](https://github.com/CUBRID/cubrid-testcases/pull/4568) and [CUBRID/cubrid-testcases-private-ex#5270](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/5270) (`tc/pr-8832`)
- JIRA: [CBRD-28266](https://jira.cubrid.org/browse/CBRD-28266)

| File | What it contains | Created | Last modified | Why it was created |
| --- | --- | --- | --- | --- |
| [code-review-pr8832-39b0e01/report.md](code-review-pr8832-39b0e01/report.md) | Code review of #8832 at `39b0e012260c` vs `743afa76c3e9`: `no-confirmed-findings` verdict, non-blocking P3 `max_request_*` refusal (F1), safety facts, and head-vs-base replay excerpts | 2026-12-02 | 2026-12-02 | Record the evidence behind the posted PR review |
| [code-review-pr8832-39b0e01/coverage.md](code-review-pr8832-39b0e01/coverage.md) | Per-path and per-invariant coverage, with the shared-challenge results | 2026-12-02 | 2026-12-02 | Show what each reviewer checked |
| [code-review-pr8832-39b0e01/manifest.md](code-review-pr8832-39b0e01/manifest.md) | Pinned SHAs, bounded budget mode, reviewer seats, and shared challenges | 2026-12-02 | 2026-12-02 | Make the review reproducible |
| [code-review-pr8832-39b0e01/tc-reviews.md](code-review-pr8832-39b0e01/tc-reviews.md) | Reviews of TC PRs #4568 (new SQL case) and #5270 (revised `cbrd_24407` answer), replayed at the engine head | 2026-12-02 | 2026-12-02 | Record the evidence behind the posted TC approvals |
