# PR context: CBRD-27981

- Ticket: CBRD-27981
- Source repository/branch: `vimkim/cubrid:CBRD-27981` (remote `vk`)
- SOURCE_COMMIT: `2096884a17d572f13416b03a29e95679e0172c0d`
- Base: `CUBRID/cubrid:develop` at `64f49d20542` (merge base)
- Observed remote head before publication: branch `CBRD-27981` absent on `vk`
- Target repository: `CUBRID/cubrid`
- Operation: create (Draft)
- Proposed title: `[CBRD-27981] Check the link stamp of every OOS continuation chunk`
- Body: `cbrd-27981/pr-body.md`; explanation: `cbrd-27981/reader-overlap-analysis.md` (public URL https://github.com/vimkim/my-cubrid-docs/blob/main/cbrd-27981/reader-overlap-analysis.md)
- Docs task branch: `cbrd-27981-report`, integration branch `main` (Tier 1, landed with `git-tier1-land`)

## Authorization

Standing instruction from the Herdr Commander kickoff (user authorization dated 2026-12-04): "implement, verify locally, push branch to vk, open Draft PR to CUBRID/cubrid:develop, and run cubrid-pr-flow start --pr <N> --ticket <TICKET> --json (parallel /run all + self-review + Greptile, auto Ready on pass). Assign hornetmj on changed tc/pr-<N> PRs only if not already requested/approved; never re-request APPROVED reviewers. Never merge PRs, never mutate JIRA, never resolve review threads."

## Proposed operations

1. `git push vk CBRD-27981` (new branch on the personal fork).
2. `gh pr create --draft` to `CUBRID/cubrid` base `develop`, head `vimkim:CBRD-27981`, body from `pr-body.md`, assignee `vimkim`.
3. `cubrid-pr-flow start --pr <N> --ticket CBRD-27981 --json`.

No reviewer request and no Ready transition during publication (cubrid-pr-flow owns them).

## Static check (cubrid-static-check 64f49d2054..2096884a17)

cppcheck 0, clang-tidy 0, CPD 0, lizard: no flagged function. No dispositions needed.

## Results

- 2026-12-04: `git push vk CBRD-27981` created the branch at `2096884a17`.
- 2026-12-04: Draft PR [#8954](https://github.com/CUBRID/cubrid/pull/8954) created (base `develop`, head `vimkim:CBRD-27981` `2096884a17`, assignee `vimkim`, draft). Body = `pr-body.md` at docs `37bfc8bc8e`.
- 2026-12-04: `cubrid-pr-flow start --pr 8954 --ticket CBRD-27981 --json` → `status: started`; CI `/run all` posted ([receipt](https://github.com/CUBRID/cubrid/pull/8954#issuecomment-7410726058), request 194, watch registered); self-review attempt 1 in Herdr sub-tab `w2YJ:t2`; Greptile requested.
- TC: no testcase change is needed (engine unit tests only). The TC Branch Sync `tc/pr-8954` PRs stay open until the final merge handoff.

## 2026-12-05: P3 clean-up push (user approval relayed by Herdr Commander, Option A)

- Pushed `970e7ac0ce` to `vimkim/cubrid:CBRD-27981` (previous head `2096884a17`). Dispositions: [p3-disposition.md](p3-disposition.md).
- `cubrid-pr-flow start --pr 8954 --ticket CBRD-27981 --json`: the first call held `/run all` (`tc_wait_timeout`) and could not start the self-review, because the attempt-1 review tab still held a background shell. `cleanup-review --pr 8954` closed that tab (`w2YJ:t2`) and the review worktree. A restart with `--reset-review-attempts` started self-review attempt 1 for `970e7ac0ce` in `w2YJ:t3`. The Greptile request (comment posted 2026-12-05T03:53:56Z) was not repeated.
- CI was not triggered. `cubrid-pr-tc-base-check --pr 8954` fails: `tc/pr-8954` is behind develop by 3 commits in `cubrid-testcases` (`7d65698e47`, `57e5665dbe`) and by 2 in `cubrid-testcases-private-ex`. TC Branch Sync runs only on `opened`/`reopened`. The engine head is also 4 commits behind `origin/develop`. Updating the TC branches or rebasing the engine PR needs the user's decision.

## 2026-12-05: rebase onto develop and TC sync (user approval relayed by Herdr Commander, recommendation (i))

- Self-review of `970e7ac0ce` finished: `no-confirmed-findings`, blocking 0, 3 minors (M1: the three-chunk test does not prove the middle chunk was accepted, because its payload is uniform; M2: the `oos_try_reclaim_page_internal` comment, `oos_file.cpp` about lines 1588–1592, still says no reader can be walking reclaimed pages; M3: the PR body test counts are stale, 5 tests / 38/38 against 8 / 41/41). Report `code-review-970e7ac0ce.md`, PR comment https://github.com/CUBRID/cubrid/pull/8954#issuecomment-7431754406. Not addressed in this push, which is a rebase only.
- Rebased the 2 commits onto `origin/develop` `7c02f03bcb`: `79fc881bf9`, `b259dd393e`. No conflict, and the PR's 3-file diff is unchanged. Build: only the 2 develop-broken OOS vacuum test binaries fail (CBRD-28605). Full OOS ctest (`-R oos`, those 2 excluded): 73/73 passed (287 s).
- Pushed with `git push --force-with-lease=CBRD-27981:970e7ac0ce… vk HEAD:CBRD-27981` (`970e7ac0ce...b259dd393e`).
- TC sync without force: merged `origin/develop` into `tc/pr-8954`. `cubrid-testcases` `8d94c16d6..70c65341e`, `cubrid-testcases-private-ex` `9feec9680..69bfe61a0`. The content equals develop, so changed_files stays 0. `cubrid-pr-tc-base-check --pr 8954`: PASS (Public: PASS, Private: PASS). TC PRs kept open.
- `cleanup-review --pr 8954` closed `w2YJ:t3`. The review branch `CBRD-27981-pr-8954` (at `970e7ac0ce`, role review) failed `-d` and was deleted with `-D`.
- `cubrid-pr-flow start --pr 8954 --ticket CBRD-27981 --json` returned `started`: CI `/run all` receipt https://github.com/CUBRID/cubrid/pull/8954#issuecomment-7433412384 (cubrid-ci-watch request 209), self-review attempt 2 in `w2YJ:t4`, Greptile requested.


## 2026-12-05: CI result for `b259dd393e` (cubrid-ci-watch request 209)

- Run https://github.com/CUBRID/cubrid/actions/runs/47489357335 attempt 1: **failure**. build (debug), build (release) and test_medium passed. test_shell, test_sql and test_sql_by_cci (optional) failed.
- Failing testcases, all unrelated to the PR (none touches OOS):
  - `sql/_13_issues/_26_2h/cases/cbrd_28239.sql` in test_sql (shard 03) and test_sql_by_cci (shard 03): repeated untriaged failure on develop (cubrid-tc-health 14d: 50 PRs, 76F/2P).
  - `shell/_06_issues/_26_2h/cbrd_27099/cases/cbrd_27099.sh` (shard 00): Strict Flaky, CBRD-28593 (14d 67F/705P).
  - `shell/_06_issues/_15_1h/bug_bts_14565/cases/bug_bts_14565.sh` (shard 15): Lax Flaky (14d 17F/1673P).
- TC Merge Gate: failure (https://github.com/CUBRID/cubrid/actions/runs/47489255345). This is expected while both `tc/pr-8954` PRs are open; they close at `/cubrid-pr-merge`.
- Self-review attempt 2 on `b259dd393e`: `no-confirmed-findings`, blocking 0, the same 3 minors (M1–M3) carried over. Report `code-review-b259dd393e.md`, PR comment https://github.com/CUBRID/cubrid/pull/8954#issuecomment-7433632903.
- No rerun (`auto_rerun_max_per_head=0`), no follow-up push. The PR is still Draft.
