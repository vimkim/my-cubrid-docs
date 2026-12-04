# CBRD-28022

Vacuum releases the heap home and forward pages of an OOS row before the OOS reclaim postpone runs, so concurrent INSERTs do not wait on the reclaim.

Related PRs: [CUBRID/cubrid#8964](https://github.com/CUBRID/cubrid/pull/8964) (engine, Draft), [CUBRID/cubrid-testcases#4742](https://github.com/CUBRID/cubrid-testcases/pull/4742) (TC, no change).

| File | What it contains | Created | Last modified | Why it was created |
| --- | --- | --- | --- | --- |
| [pr-body.md](pr-body.md) | Body of the engine Draft PR, uploaded as is | 2026-12-04 | 2026-12-04 | Publish the PR description |
| [pr-context.md](pr-context.md) | Authorization, design summary, verification evidence, execution record; links the TLA+ model patch | 2026-12-04 | 2026-12-04 | Resume and audit the PR publication |
