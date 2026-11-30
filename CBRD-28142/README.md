# CBRD-28142

Backups taken while vacuum is disabled (`vacuum_disable=yes`) must keep every log archive that vacuum will read once re-enabled.

Related PRs: [CUBRID/cubrid#8721](https://github.com/CUBRID/cubrid/pull/8721) (engine, author `hornetmj`); TC PR [cubrid-testcases-private-ex#5126](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/5126) (private).

| File | What it contains | Created | Last modified | Why it was created |
| --- | --- | --- | --- | --- |
| [pr8721-review.md](pr8721-review.md) | Code review of PR #8721 at head `5d6b8cc8fb`: no confirmed findings, safety facts with head/base TC runs and archive-gap probes, non-blocking suggestions for the engine and TC | 2026-11-26 | 2026-11-26 | Review PR #8721 and its TC PR and decide approval |
| [tc5126-review.md](tc5126-review.md) | Review of TC PR #5126 at head `d81e28b0b9`: no confirmed findings; the new `-C` setup fails on the fix-free base in debug and release and passes 8/8 on the engine PR head; non-blocking header, oracle and description comments | 2026-11-30 | 2026-11-30 | Review TC PR #5126 after its `-C` rework and decide approval |
