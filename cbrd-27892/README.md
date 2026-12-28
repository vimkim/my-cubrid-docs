# CBRD-27892

[CBRD-27892](http://jira.cubrid.org/browse/CBRD-27892): a LOB written through a client object template (a trigger, a view, a partition, ODKU and others) stays in a top-level `ces_*` directory and is deleted at restart. Related PRs: engine [CUBRID/cubrid#8914](https://github.com/CUBRID/cubrid/pull/8914), TC [CUBRID/cubrid-testcases-private-ex#5397](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/5397).

| File | What it contains | Created | Last modified | Why it was created |
| --- | --- | --- | --- | --- |
| [code-review-pr8914-3afbd7d/report.md](code-review-pr8914-3afbd7d/report.md) | Code review of engine #8914 at 3afbd7dbb4 and TC #5397 at bf4c057d2f. Engine: incomplete, with material unverified risk U1 (BEFORE-trigger flush decache use-after-free); TC: no confirmed findings | 2026-12-11 | 2026-12-11 | Requested review (Batch 5 Unit 15) |
| [code-review-pr8914-3afbd7d/coverage.md](code-review-pr8914-3afbd7d/coverage.md) | Coverage table per path and invariant, with shared-challenge results | 2026-12-11 | 2026-12-11 | Review coverage record |
| [code-review-pr8914-3afbd7d/handoff.md](code-review-pr8914-3afbd7d/handoff.md) | Delta-review brief for U1 replay or fix | 2026-12-11 | 2026-12-11 | Let the next review resume from the pinned snapshot |
| [code-review-pr8914-3afbd7d/manifest.md](code-review-pr8914-3afbd7d/manifest.md) | Pinned SHAs, budget, agents, run record (including host-restart interruption) | 2026-12-11 | 2026-12-11 | Review identity record |
| [code-review-pr8914-3afbd7d/reviewers/recovery.md](code-review-pr8914-3afbd7d/reviewers/recovery.md) | Recovery / LOB-lifecycle reviewer report (opus) | 2026-12-11 | 2026-12-11 | Reviewer evidence |
| [code-review-pr8914-3afbd7d/reviewers/concurrency.md](code-review-pr8914-3afbd7d/reviewers/concurrency.md) | Concurrency / MVCC / client-workspace reviewer report (opus) | 2026-12-11 | 2026-12-11 | Reviewer evidence |
| [code-review-pr8914-3afbd7d/reviewers/storage.md](code-review-pr8914-3afbd7d/reviewers/storage.md) | Storage / heap-record / performance reviewer report (sonnet) | 2026-12-11 | 2026-12-11 | Reviewer evidence |
| [code-review-pr8914-3afbd7d/reviewers/systems.md](code-review-pr8914-3afbd7d/reviewers/systems.md) | Systems / C++ / protocol reviewer report (sonnet) | 2026-12-11 | 2026-12-11 | Reviewer evidence |
| [code-review-pr8914-3afbd7d/reviewers/ha.md](code-review-pr8914-3afbd7d/reviewers/ha.md) | HA and schema/DDL reviewer report (sonnet) | 2026-12-11 | 2026-12-11 | Reviewer evidence |
| [code-review-pr8914-3afbd7d/reviewers/tc.md](code-review-pr8914-3afbd7d/reviewers/tc.md) | TC PR #5397 reviewer report (sonnet) | 2026-12-11 | 2026-12-11 | Reviewer evidence |
| [code-review-pr8914-3afbd7d/evidence/](code-review-pr8914-3afbd7d/evidence/) | U1 precondition gdb probe, N1 reproduction on develop, CI status and TC history | 2026-12-11 | 2026-12-11 | Execution evidence cited by the report |
| [code-review-pr8914-f1d8dd7a6c/report.md](code-review-pr8914-f1d8dd7a6c/report.md) | Re-review of engine #8914 at f1d8dd7a6ccd: changes-required due to confirmed P1 cub_server SIGABRT on cross-partition UPDATE with trigger (F1); prior U1 verified fixed | 2026-12-28 | 2026-12-28 | Re-review after author updates |
| [code-review-pr8914-f1d8dd7a6c/coverage.md](code-review-pr8914-f1d8dd7a6c/coverage.md) | Coverage table per path, invariant, shared challenges Q1/Q2, and static-check scope | 2026-12-28 | 2026-12-28 | Re-review coverage record |
| [code-review-pr8914-f1d8dd7a6c/handoff.md](code-review-pr8914-f1d8dd7a6c/handoff.md) | Delta-review brief for F1 fix verification in CS_MODE | 2026-12-28 | 2026-12-28 | Resume delta review after F1 fix |
| [code-review-pr8914-f1d8dd7a6c/manifest.md](code-review-pr8914-f1d8dd7a6c/manifest.md) | Pinned SHAs, policies, bounded budget, and 4 specialist assignments | 2026-12-28 | 2026-12-28 | Re-review identity record |
| [code-review-pr8914-f1d8dd7a6c/reviewers/concurrency.md](code-review-pr8914-f1d8dd7a6c/reviewers/concurrency.md) | Concurrency & Workspace specialist report (Q1, CF-1/F1, CF-2, CF-3) | 2026-12-28 | 2026-12-28 | Reviewer evidence |
| [code-review-pr8914-f1d8dd7a6c/reviewers/recovery.md](code-review-pr8914-f1d8dd7a6c/reviewers/recovery.md) | Recovery & LOB Lifecycle specialist report (Q2, N1/N3/N2, REC-1..3) | 2026-12-28 | 2026-12-28 | Reviewer evidence |
| [code-review-pr8914-f1d8dd7a6c/reviewers/storage.md](code-review-pr8914-f1d8dd7a6c/reviewers/storage.md) | Storage & OOS/Internal-LOB specialist report (0422005b2f, Q2, S1, S2) | 2026-12-28 | 2026-12-28 | Reviewer evidence |
| [code-review-pr8914-f1d8dd7a6c/reviewers/systems.md](code-review-pr8914-f1d8dd7a6c/reviewers/systems.md) | Systems, Protocol & HA/DDL specialist report (Q1, protocol, es_posix, elo, SYS-1/2) | 2026-12-28 | 2026-12-28 | Reviewer evidence |
