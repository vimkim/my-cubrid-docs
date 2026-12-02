# CBRD-27630

Make `pgbuf_simple_fix` lookup-only so a failed fix cannot remove another thread's page lock. Related PR: [CUBRID/cubrid#8804](https://github.com/CUBRID/cubrid/pull/8804) (author hornetmj).

| File | What it contains | Created | Last modified | Why it was created |
| --- | --- | --- | --- | --- |
| [code-review-pr8804-75fbefe/report.md](code-review-pr8804-75fbefe/report.md) | Review of #8804 at `75fbefec84`: no confirmed findings, callers and page-lock/mutex safety facts, two comment-wording nits | 2026-12-02 | 2026-12-02 | Assigned PR review (cubrid-code-review) |
