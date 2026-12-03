# CBRD-28576

In the MULTI_CONN client library (`libcubridcs_mc`), the deferred free lists of a server-down abort (`ws_Defer_free`, `ws_Deferred_instances`, `ws_Deferred_classes`, added by CBRD-27547) were process-wide, while the rest of the workspace is per thread. When several sub-clients aborted and called `db_shutdown_sub` together after a server kill, they pushed, popped, and freed each other's objects. The client then crashed in `obj_free_memory` with a double free or a segfault. The fix makes the three variables `CUB_THREAD_LOCAL`.

- Engine PR: [CUBRID/cubrid#8897](https://github.com/CUBRID/cubrid/pull/8897) (author hornetmj), head `9e4c34d1cc`, base `develop` (merge base `09a34bf50c`)
- TC PRs: [cubrid-testcases-private-ex#5366](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/5366) (new shell TC `shell/_06_issues/_26_2h/cbrd_28576`), [cubrid-testcases#4651](https://github.com/CUBRID/cubrid-testcases/pull/4651) (no changes)
- Related: CBRD-27547 (#8229, introduced the deferred free); parallel applylogdb [CUBRID/cubrid#8052](https://github.com/CUBRID/cubrid/pull/8052) (where the crash was first seen; OPEN as of 2026-12-03, head `ba46f59afb6b`, not yet merged into develop). Once it merges, its applylogdb loads `libcubridcs_mc` and picks up this fix.

Last modified: 2026-12-03 (Asia/Seoul).

| File | What it contains | Created | Last modified | Why it was created |
| --- | --- | --- | --- | --- |
| [code-review-pr8897-9e4c34d/report.md](code-review-pr8897-9e4c34d/report.md) | Code review of engine PR #8897 at `9e4c34d1cc`: no confirmed findings; per-thread safety facts (push, drain, allocator pairing), base vs head TC replay, independent second-model check; HA recheck when #8052 merges (corrected the same day) | 2026-12-03 | 2026-12-03 | Review requested for PR #8897 |
| [code-review-pr8897-9e4c34d/coverage.md](code-review-pr8897-9e4c34d/coverage.md) | Coverage per changed path and invariant, the shared challenge question, limits | 2026-12-03 | 2026-12-03 | Review coverage record |
| [code-review-pr8897-9e4c34d/manifest.md](code-review-pr8897-9e4c34d/manifest.md) | Pinned revisions, budget mode, agents, and verification resources of the review | 2026-12-03 | 2026-12-03 | Review run record |
| [code-review-tc-pr5366-604cd96/report.md](code-review-tc-pr5366-604cd96/report.md) | TC review of #5366 at `604cd9609a`: rulebook check, bug-path analysis, contained testkit runs (base NOK 2 of 2, head OK 2 of 2) | 2026-12-03 | 2026-12-03 | Review requested for the paired TC PR |
