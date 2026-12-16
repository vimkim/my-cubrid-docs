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
- Operations:
  1. Push `CBRD-28918` to `vimkim/cubrid`, new branch, no force.
  2. Create the draft PR: base `develop`, head `vimkim:CBRD-28918`, assignee `vimkim`, body `cbrd-28918/pr-body.md`.
  3. After `TC Branch Sync`, cherry-pick the two TC commits onto `tc/pr-<N>` of `cubrid-testcases-private-ex` and push without force. Title `[CBRD-28918] Add a TC for max_connection_worker above the CPU count`, body `cbrd-28918/tc-pr-body.md`, kept in draft. `cubrid-testcases` has no change; its TC PR stays as created.
  4. JIRA transition `Confirmed` -> `Analysis`.
  5. Start CI once and report the result.
  6. Integrate these documents into `main`.

## Verification evidence

- Builds: debug and release (GCC) pass. Static analysis of the change: 0 new findings. Testcase rule check: 0 errors, 0 warnings.
- `cbrd_28918`, native testkit: before the fix (debug) 3 NOK, each with `Value is out of range`; after it 16 of 16 OK on debug and release.
- `cbrd_27344`: 23 of 23 OK on debug and release. `cbrd_28270`: 19 of 19 OK on debug.
- The first release runs stopped in the preflight because the release environment was not initialized; no testcase ran in them.
- Not run: cgroup containers, `cbrd_28270` on release, the full regression suites (left to CI).

## Authorization

- The user reviewed the draft and wrote on 2026-12-16: "초안 확인했습니다. 1~6번을 제안한 순서대로 진행하고, PR은 Draft로 유지한 채 CI 결과를 보고해 주세요."

## Execution record

2026-12-16:

1. Pushed `CBRD-28918` to `vimkim/cubrid` at `7dedcc6a580cfdf48c5f6f84bee540ee32b3085c`.
2. Created the draft PR [CUBRID/cubrid#9290](https://github.com/CUBRID/cubrid/pull/9290) with the body `pr-body.md`.
3. Cherry-picked the TC commits onto `tc/pr-9290` as `20c62b77e` and `77f4b5a1ea45d103dbad277c14bae7c028a3d68b` and pushed without force. [CUBRID/cubrid-testcases-private-ex#5899](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/5899) has the new title and body and is still a draft. [CUBRID/cubrid-testcases#5152](https://github.com/CUBRID/cubrid-testcases/pull/5152) has no TC change and stays as created.
4. JIRA: `Confirmed` -> `Analysis`.
5. Started CI once with `/run all` at [issuecomment-7769463692](https://github.com/CUBRID/cubrid/pull/9290#issuecomment-7769463692), run [49788857097](https://github.com/CUBRID/cubrid/actions/runs/49788857097).
