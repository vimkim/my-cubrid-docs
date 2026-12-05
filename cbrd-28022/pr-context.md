# CBRD-28022 PR context

Resume metadata and verification evidence for the engine PR. Not uploaded.

## Identity

| Item | Value |
| --- | --- |
| Ticket | [CBRD-28022](https://jira.cubrid.org/browse/CBRD-28022) (Sub-task of CBRD-26583, Confirmed at intake) |
| Source repository / branch | `vimkim/cubrid` : `CBRD-28022` |
| SOURCE_COMMIT | `13caf84f897153a8956efa6995de523ec6f6955f` |
| Base | `CUBRID/cubrid:develop` at `a76b0c0f68` (merge base) |
| Remote head before publication | `vk/CBRD-28022` did not exist (2026-12-04) |
| Target / operation | `CUBRID/cubrid`, create (Draft) |
| Proposed title | `[CBRD-28022] Release vacuum heap pages before the OOS reclaim` |
| Body file | `cbrd-28022/pr-body.md` |
| Docs task branch / integration | `cbrd-28022-pr-body` -> `main` (Tier 1, `git-tier1-land`) |

## Authorization (standing instruction)

The user's Herdr Commander kickoff, 2026-12-04, states: "User authorized
(2026-12-04): implement, verify locally, push branch to vk, open Draft PR to
CUBRID/cubrid:develop, and run cubrid-pr-flow start --pr <N> --ticket <TICKET>
--json (parallel /run all + self-review + Greptile, auto Ready on pass)."
It also says: assign `hornetmj` only on changed `tc/pr-<N>` PRs, never merge,
never mutate JIRA, never resolve review threads.

Operations covered:

1. `git push vk CBRD-28022` (new branch, no force).
2. `gh pr create --repo CUBRID/cubrid --draft --base develop --head vimkim:CBRD-28022 --assignee vimkim --title <above> --body-file cbrd-28022/pr-body.md`.
3. `cubrid-pr-flow start --pr <N> --ticket CBRD-28022 --json`.

No reviewer is requested at creation. No TC change is needed (the regression
test is a ctest unit test in the engine repository), so the `tc/pr-<N>` PRs
stay open untouched until the final merge handoff.

## Design summary

- `vacuum_heap_record` commits an OOS-bearing removal through
  `vacuum_heap_commit_oos_sysop` -> `vacuum_oos_sysop_commit_collecting_emptied_pages`
  -> new `log_sysop_commit_and_release`. `log_sysop_do_postpone` calls the
  release function right after `log_append_sysop_start_postpone` (guarded by
  `tdes->state == TRAN_UNACTIVE_TOPOPE_COMMITTED_WITH_POSTPONE`, so a failed
  append defers the release to `LOG_SYSOP_END`) and before the postpone cache
  or `log_do_postpone`.
- The release function unfixes `helper->forward_page` and `helper->home_page`;
  the home page is fixed again (`OLD_PAGE`, WRITE, unconditional) after the
  commit, as `vacuum_heap_prepare_oos_vfid` and the "favor other threads"
  path in `vacuum_heap_page` already do.
- OOS-SPEC check (OOS-CONTEXT.md fingerprint
  `78b064ff...4198`, last updated 2026-11-30; OOS-ADR-0008 accepted,
  last_updated 2026-11-30): "REMOVE removes the heap record and records the
  reclaim intent in one sysop; `log_sysop_commit` runs it." still holds; only
  the latch release point moves. The JIRA comment of 2026-11-19 suggested
  moving the reclaim after the heap page release; this change does that
  without a new log record or recovery index.

## Verification (2026-12-04, debug_gcc, SOURCE_COMMIT tree)

| Check | Result |
| --- | --- |
| Red: new tests on the tree with the old `vacuum.c` (tests + hook only) | `HeaderPageHomeIsFreeWhileTheReclaimRuns` fails (`header_free` false); `RelocatedRowHomeAndForwardPagesAreFreeWhileTheReclaimRuns` fails (home page held) |
| Green: `ctest -R test_oos_real_vacuum_reclaim_hold` | 3/3 runs pass; both cases OK (227 ms, 663 ms) |
| Full `ctest` (debug_gcc, all configured tests) | 83/83 pass, 432 s (includes the new `test_oos_real_vacuum_reclaim_hold`) |
| TLA+ `cubrid-verify-vacuum-slot-undo` on the unchanged base (`--rev HEAD`) | 5/5 PASS (exit 3: coverage drift since the model's sync commit, pre-existing) |
| Same check on the change, installed model | `OUT OF SYNC` (the extractor does not know the new commit helper) |
| Same check with the model extended by release point `at_start_postpone` (latch dropped in the step that appends `LOG_SYSOP_START_POSTPONE`) and an extractor that follows `vacuum_heap_commit_oos_sysop` -> `log_sysop_do_postpone` | 5/5 PASS, 18,890 distinct states (base 6,062) |
| Negative control: same extended model, release one step earlier (`after_oos_delete`) | `HomeSlotUndoFindsEmptySlot` and `ForwardSlotUndoFindsEmptySlot` FAIL in 11 steps (INSERT takes the slot, crash, restart undo writes over it) |
| `cubrid-verify-heap-slot-undo` | `OUT OF SYNC` on both base and change: the model does not support OOS checkouts (documented scope) |
| Code style (`.github/workflows/codestyle.sh`, GNU indent / astyle) | no diff on changed files |
| Focused testkit SQL `sql/_36_guava/cbrd_26659` | 28/28 pass, 0 fail (native cubrid-testkit, contained, `parallel_slots=1`; cubrid-testcases `8cb80a6046885874e653a72c7dcbd5d765a0f95b`; installed engine `13caf84`, `commit_match=yes`; CTP `3c2e9919`; Java temurin 8.0.462; JDBC default `test_default.xml`, charset `en_US`). `source_dirty=yes` is only the untracked `.agent-logs/` directory |
| `cubrid-static-check a76b0c0f68 13caf84f89` | 0 new cppcheck, clang-tidy, CPD findings; no function past the complexity flag (`vacuum_heap_record` CCN 17 -> 20) |

The model extension is kept as [`vacuum-slot-undo-model.patch`](vacuum-slot-undo-model.patch) (diff against
the installed skill copy); upstreaming it to the skill is a follow-up.

## Execution record

- 2026-12-04: docs drafts landed on `my-cubrid-docs` `main` (`4e52aabb`).
- 2026-12-04: `git push vk CBRD-28022`: new branch, remote head `13caf84f897153a8956efa6995de523ec6f6955f` verified.
- 2026-12-04: material checker passed; body SHA-256 (file) `53c4ea7e...6319f`. Created Draft PR [CUBRID/cubrid#8964](https://github.com/CUBRID/cubrid/pull/8964), base `develop`, assignee `vimkim`, title as proposed. The uploaded body matches the file (SHA-256 of the GitHub body equals the file without the trailing newline). No reviewer requested.
- 2026-12-04: `cubrid-pr-flow start --pr 8964 --ticket CBRD-28022 --json`: `status=started`, head `13caf84f89`; CI `/run all` receipt [issuecomment-7411666968](https://github.com/CUBRID/cubrid/pull/8964#issuecomment-7411666968), watch registered (request 200); self-review in sub-tab `w2YS:t2` (attempt 1); Greptile requested.
- TC PRs: [CUBRID/cubrid-testcases#4742](https://github.com/CUBRID/cubrid-testcases/pull/4742) open; no `cubrid-testcases-private-ex` PR for `tc/pr-8964` was listed at that time. No TC change is needed, so neither is assigned to a reviewer; they stay open until `/cubrid-pr-merge`.
- Known unrelated `develop` failure: `test_shell` `cbrd_27139` (CBRD-28579); `auto_rerun_max_per_head=0`.

## Revision 2: self-review minors and Greptile thread (2026-12-05)

User authorization (2026-12-05, relayed by the Commander, "Option A"): fix the P3 items of
[code-review.md](code-review.md) and the open Greptile thread without scope creep; verify locally; commit and push to
`vk`; reply to every Greptile thread without resolving it; post `@greptileai review this` once; rerun
`cubrid-pr-flow start`. No merge, no JIRA change, no re-request of an `APPROVED` reviewer.

Commit `1bcdb2b57b7618ba3b487a96792a020e6ef63858` (on `13caf84f89`), pushed to `vk/CBRD-28022` (remote head verified).

| Item | Disposition |
| --- | --- |
| 1. R-1 hardening | Fixed. `vacuum_heap_commit_oos_sysop` fixes the home page again with `pgbuf_fix_if_not_deallocated`; NULL or a non-heap page type means the page was removed, and `vacuum_heap_page` ends the job (`goto end`), as the `was_interrupted` first fix does. New case `OosRealVacuumReclaimHoldReusable.HomePageRemovedWhileTheReclaimRunsEndsTheJobCleanly` (heap that reuses slots; the test removes the emptied home page with `heap_remove_page_on_vacuum` while the reclaim is held). Red on the original `OLD_PAGE` re-fix: `page_buffer.c:2604` `assert (false)`, process aborted. Green on the fix. |
| 2. RCV-1 API comment | Fixed in `log_manager.c` / `.h`: a crash before `LOG_SYSOP_START_POSTPONE` is durable still undoes the sysop; release only page latches (WAL orders their later changes after the record), not locks. |
| 3. SS-3 test scope | Covered by the Greptile test below (home slot reused during the hold, across a crash). Forward-slot reuse is not tested: an INSERT cannot be steered into a given forward-page slot; the TLA+ model covers it. The no-postpone release branch has no caller that reaches it in SERVER_MODE; not tested. |
| 4. Stale bestspace comment | Fixed (`vacuum_heap_record` REC_RELOCATION path). |
| 5. Heavy include | Fixed: `vacuum_oos.hpp` spells the function-pointer type and no longer includes `log_manager.h`. |
| 6. SS-1 error after commit | Documented in the `vacuum_heap_commit_oos_sysop` header: on error the removal is already final. |
| Greptile P2 (thread `PRRT_kwDOAxqu786_saXY`, comment 4799892894) | Added `OosServerVacuumCrashRecovery.CrashAfterAnInsertReusedTheSlotDuringTheReclaimKeepsTheRowAndEndsTheReclaim` (ctest `test_oos_server_vacuum_crash_recovery`, fork per step as the existing crash test). Child 1 holds the reclaim, reuses the freed home slot (same OID), commits, exits before the vacuum sysop ends. Child 2 restarts and checks the committed row and that both OOS chains are gone. Green. Negative control (skip the reclaim rerun at restart) fails (child aborts in the restart run-postpone), so the test reaches the restart rerun. Reply: [discussion_r4808900090](https://github.com/CUBRID/cubrid/pull/8964#discussion_r4808900090); thread left unresolved. |

Verification (debug_gcc, installed build of `1bcdb2b57b`; unit tests load `$CUBRID/lib`, so each negative control was
installed, then the green build was reinstalled):

| Check | Result |
| --- | --- |
| `just build-and-install` | exit 0 |
| Focused ctest (`test_oos_real_vacuum_reclaim_hold`, `test_oos_server_crash_recovery`, `test_oos_server_vacuum_crash_recovery`) | all pass (3 + 1 + 1 cases) |
| Full `ctest` | 84/84 pass, 352 s |
| Extended `cubrid-verify-vacuum-slot-undo` model on the working tree | 5/5 PASS, 18,890 states (exit 3: pre-existing coverage drift) |
| Code style (`.github/workflows/codestyle.sh`, lefthook) | unchanged |

Publication:

- `@greptileai review this` posted once, by `cubrid-pr-flow start` (2026-12-05T03:53:35Z, issue comment 7431419367).
- `cubrid-pr-flow start --pr 8964 --ticket CBRD-28022 --json`: self-review attempt 2 started (sub-tab `w2YS:t2`), Greptile requested, the earlier CI run superseded. **`/run all` held**: `status=tc_wait_timeout`. `cubrid-pr-tc-base-check --pr 8964` exit 1: both `tc/pr-8964` branches miss the latest testcase `develop` (public `4ddc5cb713` vs `c0e3b6aa90`, base-only 3; private `5059ebbe85` vs `57e5665dbe`, base-only 2). TC Branch Sync ran only at PR creation, not on the push. The engine head is 3 commits behind `CUBRID/cubrid` `develop`, so per `cubrid-ci-trigger`, syncing the TC branches alone is not allowed; a rebase of the engine PR together with the TC branches (force push) or a trigger on the stale baseline needs the user's decision.

## Revision 3: rebase, TC sync, self-review r2 fix, body draft (2026-12-05)

User direction (2026-12-05, in Tab 1): "Option A(추천안)대로 진행해 주세요. 리베이스 후 vk 푸시 시에는 반드시
--force-with-lease를 사용하고, 양쪽 tc/pr-8964 브랜치를 develop에 맞춘 뒤 cubrid-pr-flow start --pr 8964 --ticket
CBRD-28022 --json을 실행해 주세요. 아울러 5개 테스트 케이스와 R-1 내용을 반영한 PR 본문 업데이트 초안도 함께 준비해 주세요."

| Step | Result |
| --- | --- |
| Rebase onto `CUBRID/cubrid` `develop` `7c02f03bcb` | `13caf84f89`, `1bcdb2b57b` -> `9124c045a9`, `4368a55b39` (range-diff: identical patches); build + full `ctest` 84/84 |
| `git push --force-with-lease=CBRD-28022:1bcdb2b57b... vk CBRD-28022` | forced update `1bcdb2b57b...4368a55b39`, remote head verified |
| `pr-final-merge-handoff plan` before the TC push | no CI run pinned the old heads (no run on `1bcdb2b57b`); the covering run is the next `/run all` |
| Merge `origin/develop` into both `tc/pr-8964` (ordinary push) | public `4ddc5cb713` -> `b3e520212`, private `5059ebbe85` -> `079d538b3`; content equals `develop`; both TC PRs still `changed_files=0`; `cubrid-pr-tc-base-check` PASS |
| `cubrid-pr-flow start` (as asked) | `review_exhausted`. Self-review attempt 2 on `1bcdb2b57b` had finished `changes-required` ([code-review-r2.md](code-review-r2.md)): T-1 [P2] the Reusable case waited on `vacuum_is_mvccid_vacuumed` right after the job, a value that moves only with a later block; T-2 [P3] its failure broke later OOS ctests on the shared DB |
| Fix commit `d1356339bbcad489d7ed6866eacbc8dcc0c23f67` (ordinary push) | T-1/T-2: one more filler-heap block before that wait, every wait before any expectation; T-3: retried home-page latch, 50 s child timeout in the crash test; RCV-2: three finality comments. Affected entries `--repeat until-fail:8`: 8/8 each; full `ctest` 84/84. The old predicate also passed here, so the repeat does not reproduce the reviewers' failure; the fix follows their diagnosis. R-2 (source-only, unverified debug-guard schedule) left open |
| `cubrid-pr-flow start --pr 8964 --ticket CBRD-28022 --reset-review-attempts --json` | `started` on `d1356339bb`: `/run all` [issuecomment-7432333129](https://github.com/CUBRID/cubrid/pull/8964#issuecomment-7432333129) (watch 207), self-review attempt 1 (`w2YS:t2`), Greptile requested; the reset was needed because the attempt counter was exhausted |

### Body update proposal (not published)

| Item | Value |
| --- | --- |
| Operation | update the existing body of [CUBRID/cubrid#8964](https://github.com/CUBRID/cubrid/pull/8964) (open, Draft); title unchanged |
| Body file | `cbrd-28022/pr-body-rev2.md` (replaces `pr-body.md`, which stays as the published revision 1) |
| Source commit | `d1356339bbcad489d7ed6866eacbc8dcc0c23f67` |
| Original GitHub body SHA-256 (decoded `body` string) | `53c4ea7e50a11e525d8aeef5647a1bbd59ff9c739b7e36e953c1fc70f1c6319f` |
| Proposed command | `gh pr edit 8964 --repo CUBRID/cubrid --body-file cbrd-28022/pr-body-rev2.md` |
| Changes | Implementation: R-1 re-fix with `pgbuf_fix_if_not_deallocated`; release limited to page latches (not locks). Remarks: four new cases (two `OosRealVacuumReclaimHold`, one `OosRealVacuumReclaimHoldReusable`, one `OosServerVacuumCrashRecovery`), the existing crash test only gained a `--gtest_filter`; Test Plan 84/84 |
| Count note | The request said five cases; the PR adds four. The fifth in the earlier focused-run count was the existing `OosServerCrashRecovery` case. |

## Revision 4: Greptile P1 fix and body publication (2026-12-05)

User direction (2026-12-05, Commander relay of the user's approval): fix the Greptile P1 at `src/query/vacuum.c:2880`
(an interrupted rerun that finds the page finished, `HEAP_PAGE_VACUUM_NONE`, after the OOS reclaim must not count a
vacuumed record or trip the `n_vacuumed == 0` assert at `vacuum_heap_page`:1916), add a test, verify with build and
`ctest`, push to vk (`--force-with-lease` only if a rebase is needed), reply in the Greptile thread without resolving
it, reflect the fix in `pr-body-rev2.md` and publish it with `gh pr edit 8964 --repo CUBRID/cubrid --body-file ...`
(title unchanged), then run `cubrid-pr-flow start --pr 8964 --ticket CBRD-28022 --json`. R-2 stays a minor follow-up.

| Step | Result |
| --- | --- |
| Fix commit `ee54fcb6538a4cdaa8b0b05b381007ad930e66e2` | `vacuum_heap_record` resets `n_vacuumed` to 0 after a removal with OOS values (the commit released and re-fixed the home page); the status branch then takes the page as finished |
| New test `OosRealVacuumHeaderHeldReclaimHold` (ctest `test_oos_real_vacuum_latch_timeout_reclaim_hold`) | red without the fix: `vacuum.c:1916` assertion abort; green with it, `--repeat until-fail:5` 5/5 |
| Full `ctest` (debug_gcc) | 85/85 |
| TLA+ `cubrid-verify-vacuum-slot-undo` (extended checker) | all five properties PASS (exit 3: covered code changed since sync commit) |
| `develop` drift | 0 commits behind `origin/develop`: ordinary fast-forward push `d1356339bb..ee54fcb653`; both `tc/pr-8964` already contain the latest `develop` (base check PASS), no TC push |
| Greptile P1 reply | [discussion_r4809622623](https://github.com/CUBRID/cubrid/pull/8964#discussion_r4809622623); thread left unresolved |

### Body publication

| Item | Value |
| --- | --- |
| Body file | `cbrd-28022/pr-body-rev2.md` (adds the P1 fix bullet, five new cases, Test Plan 85/85) |
| Source commit | `ee54fcb6538a4cdaa8b0b05b381007ad930e66e2` |
| Live body SHA-256 before the edit | `53c4ea7e50a11e525d8aeef5647a1bbd59ff9c739b7e36e953c1fc70f1c6319f` (matches the recorded original) |
| Body file SHA-256 (trailing newline stripped) | `a32eb6b30d99e492812cfc078a462ca8ddd17aaf79b010a811c69868bf0a9cb3` |
| Material checker | `check-pr-material.sh --existing-body`: pass |
