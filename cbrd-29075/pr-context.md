# CBRD-29075 draft context

Companion record for [pr-body.md](pr-body.md) and [tc-pr-body.md](tc-pr-body.md). Not uploaded.

## Identity

- Ticket: [CBRD-29075](https://jira.cubrid.org/browse/CBRD-29075) (`Confirmed`, 2026-12-17)
- Source: `vimkim/cubrid`, branch `CBRD-29075`; base `CUBRID/cubrid` `develop` (merge base `a121b471cc`, the tip of develop on 2026-12-17)
- `SOURCE_COMMIT`: `6ea522cb1a8dc5c6b316dc0e762b588b9148c33c`
- Observed remote head: branch absent on `vimkim/cubrid`; no PR found for the ticket (2026-12-17)
- TC: `CUBRID/cubrid-testcases-private-ex`, local branch `CBRD-29075` on `origin/develop` `b6f979378`, commit `ae2af5a45` (new TC `cbrd_29075`). `cubrid-testcases` has no change.
- Plan approved by the user in the session on 2026-12-17 ("시작").

## Proposal

- Target `CUBRID/cubrid`; operation `create` (draft); title `[CBRD-29075] Raise max_request_* to the core count when it is lower`
- Operations:
  1. Push `CBRD-29075` to `vimkim/cubrid`, new branch, no force.
  2. Create the draft PR: base `develop`, head `vimkim:CBRD-29075`, assignee `vimkim`, body `cbrd-29075/pr-body.md`.
  3. JIRA transition `Confirmed` -> `Analysis` (`Start Analysis`).
  4. After `TC Branch Sync`, cherry-pick the TC commit onto `tc/pr-<N>` of `cubrid-testcases-private-ex` and push without force. Title `[CBRD-29075] Add a TC for max_request_* below the core count`, body `cbrd-29075/tc-pr-body.md`, kept in draft, reviewer `hornetmj` (unless already requested or approved). `cubrid-testcases` TC PR stays as created.
  5. `cubrid-pr-flow start --pr <N> --ticket CBRD-29075`, which runs the review, Greptile, and CI gate.
- Docs integration into `my-cubrid-docs` `main` is covered by the Tier 1 workflow.

## Verification evidence

- Builds: debug (GCC) at `6ea522cb1a`; release (GCC, `-Werror`) at `59bcada69a`, the same diff before the rebase onto `a121b471cc` (the rebase was clean).
- Unit test `test_system_parameter` (adds `test_request_parameters.cpp`, 7 cases): pass at `6ea522cb1a` (debug).
- Static analysis of the change: 0 new cppcheck, clang-tidy, or duplicate findings; `prm_tune_parameters` CCN 45 -> 46; new `tune_request_parameters` CCN 2. Disposition: no action.
- `cbrd_29075`, native testkit: before the fix (debug `5c72a93aee`) 4 NOK; after it 14/14 OK on debug `6ea522cb1a` and release `59bcada69a`.
- Manual repro on 8 CPUs (debug): `max_request_concurrency=4`/`=7` and `max_request_worker=4` start after the fix (values 8, 8, 20); runtime `SET ... =4` becomes 8 (`SHOW JOB QUEUES` target sum 8).
- Manual: `cubrid-manual` checkout `3b6ae97b` has no entry for either parameter.
- Not run: cgroup CPU limits, the full regression suites (left to CI).
- Related: CBRD-28918 (PR #9290, open) changes the next `prm_Def` entry; a textual conflict is possible when one merges first.

## Authorization

- The user reviewed the drafts and the five listed operations and wrote "승인" on 2026-12-17.

## Execution record

2026-12-17 (body `pr-body.md` SHA-256 prefix `5818003fccca8ba0`, `tc-pr-body.md` `3d4bffb59cca05d7`):

1. Pushed `CBRD-29075` to `vimkim/cubrid` at `6ea522cb1a8dc5c6b316dc0e762b588b9148c33c` (new branch).
2. Created the draft PR [CUBRID/cubrid#9314](https://github.com/CUBRID/cubrid/pull/9314), assignee `vimkim`; the body matches `pr-body.md`.
3. JIRA: `Confirmed` -> `Analysis`.
4. Cherry-picked the TC commit onto `tc/pr-9314` as `b7698c67e528588ff968a7871fbbf72bc6497fd2` and pushed without force. The push came while `TC Branch Sync` was still cloning the new branch, so the bot's `--force-with-lease` init push was rejected (`stale info`) and its job failed before it opened the TC PR; the TC commit was not touched. After the rerun of the failed job, the bot skipped branch creation and opened [CUBRID/cubrid-testcases-private-ex#5926](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/5926) on `b7698c67e`. It opened as ready, so it was converted to draft, given the title `[CBRD-29075] Add a TC for max_request_* below the core count` and the body `tc-pr-body.md`, and `hornetmj` was requested. [CUBRID/cubrid-testcases#5179](https://github.com/CUBRID/cubrid-testcases/pull/5179) has no TC change and stays as created.
5. `cubrid-pr-flow start --pr 9314 --ticket CBRD-29075`: review tab started, Greptile requested, CI started with [issuecomment-7799357328](https://github.com/CUBRID/cubrid/pull/9314#issuecomment-7799357328) and registered for watching.

## Review revision 1 (2026-12-17)

- Self-review [code-review.md](code-review.md) at engine head `6ea522cb1a` found one blocking defect, TC-1: scenario B of `cbrd_29075` did not check that a value set at run time took effect. The engine had no defect, so the engine head is unchanged.
- TC commit `5721d8806a599fb893b9f8162996fca8183be6d0` on `tc/pr-9314`: B first sets `max_request_concurrency=3` and waits for 3, then sets 1 and waits with `wait_until` until it becomes 2, checks the slot targets in `SHOW JOB QUEUES`, and waits until `max_request_worker=1` becomes 2.
- Native testkit: debug `6ea522cb1a` 19/19 OK; release `6ea522cb1a` (rebuilt at the head) 19/19 OK; before the fix (debug `5c72a93aee`) 7 NOK.
- Updated `pr-body.md` and `tc-pr-body.md` with the new verdict counts and the reason for the unit test; the live bodies matched the earlier drafts before the update (SHA-256 prefixes of the decoded bodies `3e0faabcdea3936c` and `799512fbe94481fd`).
- Minor findings M1 to M6 of the review are left for the developer to decide; none of them is in this revision.

## Review revision 2 (2026-12-17)

- Round-2 self-review [code-review-round2.md](code-review-round2.md) at engine head `6ea522cb1a` and TC `5721d8806` gave 0 blocking findings and the minor findings M1 to M7. All seven are addressed.
- Engine commit `fdad85247adaadaca0e1935d95ff1b6ab13425d3` (fast-forward from `6ea522cb1a`):
  - M1: the slot daemon writes the tuned values back but adjusts the pool only when the tuned pair differs from the applied one.
  - M3: `prm_tune_parameters` calls `cubthread::tune_request_parameters` instead of a copy of the rule.
  - M6: `css_init` and `css_set_max_concurrency_and_workers` assert that the concurrency is at least the core count. No log line is added; the raise stays silent like `parallelism`.
  - M4, M5: a range test [1, 4000] in `test_system_parameter.cpp`; the per-core share test computes each core's share; a client count other than 4000; a note that the worker floor follows from worker >= concurrency >= cores.
- TC commit `b639672c3a8aeabdbab71ab2be5230a41923af79` on `tc/pr-9314`:
  - M7: B waits until `SHOW JOB QUEUES` shows the slot targets 2 and 1 after `max_request_concurrency=3`.
  - M2: the `cbrd_28402` and `cbrd_28867` comments say "the lowest value it uses" instead of "accepts".
- Checks: debug build and install; `test_system_parameter` 588 assertions in 25 cases; codestyle unchanged; static check 0 new findings; TC rules check PASS (2 warnings: `shell_perf` is not supported by the checker, comment-only changes).
- Native testkit: debug `fdad85247a` 20/20 OK; release `fdad85247a` 20/20 OK; before the fix (debug `5c72a93aee`) 7 NOK, the same seven checks as revision 1 (the new control check passes there).
- Updated `pr-body.md` and `tc-pr-body.md`; the live bodies matched the revision 1 drafts before the update (SHA-256 prefixes of the decoded bodies `b21603f8aa543bbe` and `84f62d597b79d9cf`).
