# CBRD-28851

[CBRD-28851](https://jira.cubrid.org/browse/CBRD-28851): skip `RVDK_CHANGE_CREATION` logging in `logpb_rename_all_volumes_files ()` so offline `renamedb` and `installdb` succeed on debug builds when permanent volumes with `DB_TEMPORARY_DATA_PURPOSE` exist.

| File | What it contains | Created | Last modified | Why it was created |
| --- | --- | --- | --- | --- |
| [pr-body.md](pr-body.md) | Body of the engine PR | 2026-12-23 | 2026-12-23 | `cubrid-pr-create` draft |
| [pr-context.md](pr-context.md) | Source, target, verification evidence, static-check results, and publication metadata | 2026-12-23 | 2026-12-23 | Resume metadata for the PR draft |
| [pr-9437-code-review.md](pr-9437-code-review.md) | Code review of PR #9437 at `edd81fd1c4` and its testcase PR #6098: verdict, findings, base and PR comparison | 2026-12-23 | 2026-12-23 | Record the review evidence and the changes the testcase needs |
| [pr-9437-code-review-round3.md](pr-9437-code-review-round3.md) | Code review of PR #9437 at `111f5321f8` and its testcase PR #6098: state of the round 2 findings, two new P3 findings, base and PR comparison | 2026-12-23 | 2026-12-23 | Record that the blocking findings are fixed |
| [ci-analysis.md](ci-analysis.md) | CI analysis (warning report) of PR #9437 at `111f5321f8`, gha-ci run 51258864433: two shell failures, evidence limits, rerun decision | 2026-12-23 | 2026-12-23 | Record why `test_shell` failed and what to do next |
