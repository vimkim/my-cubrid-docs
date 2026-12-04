# CBRD-28578

OOS 값을 INSERT하다가 새 OOS 페이지를 할당할 때 `pgbuf_fix` NEW_PAGE assertion으로 서버가 종료한다. 원인은 DROP한 OOS 파일에 vacuum이 다시 넣은 bestspace 힌트가 남고, 같은 VFID를 다시 쓰는 새 파일이 그 힌트를 따라가는 것이다. PR #8895의 CI 분석에서 발견했다([../cbrd-28012/ci-analysis-pr8895.md](../cbrd-28012/ci-analysis-pr8895.md)).

| File | What it contains | Created | Last modified | Why it was created |
| --- | --- | --- | --- | --- |
| [pr-body.md](pr-body.md) | Draft PR body for the fix (branch `CBRD-28578`, commit `100f0d65cf`) | 2026-12-03 | 2026-12-03 | Body to upload when the draft PR is created |
| [pr-context.md](pr-context.md) | Source commit, target, authorization, proposed operations, static check and evidence pointers | 2026-12-03 | 2026-12-03 | Resume and audit metadata for the PR body |
| [ci-analysis-pr8903.md](ci-analysis-pr8903.md) | Warning-mode CI analysis of PR #8903 run 47034509086: failures explained by a 10-commit engine lag, a cascade after the cbrd_28394 crash, and develop-wide known/flaky shell cases; cbrd_26659 OOS cases 28/28 pass | 2026-12-03 | 2026-12-03 | cubrid-ci-watch #190 terminal failure |
| [readiness-pr8903-ca121b8a.md](readiness-pr8903-ca121b8a.md) | Readiness of PR #8903 at head `ca121b8a96`: no self-review or Greptile yet (no cubrid-pr-flow run), run 47269076442 triaged as engine lag (head based on `fd397a53e5`, 25 behind develop), clean rebase dry run onto `9506a1b8e2`, steps that need approval; outcome of the approved rebase (head `3c98c488ff`), TC sync and cubrid-pr-flow start | 2026-12-04 | 2026-12-04 | Herdr Space Lead takeover of PR #8903 |
| [code-review-pr8903.md](code-review-pr8903.md) | Self-review of PR #8903 at head `3c98c488ff` (cubrid-code-review, attempt 1): no confirmed defects, 3 non-blocking suggestions, 2 pre-existing risks; new tests fail without the fix and pass with it; TC PRs unchanged, rules check PASS | 2026-12-04 | 2026-12-04 | cubrid-pr-flow self-review gate |
| [ci-analysis-pr8903-3c98c488ff.md](ci-analysis-pr8903-3c98c488ff.md) | Warning-mode CI analysis of PR #8903 head `3c98c488ff`, run 47301312724 (cubrid-ci-watch #192): `test_sql` unvalidated (shard 01 JUnit/summary_info mismatch), no baseline; shell `cbrd_27099` is CBRD-28593 flaky; `cbrd_28239.sql` (sql + cci) fails on all develop PRs since its TC landed (new-bug candidate); neither failure points to the PR | 2026-12-04 | 2026-12-04 | cubrid-ci-watch #192 terminal failure |
