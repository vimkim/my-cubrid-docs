# CBRD-28022

Vacuum releases the heap home and forward pages of an OOS row before the OOS reclaim postpone runs, so concurrent INSERTs do not wait on the reclaim.

Related PRs: engine Draft PR to `CUBRID/cubrid:develop` from `vimkim/cubrid:CBRD-28022` (number recorded in [pr-context.md](pr-context.md) after creation).

| File | What it contains | Created | Last modified | Why it was created |
| --- | --- | --- | --- | --- |
| [pr-body.md](pr-body.md) | Body of the engine Draft PR, uploaded as is | 2026-12-04 | 2026-12-04 | Publish the PR description |
| [pr-context.md](pr-context.md) | Authorization, design summary, verification evidence, execution record; links the TLA+ model patch | 2026-12-04 | 2026-12-04 | Resume and audit the PR publication |
