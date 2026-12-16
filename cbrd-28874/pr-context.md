# CBRD-28874 draft context

Companion record for [pr-body.md](pr-body.md) and [tc-pr-body.md](tc-pr-body.md). Not uploaded.

## Identity

- Ticket: [CBRD-28874](https://jira.cubrid.org/browse/CBRD-28874) (`Confirmed` when the draft was written, 2026-12-16)
- Source: `vimkim/cubrid`, branch `CBRD-28874`; base `CUBRID/cubrid` `develop` (merge base `5ec2446b1cd5f042a22b5f7e7607c6dfed1d9d5c`, equal to `develop` on 2026-12-16)
- `SOURCE_COMMIT`: `6017e83e39e6a19034ce98929c8116ff6bd830fc`
- Observed remote head: branch absent on `vimkim/cubrid`; no PR for the branch (2026-12-16)
- TC: `CUBRID/cubrid-testcases-private-ex`, local branch `CBRD-28874`, commit `3edb88e62`
- Docs: task branch `cbrd-28874-pr-body`, integration branch `main`

## Proposal

- Target `CUBRID/cubrid`; operation `create` (draft); title `[CBRD-28874] Keep the caller's LOG_CS entry when a checkpoint fails`
- Operations:
  1. Push `CBRD-28874` to `vimkim/cubrid`, new branch, no force.
  2. Create the draft PR: base `develop`, head `vimkim:CBRD-28874`, assignee `vimkim`, body `cbrd-28874/pr-body.md`.
  3. JIRA transition `Confirmed` -> `Analysis`.
  4. After `TC Branch Sync`, put the TC commit on `tc/pr-<N>` of `cubrid-testcases-private-ex` and push without force. Title `[CBRD-28874] Add a TC for a checkpoint that fails during the shutdown`, body `cbrd-28874/tc-pr-body.md`, kept in draft, reviewer `hornetmj`.
  5. Start the review and CI flow of the draft PR. It triggers `/run all` once.

## Authorization

- On 2026-12-16 the user confirmed the draft and operations 1 to 4. For operation 5 the user asked for one `/run all` instead of the automated review flow, with the PR kept in draft.
- On the same day, before the CI run, the user chose to merge `develop` (`5858324f93`) into the source branch first.

## Verification evidence

Raw logs are in the local evidence directory of the ticket, outside this repository.

- Builds: debug and release (GCC) pass. Code style check: no change. Static analysis of the change: 0 new findings; `logpb_checkpoint` +8 lines, complexity 53.
- Shell TC `cbrd_28874`, native testkit. Before the fix: release and debug, verdicts 2b and 3b NOK. After it: release 1 run and debug 3 runs at `SOURCE_COMMIT`, 12 of 12 OK. The debug run before the fix used the TC from before the last edit, which changed only comments and the NOK output.
- Release error codes before the fix in both windows end with `-829 -973`. In the debug run the server log stops after the second -599. The assertion text was seen only in manual runs with the same injected failures, not under the testkit.
- `cbrd_27093`, after the fix: release and debug OK.
- Case 2 of the issue, release, manual: no -829 after the fix; the shutdown still hangs (CBRD-29023); restart and row count are right. Not run on debug.
- Not run: the full regression suites (left to CI), unit tests (none cover this path), builds of the release branches.

## Execution record

2026-12-16, under the authorization above:

1. Pushed `CBRD-28874` to `vimkim/cubrid` at `6017e83e39e6a19034ce98929c8116ff6bd830fc`.
2. Created the draft PR [CUBRID/cubrid#9289](https://github.com/CUBRID/cubrid/pull/9289) with the body `pr-body.md` (SHA-256 `a7e2233e061b...`).
3. JIRA: `Confirmed` -> `Analysis`.
4. Pushed the TC commit to `tc/pr-9289` as `d4d8f18325830bf28b49bb01e1150f7e132cf117`. This push came before the initial commit of `TC Branch Sync`, so that job failed and made no TC PR. A rerun of the failed job created [CUBRID/cubrid-testcases-private-ex#5900](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/5900). It has the new title and body, is a draft, and has `hornetmj` as requested reviewer. [CUBRID/cubrid-testcases#5151](https://github.com/CUBRID/cubrid-testcases/pull/5151) has no TC change.
5. `tc/pr-9289` held the CBRD-28113 answers of `cbrd_20145_1`, but the source branch did not have the engine commit. Merged `5858324f93` as `68c5c593a9806f1bb57917bf2f21f795755d1c23` and pushed without force. On that commit (debug) `cbrd_28874` was 12 of 12 OK and `cbrd_20145_1` 4 of 4 OK.
6. Posted `/run all` once: [issuecomment-7770023618](https://github.com/CUBRID/cubrid/pull/9289#issuecomment-7770023618), run [49792475513](https://github.com/CUBRID/cubrid/actions/runs/49792475513).
7. Result of run 49792475513, attempt 1, on engine `68c5c593a9` merged by the CI with `develop` `e4171bf914`:
   - Passed: both builds, `test_sql`, `test_medium`. `cbrd_28874` passed (shell shard 44, 24 s).
   - `test_shell` (required) failed on one testcase, `cbrd_27923` verdict 2. The last digits of a DOUBLE default differ from the answer (`...914371e+10` expected, `...914373e+10` read). The same verdict fails on PRs 9077, 9278, 9282 and 9286. [CUBRID/cubrid-testcases-private-ex#5871](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/5871) updates that answer and is open.
   - `test_sql_by_cci` (optional) failed on 57 testcases. The same 57 fail in seven runs of other PRs.
   - `Check TC PRs` is blocked while the TC PRs are open.
   - The CI merges `develop` of the engine and of both testcase repositories itself, so the merge of step 5 was not needed for `cbrd_20145_1`.
