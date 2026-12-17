# CBRD-28387

Clear the bytes of an XASL stream that serialization does not write, so the expression streams the catalog stores (partition expression, function index, filtered index) hold no leftover client memory in a release build.

Related PRs: [CUBRID/cubrid#9236](https://github.com/CUBRID/cubrid/pull/9236) (engine), [CUBRID/cubrid-testcases-private-ex#5829](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/5829) (shell TC).

| File | What it contains | Created | Last modified | Why it was created |
| --- | --- | --- | --- | --- |
| [code-review-pr9236.md](code-review-pr9236.md) | Code review of PR #9236 at `61758f91f4` and TC PR #5829 at `5ab65d4590`: verdict, answers to the review questions, TC runs, prepare-cost measurement, CI attribution | 2026-12-17 | 2026-12-17 | Review the engine and TC PRs |
| [code-review-pr9236-coverage.md](code-review-pr9236-coverage.md) | Per-path coverage table of the review | 2026-12-17 | 2026-12-17 | Back the review's coverage claims |
