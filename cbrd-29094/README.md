# CBRD-29094

[CBRD-29094](https://jira.cubrid.org/browse/CBRD-29094): the first storage Sub-task of the C++ exception Epic [CBRD-29093](https://jira.cubrid.org/browse/CBRD-29093). It adds the allocation-error helpers (`src/base/alloc_error.hpp`) and keeps allocation failures in the file tracker walk, backup read tasks, and restoredb from escaping as C++ exceptions.

| File | What it contains | Created | Last modified | Why it was created |
| --- | --- | --- | --- | --- |
| [pr-body.md](pr-body.md) | PR body of [CUBRID/cubrid#9305](https://github.com/CUBRID/cubrid/pull/9305) (prepared at `314b906265`, published head `bace2190b6`) | 2026-12-17 | 2026-12-17 | cubrid-pr-create draft for review |
| [pr-context.md](pr-context.md) | Source, target, proposed operations, verification and static-check dispositions | 2026-12-17 | 2026-12-17 | Resume metadata for the PR draft |
| [fi-runtime-check.sh](fi-runtime-check.sh) | Runtime fault-injection check on a scratch DB: FI 200005 (file tracker insert) with cleanfiledb -c, FI 100103 (backup read task) with backupdb -t 3, then backup/restore without FI. Needs a debug install; recreates the DB | 2026-12-17 | 2026-12-17 | Let reviewers and later Sub-tasks rerun the PR's runtime verification |
| [code-review.md](code-review.md) | Self-review of [CUBRID/cubrid#9305](https://github.com/CUBRID/cubrid/pull/9305) at head `bace2190b6` (attempt 1): verdict no-confirmed-findings, 0 blocking, 7 minor items | 2026-12-17 | 2026-12-17 | cubrid-code-review report for the cubrid-pr-flow review gate |
| [code-review-coverage.md](code-review-coverage.md) | Per-path reviewer, invariant, evidence and result table for that review | 2026-12-17 | 2026-12-17 | Coverage record required by cubrid-code-review |
| [pr-body-r2.md](pr-body-r2.md) | PR #9305 body revision 2: corrects the LOG_CS sentence, adds the cleanfiledb list-error fix (`dbb0e0042f`) and the follow-up issues CBRD-29116 and CBRD-29131 | 2026-12-17 | 2026-12-17 | Answer the PR self-review (M2, M6) and the Greptile thread |
| [code-review-attempt2.md](code-review-attempt2.md) | Self-review of [CUBRID/cubrid#9305](https://github.com/CUBRID/cubrid/pull/9305) attempt 2 at head `dbb0e0042f` (delta from `bace2190b6`): no-confirmed-findings, 0 blocking; notes the develop merge conflict | 2026-12-17 | 2026-12-17 | cubrid-code-review report for the cubrid-pr-flow review gate, round 2 |
| [code-review-coverage-attempt2.md](code-review-coverage-attempt2.md) | Coverage table for the attempt-2 review | 2026-12-17 | 2026-12-17 | Coverage record required by cubrid-code-review |
| [ci-analysis.md](ci-analysis.md) | Warning CI analysis of [CUBRID/cubrid#9305](https://github.com/CUBRID/cubrid/pull/9305) at head `dbb0e0042f`, gha-ci run 50002424560 (cubrid-ci-watch request 278): the `merge` job conflicts with `develop` `a121b47` in `unit_tests/AGENTS.md`, so nothing was built or tested | 2026-12-17 | 2026-12-17 | cubrid-ci-analyze report for the cubrid-pr-flow CI gate |
