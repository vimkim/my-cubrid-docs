# CBRD-28614 PR draft context

- Ticket: [CBRD-28614](https://jira.cubrid.org/browse/CBRD-28614) — [OOS] partition-table UPDATE rewrites OOS values even when OOS columns are not modified
- Source repository/branch: `vimkim/cubrid:CBRD-28614`
- SOURCE_COMMIT: `10af6e1583bbef9b140d8c1178b62fd7cc40592b` (one commit over `develop` `64f49d2054`)
- Observed remote head before publication: branch absent on `vk` (new PR)
- Target: `CUBRID/cubrid`, base `develop`; operation `create` (Draft)
- Proposed title: `[CBRD-28614] Reuse OOS chains in partition UPDATE`
- Body: `cbrd-28614/pr-body.md`; no separate explanation document

## Authorization

The Herdr Commander kickoff for this Space (2026-12-04) states: "User authorized (2026-12-04): implement, verify locally, push branch to vk, open Draft PR to CUBRID/cubrid:develop, and run cubrid-pr-flow start --pr <N> --ticket <TICKET> --json". This covers the operations below. Reviewers and Ready-for-review stay with `cubrid-pr-flow`.

## Operations

1. `git push vk CBRD-28614` (new branch)
2. `gh pr create --draft --repo CUBRID/cubrid --base develop --head vimkim:CBRD-28614` with the body file and title above; assign `vimkim`
3. `cubrid-pr-flow start --pr <N> --ticket CBRD-28614 --json`

## Local verification (2026-12-04, debug_gcc)

- Repro, before fix (`develop` `64f49d2054` + new tests): plain 0, HASH 66, RANGE 67, LIST 69 log pages for 10 updates of a 100,000-byte random `BIT VARYING`.
- Repro, after fix (`10af6e1583`): plain 1, HASH 0, RANGE 0, LIST 0 pages; moved rows and post-vacuum values match; `cubrid checkdb` rc 0.
- `test_oos_update_reuse_*`: before fix 6 partition tests fail; after fix 23/23 gtest cases pass.
- Full `ctest`: 82/82 pass (with PR #8895 applied locally, uncommitted, for the unrelated OOS vacuum unit-test compile break on develop).
- Code style: `.github/workflows/codestyle.sh` gives no diff on the five changed files (GNU indent 2.2.11, astyle 3.1).
- SQL testkit (native, contained): `cubrid-testcases` `3b2e78281` `sql/_01_object/_09_partition/_004_manipulation`, 867/867 success, verify pass (runner exit 0). Attempt retained locally as `tk/c28614-p1` under the home directory.
- ODKU on HASH/RANGE partitioned tables with a 100,000-byte OOS value (fixed build): same-partition and moving ODKU keep values equal to the source; 10 ODKU log 68 pages (no reuse, as before; follow-up).
- `cubrid-static-check 64f49d2054..10af6e1583`: cppcheck 0, clang-tidy 0, CPD 0, no complexity flag (`heap_oos_finalize_record` CCN 29 → 31). Disposition: nothing to fix.

## Results

- 2026-12-04: `git push vk CBRD-28614` → remote head `10af6e1583bbef9b140d8c1178b62fd7cc40592b` (verified with `git ls-remote`).
- 2026-12-04: Draft PR [#8956](https://github.com/CUBRID/cubrid/pull/8956) created, base `develop`, head `vimkim:CBRD-28614` at `10af6e1583`, assignee `vimkim`, title `[CBRD-28614] Reuse OOS chains in partition UPDATE`. Published body equals `pr-body.md` (sha256 prefix `bb60a6c91a023ba7`).
- 2026-12-04: `cubrid-pr-flow start --pr 8956 --ticket CBRD-28614 --json` → `status: started`; `/run all` receipt <https://github.com/CUBRID/cubrid/pull/8956#issuecomment-7410960834>, CI watch request 196; self-review attempt 1 in Herdr tab `w2YK:t2`; Greptile requested.
- TC: no testcase change needed; the `tc/pr-8956` PRs stay open until the merge handoff.
