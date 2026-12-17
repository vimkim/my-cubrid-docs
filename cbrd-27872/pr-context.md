# CBRD-27872 draft context

Companion record for [pr-body.md](pr-body.md) and [tc-pr-body.md](tc-pr-body.md). Not uploaded.

## Identity

- Ticket: [CBRD-27872](https://jira.cubrid.org/browse/CBRD-27872) (`Analysis` on 2026-12-17)
- Source: `vimkim/cubrid`, branch `CBRD-27872`; base `CUBRID/cubrid` `develop` (merge base `71fa3bcf84`; develop tip `20414a2d09` merges without conflict and changes no `oos_file.*` or `unit_tests/oos` file)
- `SOURCE_COMMIT`: `34018118e4c1c0fdb7f9d8d4845afd15538901b3`
- Observed remote head: branch absent on `vimkim/cubrid`; no PR for the branch (2026-12-17)
- TC: `CUBRID/cubrid-testcases-private-ex`, local branch `CBRD-27872`, commit `c9d13dd727`
- Design: OOS-ADR-0012, accepted 2026-12-17, `vimkim/cubrid-oos-context` `15ed2a9`

## Operations

- Operation `create` (draft); title `[CBRD-27872] Bound the OOS empty-page check after a restart`; assignee `vimkim`
1. Push `CBRD-27872` to `vimkim/cubrid`, new branch, no force.
2. Create the draft PR with `pr-body.md`.
3. After `TC Branch Sync`, cherry-pick the TC commit onto `tc/pr-<N>` of `cubrid-testcases-private-ex` and push without force. Title `[CBRD-27872] Add a TC for the first OOS INSERT after a restart`, body `tc-pr-body.md`, kept in draft.
4. Start CI through the standing draft-PR gate.
5. No JIRA transition: the issue is already `Analysis`.

## Verification evidence

- Debug and release builds pass. Growth tests pass (38). Full debug ctest 99 of 100; `test_oos_vacuum_server` fails 3 of 3 with the base `oos_file.*` too.
- Static analysis of the change: no new cppcheck or clang-tidy finding and no new clone. One complexity flag: `oos_reclaim_lap_step` is new with CCN 25 and holds the loop moved out of `oos_reclaim_lap` (26 to 10).
- 11 mutations, each caught by at least one test. Testcase rule check: 0 errors, 0 warnings.

## Authorization

- The user read the Stage 2 report, which proposed the push, the draft PR with CI, the ADR acceptance, the JIRA comment and a separate issue for `test_oos_vacuum_server`, and wrote on 2026-12-17: "1~4번 모두 추천안대로 진행해 주세요. push 후 Draft PR을 만들고 결과를 보고해 주세요. PR 머지는 진행하지 마세요." The instruction names the publication, so the body was not returned for a separate review.

## Execution record

2026-12-17:

1. Landed OOS-ADR-0012 in `vimkim/cubrid-oos-context` `main` (`15ed2a9`, `6c35ce2`, `c31e8f5`). CBRD-28315 is not synced yet; that needs a separate approval.
2. Pushed `CBRD-27872` at `34018118e4` and created the draft PR [CUBRID/cubrid#9299](https://github.com/CUBRID/cubrid/pull/9299).
3. The testcase branches were created from a newer develop than the engine branch, so develop `20414a2d09` was merged into the branch without conflict (`0aaeeb19cf1898fae88a16410a9f04c285be4f0a`; the change itself has the same patch ID). Debug build passed; ctest 99 of 100, only `test_oos_vacuum_server` failed. Pushed without force.
4. Pushed the TC to `tc/pr-9299` as `301d2fab4c`: [CUBRID/cubrid-testcases-private-ex#5909](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/5909), reviewer `hornetmj`. The push came before `TC Branch Sync` had finished, so its private-ex job failed; a rerun of that job created the PR. [CUBRID/cubrid-testcases#5163](https://github.com/CUBRID/cubrid-testcases/pull/5163) has no change.
5. JIRA: posted the scope comment on CBRD-27872 (comment 4781638) and filed [CBRD-29089](https://jira.cubrid.org/browse/CBRD-29089) for the `test_oos_vacuum_server` failure. No transition.
6. Self-review started. CI started once with `/run all` at [issuecomment-7793923377](https://github.com/CUBRID/cubrid/pull/9299#issuecomment-7793923377), run [49967374289](https://github.com/CUBRID/cubrid/actions/runs/49967374289). Replied to one Greptile comment about the repeated sector-table scan; no code change.
