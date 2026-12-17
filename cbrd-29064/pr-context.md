# CBRD-29064 PR context

- Ticket: CBRD-29064 (Sub-task of CBRD-26978, Planned Version `guava`)
- Source repository/branch: `vimkim/cubrid` `CBRD-29064`
- Base: `CUBRID/cubrid` `develop` (merge base `5c72a93aee`)
- SOURCE_COMMIT: d0af3700dd6150fb1aaeb5353d2bb94fcf72e697
- Remote head before publication: branch not on `vk` yet
- Target: `CUBRID/cubrid`, operation `create` (Draft PR)
- Proposed title: `[CBRD-29064] Keep the histogram when MODIFY leaves values unchanged`
- Body: `cbrd-29064/pr-body.md`

## Authorization

Standing instruction from the user's Stage 2 request (2026-12-17): "엔진 Draft PR 생성: `cubrid-pr-create` 절차로 PR 본문 작성 및 `--draft` PR을 생성해 PR 번호 `#N`을 확정하세요", followed by the `tc/pr-<N>` push and `cubrid-pr-flow start`. The personal CUBRID policy also gives standing authorization to commit and push the user's own implementation PRs.

## Proposed operations

1. Push `CBRD-29064` to `vk` (`github.com/vimkim/cubrid`).
2. `gh pr create --repo CUBRID/cubrid --draft --base develop --head vimkim:CBRD-29064 --assignee vimkim`.
3. JIRA forward-only transition `Confirmed` -> `Analysis` (`Start Analysis`) when offered.
4. Docs integration via `git-tier1-land` (Tier 1, no approval needed).

## Static evidence (cubrid-static-check origin/develop d0af3700dd)

cppcheck 0, clang-tidy 0, PMD CPD duplicates 0, lizard: `do_alter_clause_change_attribute` CCN 97 -> 91, `do_alter` 57 -> 56, new `is_att_change_histogram_neutral` CCN 13. No findings to disposition.

Function reuse: `is_att_change_needed()` decides only whether any property changed, and `check_att_chg_allowed()` decides whether a change is allowed; neither classifies the properties that keep a histogram valid, so a new helper was added.

## Verification record (2026-12-17, debug_gcc build 11.5.0.3540-d0af370)

- Stage 1 repro scripts on the fixed build: S0-S3 keep `a`, `s`, `v`; controls drop `a`, `v`, `w` and keep `b` (refused), `x`, `y`, `z`; ALTER-only user drops `a` (type change) and keeps `b` (comment); a type change of another column keeps `k = 0` at sel 0.95.
- New TC `sql/_36_guava/cbrd_29064` (13 cases): pre-fix build (develop `5c72a93aee` `execute_schema.c`) fails, Cases 2-13 differ (histogram rows per case 18/16/30/12/9/8/7/6/4/3/3/2 vs 19/19/38/19/16/15/14/13/12/11/11/3 in the answer); fixed build passes.
- Existing TCs on the fixed build: `sql/_36_guava/cbrd_26401` 13/13, `sql/_36_guava/cbrd_26258` 3/3, `sql/_13_issues/_26_2h/cases/cbrd_28745.sql` 1/1.
- `cubrid-tc-rules-check --strict`: PASS, 0 errors, 0 warnings.
- ctest: `debug_gcc` has no registered tests (`No tests were found`). `debug_gcc_unit` (`ctest --no-tests=error`): 99/100 passed; `test_oos_vacuum_server` `HeapRecdesGetOosRefsRejectsShortFieldBeforeAnotherAttribute` fails (`heap_recdes_get_oos_refs` returns -1, expected `ER_HEAP_OOS_BAD_INLINE_HEADER` -1396). The binary does not link `do_alter_clause_change_attribute` (nm: 0 symbols), so the failure is independent of this change; not investigated further here.
- Manual (cubrid-manual 3b6ae97b): no text on optimizer histograms and ALTER, no manual change needed.

## Publication record (2026-12-17)

- Pushed `vk/CBRD-29064` = `d0af3700dd6150fb1aaeb5353d2bb94fcf72e697`; created Draft PR CUBRID/cubrid#9316 (assignee vimkim); uploaded body equals `pr-body.md`.
- JIRA CBRD-29064 `Confirmed` -> `Analysis` (`Start Analysis`).
- TC: CUBRID/cubrid-testcases#5182 on `tc/pr-9316` = `ca2feecf49`; converted to Draft (the bot opened it as ready), title and body updated, reviewer hornetmj requested. cubrid-testcases-private-ex: no TC change, branch untouched.
- `cubrid-pr-flow start` held CI (`tc-ahead-of-engine`, engine 10 commits behind develop); merged `origin/develop` into the branch (`69c3d16b7d`, no force push), TC passed on that build, pushed, restarted the flow: `/run all` started, self-review dispatch hit AGENT_BUSY (old-head review still running) and ended `exhausted`.
- Old-head self-review verdict `changes-required`: F1 (P2) case-only CHANGE leaves the old histogram, TC-1 (P2) Case 9 strict-default comment, m1 (P3) cached histogram after the NULL-filling UPDATE. Fixes committed locally, not pushed (engine `eb36534dfa`, TC `0cec18899`), waiting for the user's direction because CI is running.
