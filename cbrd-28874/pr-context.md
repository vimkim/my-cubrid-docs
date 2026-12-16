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

- None yet for the operations above. On 2026-12-16 the user asked to see this draft first, and to push and create the PR only after confirming it.

## Verification evidence

Raw logs are in the local evidence directory of the ticket, outside this repository.

- Builds: debug and release (GCC) pass. Code style check: no change. Static analysis of the change: 0 new findings; `logpb_checkpoint` +8 lines, complexity 53.
- Shell TC `cbrd_28874`, native testkit. Before the fix: release and debug, verdicts 2b and 3b NOK. After it: release 1 run and debug 3 runs at `SOURCE_COMMIT`, 12 of 12 OK. The debug run before the fix used the TC from before the last edit, which changed only comments and the NOK output.
- Release error codes before the fix in both windows end with `-829 -973`. In the debug run the server log stops after the second -599. The assertion text was seen only in manual runs with the same injected failures, not under the testkit.
- `cbrd_27093`, after the fix: release and debug OK.
- Case 2 of the issue, release, manual: no -829 after the fix; the shutdown still hangs (CBRD-29023); restart and row count are right. Not run on debug.
- Not run: the full regression suites (left to CI), unit tests (none cover this path), builds of the release branches.
