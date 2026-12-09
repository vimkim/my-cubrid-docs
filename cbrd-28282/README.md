# CBRD-28282

[CBRD-28282](http://jira.cubrid.org/browse/CBRD-28282): an index range scan returns the key after an inclusive upper bound that equals the lower fence key of a compressed leaf.

Related PRs: [CUBRID/cubrid#8918](https://github.com/CUBRID/cubrid/pull/8918) (engine, author `hornetmj`) and [CUBRID/cubrid-testcases#4686](https://github.com/CUBRID/cubrid-testcases/pull/4686) (TC).

| File | What it contains | Created | Last modified | Why it was created |
| --- | --- | --- | --- | --- |
| [code-review-pr8918-f24563e/report.md](code-review-pr8918-f24563e/report.md) | Code review of #8918 at head `f24563e` and TC #4686 at head `eedf224`: no confirmed findings; TC passes at head and fails at base; 0 / 807 differential mismatches at head | 2026-12-09 | 2026-12-09 | Review requested from vimkim |
| [code-review-pr8918-f24563e/coverage.md](code-review-pr8918-f24563e/coverage.md) | Per-path and per-invariant coverage of that review | 2026-12-09 | 2026-12-09 | Show what each reviewer checked and with which evidence |
