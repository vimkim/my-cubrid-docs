# CBRD-28819

Narrow reruns of OOS-deferred interrupted vacuum log blocks to only the deferred heap VFID(s) using an in-memory per-block filter.

Related PRs: [CUBRID/cubrid#9222](https://github.com/CUBRID/cubrid/pull/9222) (engine, Draft).

| File | What it contains | Created | Last modified | Why it was created |
| --- | --- | --- | --- | --- |
| [pr-body.md](pr-body.md) | Body of the engine Draft PR, uploaded as is | 2026-12-14 | 2026-12-14 | Publish the PR description |
| [pr-context.md](pr-context.md) | Authorization, design summary, and verification evidence at `90903b807b` | 2026-12-14 | 2026-12-14 | Audit and resume PR publication |
| [pr-9222-review.md](pr-9222-review.md) | Code review of PR #9222 at `087150b523` (post-`develop` merge and `75078f27eb`): `no-confirmed-findings`, 0 blocking findings, 2 minor notes, `debug_gcc_unit` PR tests pass; links to earlier snapshots | 2026-12-14 | 2026-12-21 | Independent `cubrid-code-review` report for CUBRID/cubrid#9222 |
| [pr-9222-review-coverage.md](pr-9222-review-coverage.md) | Coverage matrix and command log at `087150b523`, plus archived summaries of `a2b8179de8`, `87d7563995`, `bc6b983444`, and `90903b807b` | 2026-12-14 | 2026-12-21 | Coverage and verification ledger for PR #9222 review |
| [pr-9222-c1-probe.patch](pr-9222-c1-probe.patch) | Test patch that reproduces finding `C1` on a release unit-test build; reused to confirm the fix at `a2b8179de8` | 2026-12-16 | 2026-12-17 | Let the fix be checked with the same probe |
| [ci-analysis.md](ci-analysis.md) | Warning CI report for PR #9222 at `a2b8179de8` (gha-ci run 49993849945): merge job conflict with `develop` `1d194dc` in `vacuum.c`, `vacuum.h`, `heap_file.c`, `unit_tests/oos/CMakeLists.txt`; nothing built or tested | 2026-12-17 | 2026-12-17 | `cubrid-ci-analyze` for cubrid-ci-watch request 274 |
| [ci-analysis-087150b523.md](ci-analysis-087150b523.md) | Warning CI report for PR #9222 at `087150b523` (gha-ci run 50745221387): `test_medium` pass; `test_shell` `cbrd_27594` and `test_sql_by_cci` `cbrd_28792` fail on 22-27 unrelated PRs (suspected `develop` #9218 and #8842/#9117); `test_sql` collection failed (CUBRIDQA-1693 JUnit gap, then immutable `collect.log` mismatch); baseline unavailable | 2026-12-21 | 2026-12-21 | `cubrid-ci-analyze` for cubrid-ci-watch request 300 |
