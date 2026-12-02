# CBRD-28012

Non-MVCC heap UPDATE/DELETE recorded its OOS reclaim intent while it held heap data pages and waited for the heap header latch. The fix records the heap file and resolves the OOS file at commit.

| File | What it contains | Created | Last modified | Why it was created |
| --- | --- | --- | --- | --- |
| [pr-body.md](pr-body.md) | PR description for the CUBRID/cubrid draft PR | 2026-11-30 | 2026-11-30 | Body uploaded to the PR |
| [pr-context.md](pr-context.md) | Source commit, target, authorization, static check, verification evidence and publication results (PR #8841) | 2026-11-30 | 2026-11-30 | Resume and audit metadata for the PR body |
| [code-review.md](code-review.md) | Self-review (cubrid-code-review) of PR #8841 at head 959cd7b7ab: verdict no-confirmed-findings, 5 non-blocking suggestions, 74/74 OOS ctest, latch-cycle probe | 2026-11-30 | 2026-11-30 | cubrid-pr-flow self-review gate, attempt 1 |
| [code-review-coverage.md](code-review-coverage.md) | Coverage table for that review: owners, invariants, evidence levels and results per changed path | 2026-11-30 | 2026-11-30 | Substantiates the review's coverage claims |
| [code-review-attempt2.md](code-review-attempt2.md) | Second self-review of PR #8841 at head 847d89978c: incremental check of the follow-up commit, verdict no-confirmed-findings, 74/74 OOS ctest, new latch-cycle test validated | 2026-11-30 | 2026-11-30 | cubrid-pr-flow self-review gate, attempt 2 |
| [code-review-minor-verification.md](code-review-minor-verification.md) | Option-A cleanup verification of PR #8841 at head ce4266f58f: IN-1 fixed, no regression, verdict no-confirmed-findings | 2026-11-30 | 2026-11-30 | cubrid-pr-flow minor-verification round |
| [code-review-attempt3.md](code-review-attempt3.md) | Third self-review of PR #8841 at head 1544b4f40c after the rebase onto develop 26c69b7c69: range-diff, interaction with CBRD-28377/28379/28062/28404, 78/78 OOS ctest, verdict no-confirmed-findings | 2026-12-01 | 2026-12-01 | cubrid-pr-flow self-review gate, attempt 3 |
| [pr-body-unit-test-build.md](pr-body-unit-test-build.md) | PR description for the follow-up that passes the new bestspace argument in the OOS vacuum unit tests | 2026-12-02 | 2026-12-02 | Develop unit tests stopped building after #8251 and #8841 merged |
| [pr-context-unit-test-build.md](pr-context-unit-test-build.md) | Source commit 59128a630c, cause, verification and proposed operations for that follow-up PR | 2026-12-02 | 2026-12-02 | Resume and audit metadata for the follow-up PR body |
| [pr8895-review.md](pr8895-review.md) | Self-review (cubrid-code-review) of follow-up PR #8895 at head 59128a630c: verdict no-confirmed-findings, 82/82 OOS ctest | 2026-12-02 | 2026-12-02 | cubrid-pr-flow self-review gate, attempt 1 |
| [ci-analysis-pr8895.md](ci-analysis-pr8895.md) | Warning-mode CI analysis of PR #8895 at 59128a630c (run 46882227666): test_sql unvalidated (shard 01 count mismatch; raw OOS FK crash), 2 shell failures (cbrd_27139 gdb symbol, cbrd_28270 S2 precondition), baseline unavailable. Second snapshot adds the `pgbuf_fix_debug` NEW_PAGE assertion behind the OOS FK crash and the no-rerun decision | 2026-12-03 | 2026-12-03 | cubrid-ci-watch request 174 CI failure analysis; Herdr re-analysis |
