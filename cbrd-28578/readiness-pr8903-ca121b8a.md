# PR #8903 readiness at head `ca121b8a96` (2026-12-04)

**Verdict: not ready for Open/merge.** The CI analysis in
[`ci-analysis-pr8903.md`](ci-analysis-pr8903.md) covers the old head
`100f0d65cf` (run 47034509086). It does not cover the current head. Two gates are
still open on `ca121b8a96`:

1. Self-review and Greptile never started. `cubrid-pr-flow` has no run record for
   PR 8903, and the PR has no reviews, no review comments, and no Greptile activity.
2. CI run [47269076442](https://github.com/CUBRID/cubrid/actions/runs/47269076442)
   (head `ca121b8a96`) failed with 137 failed testcases, and nobody has analyzed it.
   Evidence points to engine lag again, not to the PR.

## Current state

| Item | Value |
| --- | --- |
| PR | [CUBRID/cubrid#8903](https://github.com/CUBRID/cubrid/pull/8903), draft, `mergeStateStatus` BLOCKED, `reviewDecision` REVIEW_REQUIRED |
| Head | `ca121b8a96` = `vk/CBRD-28578` (checked with `git ls-remote`), 1 commit |
| Engine base | `fd397a53e5` (CBRD-28489, committed 2026-12-03 17:44 +0900) |
| `origin/develop` (fetched 2026-12-04) | `9506a1b8e2`; the head is **25 commits behind** |
| Reviews / Greptile | none / none (GitHub reviews, pull comments and issue comments checked) |
| `cubrid-pr-flow` | no run record for PR 8903 (`cubrid-pr-flow pr list`) |
| TC Merge Gate | `Check TC PRs` FAILURE (expected: `tc/pr-8903` PRs cubrid-testcases#4662 and private-ex#5374 are open; no TC change is needed) |
| Lint checks | license, pr-style, code-style, cppcheck, memory-monitor-check: SUCCESS |

### Wrong record in the work tracker

Work item #1182 (note from 2026-12-04 13:47) says the branch was rebased onto
`50c23980cd`. That is wrong: `git merge-base --is-ancestor 50c23980cd ca121b8a96`
returns 1. The rebase used a stale local `origin/develop` (`fd397a53e5`). Then
`tc/pr-8903` was synced to the newer TC `develop`. So the engine was again missing
fixes whose testcases the TC branch already had, the same failure mode as run
47034509086.

## CI run 47269076442 (head `ca121b8a96`): attribution by triage only

Source: `cubrid-tc-health pr 8903 --json` (observed engine SHA `ca121b8a96`), and
job conclusions from `gh run view`. CI logs were **not** collected again.

| Suite | Result |
| --- | --- |
| build debug/release, `test_medium` | SUCCESS |
| `test_sql` (required) | FAILURE: shard 03 (`sql/_13_issues/_26_2h`, 18 cases + 2 more), shard 09 (`sql/_36_guava/*`, about 70 cases) |
| `test_sql_by_cci` (optional) | FAILURE: shards 03 and 09 |
| `test_shell` | FAILURE: 23 shards, 29 cases |

tc-health classes: `lax_flaky` 127, `fix_available_rebase` 7, `likely_new` 3,
`known_blocker` 0.

The fixes for these failing testcases are in `fd397a53e5..origin/develop`, so they
are not in the head:

- shell `cbrd_27740`, `cbrd_28136`, `cbrd_28491`, `cbrd_28345`, `_24_compactdb/check_usage`
- sql `cbrd_27740`, `cbrd_28222`, `cbrd_28237`, `cbrd_28426`, `cbrd_28565`, `cbrd_28183`,
  `cbrd_28345_*` (4), `cbrd_28583` (2), `cbrd_26746`

The 3 `likely_new` items (shell `cbrd_27740`, sql `cbrd_28365`, sql `cbrd_28583`):
`cbrd_27740` and `cbrd_28583` are in the lag list above (CBRD-27740 `6e7ea8c6db`,
CBRD-28583 `725093e876`). `cbrd_28365` is in `sql/_13_issues/_26_2h`, the same
directory and shard as the engine-lag failures, so it is likely a cascade
(inference only).

The roughly 70 `sql/_36_guava` failures in shard 09 (`cbrd_26719`, `cbrd_25717`,
`cbrd_27515`, …) follow the pattern of cascade failures after a crash. No core
stack was read; this is **inference**.

No failing testcase path contains `oos` or `cbrd_26659`. The PR changes
`file_manager.c` and `oos_file.cpp/.hpp` (OOS bestspace hints) and adds one unit
test.

## Rebase dry run (local only, nothing pushed)

```
git fetch origin develop                       # origin/develop = 9506a1b8e2
git merge-tree --write-tree --merge-base=HEAD~1 origin/develop HEAD
# -> 3ef824c2eacd6c37fa05f78a0a0d9abc583f61dd, exit 0 (no conflict)
git diff --stat HEAD~1 origin/develop -- <4 PR files>   # empty: develop changed none of the PR's files
```

`git rebase origin/develop` replays the single commit with no conflicts.

## Steps after approval

Each step needs explicit approval from vimkim:

1. Rebase `CBRD-28578` onto `origin/develop` (`9506a1b8e2` or newer; run
   `git fetch` immediately before). Rebuild, run OOS ctest, then
   force-push with lease to `vk/CBRD-28578`.
2. Sync `tc/pr-8903` (both TC repos) to the TC `develop` that matches the engine
   base, then run the base check and the rules check.
3. Run `cubrid-pr-flow start --pr 8903 --ticket CBRD-28578 --json`. Parallel mode
   (`review_first: false`) posts `/run all` and starts self-review and Greptile
   on the new head. Do not post `/run all` separately, or it duplicates the CI run.
4. Wait for the AND-join: self-review passes and CI is clean, or `cubrid-ci-analyze`
   confirms that every failure is unrelated to the PR.

## Outcome (approved by vimkim on 2026-12-04, steps 1–3 done)

| Step | Result |
| --- | --- |
| 1. Rebase + force-push | Rebased onto `origin/develop` `9506a1b8e2` with no conflict; new head `3c98c488ff` (range-diff: patch identical). `git push --force-with-lease=CBRD-28578:ca121b8a96 vk CBRD-28578` → PR head `3c98c488ff` |
| Local build (`debug_gcc`) | Engine and install OK. The only compile failures are `test_oos_vacuum_server.cpp` and `test_oos_real_vacuum_server.cpp` (`heap_alloc_new_pages` 6th argument, already broken on develop; fix is PR #8895, still open) and `pl_build` (host JDK, known) |
| `ctest -R oos` | 73/80 pass, including `test_oos_remove_file_server`. The 7 failures are stale binaries of the two test files above |
| The 7 vacuum tests with the temporary `, NULL` compile patch (reverted afterwards) | 10/11 in the first run. `test_oos_real_vacuum_latch_timeout_retry` failed once on a timing check (`min_gap_ms` 9 vs 1000, CBRD-27933 retry pacing), then passed 3/3 with `--repeat until-fail:3`. The PR does not touch the vacuum retry path: treated as a local timing flake |
| 2. TC sync | `origin/develop` merged into `tc/pr-8903`: cubrid-testcases `117e7cd57 → c74110b11`, private-ex `b46d1b6e8 → 185d9e540`; tree equals develop in both. `cubrid-tc-rules-check` PASS (0 errors), `cubrid-pr-tc-base-check --pr 8903` PASS. Pushed without force. Local worktrees: `~/gh/cubrid-testcases/tc-pr-8903`, `~/gh/cubrid-testcases-private-ex/tc-pr-8903` |
| 3. `cubrid-pr-flow start --pr 8903 --head 3c98c488ff --ticket CBRD-28578` | Started. Self-review attempt 1 in Herdr tab `w2YD:t2`; Greptile requested (`@greptileai review this`, 08:51:30Z); `/run all` posted ([receipt](https://github.com/CUBRID/cubrid/pull/8903#issuecomment-7406524728), 08:52:13Z); cubrid-ci-watch #192 (deadline 2026-12-06T08:52Z) |

## Self-review minor items (approved Option A, 2026-12-05)

Source: [`code-review-pr8903.md`](code-review-pr8903.md) (attempt 1 on `3c98c488ff`, `passed_with_minors`, no confirmed defects).

| Item | Disposition | Reason |
| --- | --- | --- |
| M1: reuse tests can skip; the skip branch leaves the injected hint | **Partly applied** in `6fcbb48160` | `OosHintOfReusedVfidIsDroppedAtCreate` now drops the hint it injected for the old VFID before `GTEST_SKIP`, so a later test that reuses the VFID cannot follow it. `OosInsertAfterVfidReuseIgnoresHintOfDroppedFile` needs no cleanup: its hint is added before the commit, so `file_destroy` drops it. Looping until reuse or failing on no-reuse was **not** applied: VFID reuse is allocator-dependent, so a hard failure would make the test flaky; gtest still prints `SKIPPED` |
| M2: comment overgeneralizes for create undo | **Applied** in `6fcbb48160` | The `file_destroy` comment now separates DROP/`cleanfiledb` (vacuum notified first) from create undo (file never published) |
| M3: destroy does not forget `oos_Reclaim_states[V]` | **Not applied** (out of scope) | Memory only. No reader uses a destroyed file's set, and `oos_reclaim_note_file_created` replaces it when the VFID is reused. Calling `oos_reclaim_forget_file` from `file_destroy` would change the vacuum/reclaim state lifecycle, which is beyond this bug fix. Candidate for a separate issue |

Local check on `6fcbb48160`: `test_oos_remove_file` and `test_oos_remove_file_server` pass (`ctest -R oos_remove_file`, 4/4). Both reuse tests report `OK`, not `SKIPPED`. The binary links the build-dir `libcubrid.so`. The pre-commit codestyle hook passed.

Publication: `git push vk CBRD-28578` (`3c98c488ff..6fcbb48160`, no force). The first `cubrid-pr-flow start` started self-review attempt 2 and the Greptile request, then held back `/run all` (`tc_wait_timeout`: TC `develop` had advanced). `tc/pr-8903` was re-merged with develop: public `c74110b11 → 668f4f8fe`, private `185d9e540 → e517b3ec2`; tree equals develop; rules check and base check PASS. Then `cubrid-pr-flow start --skip-review --skip-greptile` posted `/run all` ([receipt](https://github.com/CUBRID/cubrid/pull/8903#issuecomment-7431278607)), cubrid-ci-watch #202.
