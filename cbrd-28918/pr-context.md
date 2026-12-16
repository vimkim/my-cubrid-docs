# CBRD-28918 draft context

Companion record for [pr-body.md](pr-body.md) and [tc-pr-body.md](tc-pr-body.md). Not uploaded.

## Identity

- Ticket: [CBRD-28918](https://jira.cubrid.org/browse/CBRD-28918) (`Confirmed` in the stage 1 brief, 2026-12-16)
- Source: `vimkim/cubrid`, branch `CBRD-28918`; base `CUBRID/cubrid` `develop` (merge base `5ec2446b1c`, the tip of develop on 2026-12-16)
- `SOURCE_COMMIT`: `7dedcc6a580cfdf48c5f6f84bee540ee32b3085c`
- Observed remote head: branch absent on `vimkim/cubrid`; no PR found for the ticket (2026-12-16)
- TC: `CUBRID/cubrid-testcases-private-ex`, local branch `CBRD-28918`, commits `a890f6cd3e7fd40d55a249ec0a775399198d71b6` (new TC) and `e177450cb4fda5c2bb28a2e2b9a3cdf6ab24a7f8` (description of `cbrd_28270`)

## Proposal

- Target `CUBRID/cubrid`; operation `create` (draft); title `[CBRD-28918] Lower max_connection_worker to the core count`
- Operations, none of them run yet:
  1. Push `CBRD-28918` to `vimkim/cubrid`, new branch, no force.
  2. Create the draft PR: base `develop`, head `vimkim:CBRD-28918`, assignee `vimkim`, body `cbrd-28918/pr-body.md`.
  3. After `TC Branch Sync`, cherry-pick the two TC commits onto `tc/pr-<N>` of `cubrid-testcases-private-ex` and push without force. Title `[CBRD-28918] Add a TC for max_connection_worker above the CPU count`, body `cbrd-28918/tc-pr-body.md`, kept in draft. `cubrid-testcases` has no change; its TC PR stays as created.
  4. JIRA transition `Confirmed` -> `Analysis`.
  5. Start CI once and report the result.
- Docs integration into `main` waits for the same confirmation.

## Verification evidence

- Builds: debug and release (GCC) pass. Static analysis of the change: 0 new findings. Testcase rule check: 0 errors, 0 warnings.
- `cbrd_28918`, native testkit: before the fix (debug) 3 NOK, each with `Value is out of range`; after it 16 of 16 OK on debug and release.
- `cbrd_27344`: 23 of 23 OK on debug and release. `cbrd_28270`: 19 of 19 OK on debug.
- The first release runs stopped in the preflight because the release environment was not initialized; no testcase ran in them.
- Not run: cgroup containers, `cbrd_28270` on release, the full regression suites (left to CI).
