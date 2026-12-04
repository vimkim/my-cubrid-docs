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
