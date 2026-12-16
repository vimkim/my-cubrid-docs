# CBRD-28873 draft context

Companion record for [pr-body.md](pr-body.md) and [tc-pr-body.md](tc-pr-body.md). Not uploaded.

## Identity

- Ticket: [CBRD-28873](https://jira.cubrid.org/browse/CBRD-28873) (`Confirmed` when the draft was written, 2026-12-16)
- Source: `vimkim/cubrid`, branch `CBRD-28873`; base `CUBRID/cubrid` `develop` (merge base `5ec2446b1c`)
- `SOURCE_COMMIT`: `548d0700b71838d5c6a39462f701c6040b9581c5`
- Observed remote head before publication: branch absent on `vimkim/cubrid`; no PR for the branch (2026-12-16)
- TC: `CUBRID/cubrid-testcases-private-ex`, local branch `CBRD-28873`, commit `4ee2224f482b39ba7827899c95b75d069d207b37`

## Proposal

- Target `CUBRID/cubrid`; operation `create` (draft); title `[CBRD-28873] Sync data volumes after each DWB block in stand-alone mode`
- Operations:
  1. Push `CBRD-28873` to `vimkim/cubrid`, new branch, no force.
  2. Create the draft PR: base `develop`, head `vimkim:CBRD-28873`, assignee `vimkim`, body `cbrd-28873/pr-body.md`.
  3. After `TC Branch Sync`, put the TC commit on `tc/pr-<N>` of `cubrid-testcases-private-ex` and push without force. Title `[CBRD-28873] Add a TC for data volume syncs in stand-alone mode`, body `cbrd-28873/tc-pr-body.md`, kept in draft, reviewer `hornetmj`.
  4. JIRA transition `Confirmed` -> `Analysis`.
  5. Start the review and CI flow of the draft PR.

## Authorization

- The approved plan (stage 2) names these operations, and the user answered "응 좋아. 다 진행해줘." on 2026-12-16 to the question whether to run stage 2, share the result in JIRA, and file the sync failure issue. This instruction to carry on with everything stands in for a separate review of this draft.

## Verification evidence

Raw logs are in the local evidence directory of the ticket, outside this repository.

- Builds: debug and release (GCC, `-Werror`) pass. Code style check: no change. Static analysis of the change: 0 new findings.
- System call order and power-failure emulation, before and after the fix: release. After the fix also debug.
- Shell TC `cbrd_28873`, native testkit: before the fix debug 2 runs and release 1 run, verdicts 2, 3, 4 NOK. After it debug 1 run and release 2 runs, 6 of 6 OK. A first version of the TC was NOK on verdicts 1 and 5 with both engines, because no checkpoint ran; `log_buffer_size=2M` fixed that.
- `cbrd_27093` (release, after the fix): OK. `test_double_write_buffer` (debug, stand-alone build): passed.
- Performance, 5 rounds, alternating engines, shared host with load average 40 to 75. loaddb -S before 52.76, 35.00, 35.83, 34.01, 33.74 s; after 38.78, 36.79, 39.76, 34.51, 34.89 s. UPDATE before 4.69, 5.14, 4.56, 4.53, 4.61 s; after 6.37, 6.10, 5.03, 5.19, 5.06 s. Time in data volume syncs: loaddb 0.20 -> 0.99 s, UPDATE 0.19 -> 0.89 s on average.
- An earlier series of 5 rounds without the sync timer was noisier: loaddb median 36.6 -> 48.8 s, UPDATE 5.02 -> 6.85 s, while loaddb with the DWB off, which does not use the changed code, also varied from 36.6 to 60.9 s.
- Not run: the full regression suites (left to CI), builds of the release branches.

## Execution record

2026-12-16, under the authorization above:

1. Pushed `CBRD-28873` to `vimkim/cubrid` at `548d0700b71838d5c6a39462f701c6040b9581c5`.
2. Created the draft PR [CUBRID/cubrid#9287](https://github.com/CUBRID/cubrid/pull/9287) with the body `pr-body.md`.
3. Cherry-picked the TC commit onto `tc/pr-9287` as `7aef8ce988757da67767c790daa606aabe5820e7` and pushed without force. [CUBRID/cubrid-testcases-private-ex#5897](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/5897) has the new title and body, is still a draft, and has `hornetmj` as requested reviewer. [CUBRID/cubrid-testcases#5149](https://github.com/CUBRID/cubrid-testcases/pull/5149) has no TC change and stays as created.
4. JIRA: `Confirmed` -> `Analysis`.
5. Started the review and CI flow: `/run all` at [issuecomment-7768476148](https://github.com/CUBRID/cubrid/pull/9287#issuecomment-7768476148).

### Review round 1 (2026-12-16)

The self-review [code-review.md](code-review.md) found no defect in the engine change and one blocking rulebook breach in the TC. The engine head did not change.

- TC commit `c454987297c1244e0575e8f939fed07d3a226453` on `tc/pr-9287`: default values for the three counts (T-1) and the wording of verdict 3 (M-1).
- TC PR body: the reason for leaving out client-server mode (M-2).
- Release runs of the changed TC: before the fix verdicts 2, 3, 4 NOK; after it 6 of 6 OK.
- gha-ci run 49782146853 tested the earlier TC commit `7aef8ce98`.
