# CBRD-28819

Narrow reruns of OOS-deferred interrupted vacuum log blocks to only the deferred heap VFID(s) using an in-memory per-block filter.

Related PRs: [CUBRID/cubrid#9222](https://github.com/CUBRID/cubrid/pull/9222) (engine, Draft).

| File | What it contains | Created | Last modified | Why it was created |
| --- | --- | --- | --- | --- |
| [pr-body.md](pr-body.md) | Body of the engine Draft PR, uploaded as is | 2026-12-14 | 2026-12-14 | Publish the PR description |
| [pr-context.md](pr-context.md) | Authorization, design summary, and verification evidence at `90903b807b` | 2026-12-14 | 2026-12-14 | Audit and resume PR publication |
| [pr-9222-review.md](pr-9222-review.md) | Code review of PR #9222 at `87d7563995`: no blocking defect, two `P3` findings (`C1`, `T1`); links to the `bc6b983444` and `90903b807b` snapshots | 2026-12-14 | 2026-12-16 | Independent `cubrid-code-review` report for CUBRID/cubrid#9222 |
| [pr-9222-review-coverage.md](pr-9222-review-coverage.md) | Coverage matrix and command log at `87d7563995`, `bc6b983444` and `90903b807b` | 2026-12-14 | 2026-12-16 | Coverage and verification ledger for PR #9222 review |
| [pr-9222-c1-probe.patch](pr-9222-c1-probe.patch) | Test patch that reproduces finding `C1` on a release unit-test build | 2026-12-16 | 2026-12-16 | Let the fix be checked with the same probe |
| [ci-analysis.md](ci-analysis.md) | Warning CI report for PR #9222 at `a2b8179de8` (gha-ci run 49993849945): merge job conflict with `develop` `1d194dc` in `vacuum.c`, `vacuum.h`, `heap_file.c`, `unit_tests/oos/CMakeLists.txt`; nothing built or tested | 2026-12-17 | 2026-12-17 | `cubrid-ci-analyze` for cubrid-ci-watch request 274 |
