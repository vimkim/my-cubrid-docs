# CBRD-28259: server-side loaddb loads partitions with batch inserts

Restores the batch multi-row insert for `loaddb -C` into a partition, lost when the OOS
per-row pruning path (CBRD-27089) met the root-load rejection of CBRD-27441. PR: [CUBRID/cubrid#8839](https://github.com/CUBRID/cubrid/pull/8839) (draft).

| File | What it contains | Created | Last modified | Why it was created |
| --- | --- | --- | --- | --- |
| [pr-body.md](pr-body.md) | PR description (Korean) with release performance results | 2026-11-30 | 2026-11-30 | Draft PR body for review and upload |
| [pr-context.md](pr-context.md) | PR draft context and publication record | 2026-11-30 | 2026-11-30 | Resume and audit PR publication |
| [code-review-pr8839-1200a78/report.md](code-review-pr8839-1200a78/report.md) | Code review of PR #8839 at head 1200a78d99: verdict `changes-required`, F1 (P2) unique statistics inflated on `-670`-filtered partition loads, reproduced on head vs base | 2026-11-30 | 2026-11-30 | cubrid-pr-flow self-review gate, attempt 1 |
| [code-review-pr8839-1200a78/coverage.md](code-review-pr8839-1200a78/coverage.md) | Coverage table per hunk and invariant | 2026-11-30 | 2026-11-30 | Review coverage record |
| [code-review-pr8839-1200a78/manifest.md](code-review-pr8839-1200a78/manifest.md) | Pinned SHAs, budget, agents | 2026-11-30 | 2026-11-30 | Review identity record |
| [code-review-pr8839-1200a78/reviewers/locator-storage.md](code-review-pr8839-1200a78/reviewers/locator-storage.md) | Systems, storage and recovery reviewer report | 2026-11-30 | 2026-11-30 | Reviewer evidence |
| [code-review-pr8839-1200a78/reviewers/concurrency-ha.md](code-review-pr8839-1200a78/reviewers/concurrency-ha.md) | Concurrency and HA reviewer report | 2026-11-30 | 2026-11-30 | Reviewer evidence |
| [code-review-pr8839-ca127dd-a2/report.md](code-review-pr8839-ca127dd-a2/report.md) | Code review of PR #8839 at head ca127dd6ed: verdict `no-confirmed-findings`; F1 fixed (unique statistics exact after `-670`-filtered loads, including partial rows, rollback and crash restart) | 2026-11-30 | 2026-11-30 | cubrid-pr-flow self-review gate, attempt 2 |
| [code-review-pr8839-ca127dd-a2/coverage.md](code-review-pr8839-ca127dd-a2/coverage.md) | Coverage table for the attempt-2 delta | 2026-11-30 | 2026-11-30 | Review coverage record |
| [code-review-pr8839-ca127dd-a2/manifest.md](code-review-pr8839-ca127dd-a2/manifest.md) | Pinned SHAs, budget, agents (attempt 2) | 2026-11-30 | 2026-11-30 | Review identity record |
| [code-review-pr8839-ca127dd-a2/reviewers/locator-storage.md](code-review-pr8839-ca127dd-a2/reviewers/locator-storage.md) | Systems, storage and recovery reviewer report (attempt 2) | 2026-11-30 | 2026-11-30 | Reviewer evidence |
| [code-review-pr8839-ca127dd-a2/reviewers/concurrency-ha.md](code-review-pr8839-ca127dd-a2/reviewers/concurrency-ha.md) | Concurrency and HA reviewer report (attempt 2) | 2026-11-30 | 2026-11-30 | Reviewer evidence |
| [code-review-pr8839-3480a79-minor/report.md](code-review-pr8839-3480a79-minor/report.md) | Minor-verification review of PR #8839 at head 3480a79914: cleanup verified (`-886` filter, BU-lock comment); verdict `changes-required` for F2 (P2), a filtered non-unique insert error drops a whole partition batch silently, reproduced on head vs base | 2026-12-01 | 2026-12-01 | cubrid-pr-flow minor-verification round |
| [code-review-pr8839-3480a79-minor/coverage.md](code-review-pr8839-3480a79-minor/coverage.md) | Coverage table for the minor-verification delta | 2026-12-01 | 2026-12-01 | Review coverage record |
| [code-review-pr8839-3480a79-minor/manifest.md](code-review-pr8839-3480a79-minor/manifest.md) | Pinned SHAs, budget, agent (minor-verification round) | 2026-12-01 | 2026-12-01 | Review identity record |
| [code-review-pr8839-3480a79-minor/reviewers/loader-locator.md](code-review-pr8839-3480a79-minor/reviewers/loader-locator.md) | Combined loader/locator reviewer report (minor-verification round) | 2026-12-01 | 2026-12-01 | Reviewer evidence |
| [code-review-pr8839-e6692c2-a3/report.md](code-review-pr8839-e6692c2-a3/report.md) | Code review of PR #8839 at head e6692c2d05: verdict `no-confirmed-findings`; F2 fixed (any error control file takes the per-row path), with head-vs-base timing of the routing cost | 2026-12-01 | 2026-12-01 | cubrid-pr-flow self-review gate, attempt 3 |
| [code-review-pr8839-e6692c2-a3/coverage.md](code-review-pr8839-e6692c2-a3/coverage.md) | Coverage table for the attempt-3 delta | 2026-12-01 | 2026-12-01 | Review coverage record |
| [code-review-pr8839-e6692c2-a3/manifest.md](code-review-pr8839-e6692c2-a3/manifest.md) | Pinned SHAs, budget, agents (attempt 3) | 2026-12-01 | 2026-12-01 | Review identity record |
| [code-review-pr8839-e6692c2-a3/reviewers/locator-storage.md](code-review-pr8839-e6692c2-a3/reviewers/locator-storage.md) | Systems, storage and recovery reviewer report (attempt 3) | 2026-12-01 | 2026-12-01 | Reviewer evidence |
| [code-review-pr8839-e6692c2-a3/reviewers/concurrency-ha.md](code-review-pr8839-e6692c2-a3/reviewers/concurrency-ha.md) | Concurrency and HA reviewer report (attempt 3) | 2026-12-01 | 2026-12-01 | Reviewer evidence |
| [code-review-pr8839-e1c96bc-a4/report.md](code-review-pr8839-e1c96bc-a4/report.md) | Code review of PR #8839 at head e1c96bc90f (rebased onto develop 26c69b7c69): verdict `no-confirmed-findings`; PR content identical, develop interaction (OOS trigger threshold) verified, ping-pong check finds no design decision pending | 2026-12-01 | 2026-12-01 | cubrid-pr-flow self-review gate, attempt 4 |
| [code-review-pr8839-e1c96bc-a4/coverage.md](code-review-pr8839-e1c96bc-a4/coverage.md) | Coverage table for the attempt-4 rebase and develop interaction | 2026-12-01 | 2026-12-01 | Review coverage record |
| [code-review-pr8839-e1c96bc-a4/manifest.md](code-review-pr8839-e1c96bc-a4/manifest.md) | Pinned SHAs, rebase check, budget, agent (attempt 4) | 2026-12-01 | 2026-12-01 | Review identity record |
| [code-review-pr8839-e1c96bc-a4/reviewers/develop-interaction.md](code-review-pr8839-e1c96bc-a4/reviewers/develop-interaction.md) | Develop-interaction reviewer report (attempt 4) | 2026-12-01 | 2026-12-01 | Reviewer evidence |
