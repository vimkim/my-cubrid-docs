# CBRD-26086

Remove temporary volumes by scanning their directory at server start and stop.

Related PRs: [CUBRID/cubrid#8539](https://github.com/CUBRID/cubrid/pull/8539) (engine, author `hornetmj`), [CUBRID/cubrid-testcases-private-ex#4913](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/4913) (shell TC, branch `tc/pr-8539`, TC author `hornetmj`).

| File | What it contains | Created | Last modified | Why it was created |
| --- | --- | --- | --- | --- |
| [pr8539-review.md](pr8539-review.md) | Code review of PR #8539 at head `101106d2ee`: confirmed P3 defect `F1`, safety facts, verification results, and unverified risks | 2026-11-24 | 2026-11-24 | Review PR #8539 temp-volume directory cleanup and record changes-required evidence |
| [pr8539-coverage.md](pr8539-coverage.md) | Path, invariant, and shared-challenge coverage matrix for PR #8539 at `101106d2ee` | 2026-11-24 | 2026-11-24 | Track reviewer ownership and invariant verification for PR #8539 |
| [pr8539-handoff.md](pr8539-handoff.md) | Follow-up delta review scope and reproduction commands for PR #8539 after `F1` fixes | 2026-11-24 | 2026-11-24 | Hand off delta verification of `F1` and `SS-2` for the next PR head |
| [tc-4913-review.md](tc-4913-review.md) | Review of shell TC PR CUBRID/cubrid-testcases-private-ex#4913 (`cbrd_26086.sh`) at head `0785e219c1`: gap scenario, kept `_t{N}` files, crash handling, cleanup; no confirmed findings, 3 non-blocking remarks, proposed `APPROVE` | 2026-12-02 | 2026-12-02 | Check that the TC for engine PR #8539 fails before the fix, passes after it, and still matches the engine head `b0863030f7` |
| [pr8539-rereview-dd7866c7.md](pr8539-rereview-dd7866c7.md) | Re-review of PR #8539 at head `dd7866c743`: verifies `@InChiJun` fileio move, `F1`/`SS-2` fixes, link unlinking, `ENOLCK` fallthrough, shutdown-range restriction; `no-confirmed-findings`, `APPROVE` | 2026-12-28 | 2026-12-28 | Re-review PR #8539 after `97a83094f0`, `3c58bf72a0`, and `93f181bf48` updates |
| [pr8539-coverage-dd7866c7.md](pr8539-coverage-dd7866c7.md) | Path, invariant, and shared-challenge coverage matrix for PR #8539 re-review at `dd7866c743` | 2026-12-28 | 2026-12-28 | Track reviewer ownership and invariant verification for PR #8539 re-review |
| [tc-4913-rereview-31b7ff5a.md](tc-4913-rereview-31b7ff5a.md) | Re-review of shell TC PR #4913 (`cbrd_26086.sh`) at head `31b7ff5a2c`: verifies `N-1`/`N-2` fixes, Case 4 `_t32766` setup check, Case 5 `deletedb` gap cleanup, `_40_guava` move, and `gha-ci` `PASS`; `no-confirmed-findings`, `APPROVE` | 2026-12-29 | 2026-12-29 | Re-review TC PR #4913 after updates since `0785e219c1` |
| [tc-4913-coverage-31b7ff5a.md](tc-4913-coverage-31b7ff5a.md) | Delta, invariant, rulebook, and testcase-change coverage matrix for TC PR #4913 at `31b7ff5a2c` | 2026-12-29 | 2026-12-29 | Track delta and invariant verification for TC PR #4913 re-review |
