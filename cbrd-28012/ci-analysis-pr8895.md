# CI analysis (warning report): CUBRID/cubrid#8895 at 59128a630c

> **Warning: this snapshot does not support a regression or root-cause conclusion.**
> `cubrid-ci verify` rejected the `test_sql` suite (the shard 01 JUnit count does not match its `summary_info`). The observation is `incomplete`, and `report_mode.py` permits only a `warning` report. The exact merge-base baseline is `unavailable` because the develop run for the merge base was still running.

## Update: Draft→Open readiness (2026-12-04)

| Gate (cubrid-pr-flow run 41, head `59128a630c`) | State |
| --- | --- |
| Self-review | `passed`, attempt 1, `no-confirmed-findings` (P0–P3 0), [report](https://github.com/vimkim/my-cubrid-docs/blob/main/cbrd-28012/pr8895-review.md) |
| Greptile | `done`, 1 summary ("[Low impact] … 병합을 막을 문제는 확인되지 않았습니다"), 0 review threads, 0 reviews. No reply is needed. |
| CI (run 46882227666) | `test_sql`, `test_shell` FAILURE; pr-flow `ci_analysis_classification: incomplete_evidence` (the `test_sql` bundle failed collector validation). Manual attribution: all three failures are unrelated and tracked (CBRD-28578, CBRD-28579, CBRD-28580). gha-ci does not build unit tests, so no CI suite exercises this change. |
| Auto-open (gate 3) | Not met: the CI side is `incomplete_evidence`, not `known_ci_issue`/`new_bug_candidate`. Opening needs vimkim's explicit approval. |
| Other | mergeable `MERGEABLE` (state `BLOCKED` by TC Merge Gate and review requirement); develop `9506a1b8e2` still has the 4 five-argument calls. `tc/pr-8895` is behind TC develop (36/38 commits, includes the cbrd_27139 fix). pr-flow still records ticket `CBRD-28012`. |

**Executed (2026-12-04, user approved option 1):**

- `gh pr ready 8895` at about 2026-12-04T10:51Z, after a recheck that the head was still `59128a630c` and the PR was still Draft. Result: `isDraft: false`, `state: OPEN`, head unchanged, no review requests.
- `cubrid-pr-flow pr upsert --pr 8895 --head 59128a630c… --ticket CBRD-28605`: run 41 now records ticket `CBRD-28605`; all other fields are unchanged. That row is the only pr-flow record with a ticket for #8895 (no pending actions or notifications), so post-merge cleanup resolves CBRD-28605, not CBRD-28012. pr-flow sets `pr_opened` from the live non-Draft state on its next poll.
- Not done (outside the approval): reviewer requests, `/run`, thread resolution, merge. CBRD-28605 is already `Confirmed` (Planned Version guava), so no triage transition is needed.

## Update: test_sql attribution and ticket mapping (2026-12-03 15:00 KST)

**Conclusion: the `test_sql` failure of run 46882227666 is a develop defect (CBRD-28578), not caused by PR #8895.**

| Item | Observation |
| --- | --- |
| Failing case | `sql/_36_guava/cbrd_26659/cases/cbrd_26659_oos_fk_actions.sql` (shard 09, the only `test_sql` failure; `failed.list` raw evidence) |
| Root cause | CBRD-28578: a stale OOS bestspace hint of a dropped OOS file, reused through VFID reuse, makes `file_alloc` fix a page as `NEW_PAGE` that is still buffered with a permanent LSA. Reproduced 3 of 3 on `src/` identical to develop `fc874e82`. The code is in `oos_file.cpp` / `file_manager.c` / `vacuum.c`; PR #8895 changes only `unit_tests/oos/`, which is not linked into `cub_server`. |
| Fix | CUBRID/cubrid#8903 (draft, `100f0d65cf`) |
| History (`cubrid-tcr show`) | 1 FAIL, 216 PASS indexed. The only failure is this run. Intermittent: the trigger needs vacuum to reclaim chains of a dropped OOS file between DROP and commit. |
| `cubrid-tc-health` (generated 2026-12-03T05:53:47Z, after `refresh --wait`) | `likely_new` / `INVESTIGATE`, `pr_count` 1, `flaky_groups` 0. It does not show the `tracks CBRD-28578` link that `cubrid-tcr` holds for this testcase (it shows the links of the two shell cases). That is a dashboard gap, not new evidence. |
| Classification | develop defect, intermittent; PR relation `none` (confidence high). Not a flaky testcase and not a known-issue rule candidate: the fix is the engine change in #8903. |

`test_shell` (for reference): cbrd_27139 → CBRD-28579 (fixed in TC develop by cubrid-testcases-private-ex#5363); cbrd_28270 → CBRD-28580 (Open, develop-wide blocker, `known_blocker`).

### Ticket mapping for PR #8895

- CBRD-28012 is `Resolved/Fixed`. Its fix (#8841) is merged. The compile error that #8895 fixes came later, from the merge order of #8251 (CBRD-27761) and #8841.
- CBRD-28605 (Open, Sub-task of CBRD-26978, assignee vimkim) describes exactly this defect: the 4 five-argument `heap_alloc_new_pages` calls in the two OOS vacuum unit-test files.
- **Recommendation: retag the PR to CBRD-28605 by editing only the PR title and body.**
  - Title: `[CBRD-28605] Pass the bestspace argument in the OOS vacuum unit tests`. Body: replace the JIRA URL line with `https://jira.cubrid.org/browse/CBRD-28605`, and keep the rest. Optionally add one Remarks line that the defect was found after CBRD-28012 was resolved.
  - develop uses squash merges with the PR title as the commit subject (for example `9f39f237da … (#8831)`), so the merged commit gets the new key without rewriting the branch commit.
  - Do not amend or force-push the commit: that changes the head, invalidates run 46882227666 as evidence, and needs a new `/run all`. The branch name `CBRD-28012-unit-test-build` is cosmetic and cannot change without a new PR.
  - JIRA (separately approved): move CBRD-28605 to In Progress and link it to PR #8895; add a short comment on CBRD-28012 that points to CBRD-28605.
- **Executed (2026-12-03, user approved "yes / yes"):**
  - PR title and body: already changed by `vimkim` at 2026-12-03T06:44:38Z (title `[CBRD-28605] …`, body JIRA URL → CBRD-28605, one trailing blank line added). Head unchanged at `59128a630c`. No further PR write was made.
  - JIRA: comment 4780205 on CBRD-28605 (PR #8895 link and verification) and comment 4780206 on CBRD-28012 (pointer to CBRD-28605). Files: `my-cubrid-jira/issues/CBRD-28605-oos-unit-test-heap-alloc-arity.comment-pr.md`, `…/CBRD-28012-nonmvcc-oos-reclaim.comment-followup-28605.md`.
  - Not done: CBRD-28605 is `Open`; its only transitions are `To Triage` and `Bug Invalid`, so In Progress needs triage first.
- Alternative (not recommended): keep CBRD-28012. That attaches a new change to a resolved ticket and leaves CBRD-28605 without a fix PR.

## Update: second snapshot (2026-12-02T16:30Z, Herdr Space Lead)

**Decision: no `/run rerun 46882227666`.** The failures are not all known or verified flaky:

- cbrd_27139 fails on every PR (53 FAIL, 0 PASS since 2026-12-02T05:05Z). A rerun cannot make `test_shell` pass.
- The `test_sql` failure is an unexplained `cub_server` assertion with a core. The `cubrid-ci-trigger` rule for unexplained new failures requires analysis before a rerun.

All three failures are still `unlikely` to be caused by this PR, because the PR changes only `unit_tests/oos/`.

| Item | New observation |
| --- | --- |
| Head collection | `cubrid-ci collect --suite test_sql --suite test_shell` exit 4, `verify` exit 3. Observation `20261202T163048.042948986Z-3649395-0`, `incomplete`. `test_shell` is `validated` (same 2 failures). `test_sql` is still `collection_failed`, now with a new integrity error: `immutable evidence already exists with different content: …/test_sql/raw/github/collect.log`. The first collection wrote the raw files of the rejected suite, so a second collection of the same run cannot succeed. This is a `cubrid-ci` defect, not a CI result. |
| Shard 01 mismatch (cause found) | `summary_info` has a per-case line for 19 `sql/_05_plcsql/_01_testspec/_05_bug_fix/` cases. Its `total:` line (3543) and the JUnit (3543 `<testcase>`) both leave them out. The suite passed in all three sources. The mismatch is in the CI or collector reporting, not a test failure. |
| Report mode | `warning` (unchanged) |
| Baseline | `collect-base` exit 3, `baseline: unavailable`. Develop run 46915165735 at `fc874e82` still has `test_shell` and `test_sql` `running` (observed 2026-12-02T16:32:46Z). |

### `test_sql` crash: assertion found in the job log (unvalidated raw evidence)

- **Observed** (job `sql / shard sql 09`, id 143466302033, log line 1174, 2026-12-02T14:53:58Z):
  `cub_server: …/src/storage/page_buffer.c:2633: pgbuf_fix_debug(…): Assertion 'fetch_mode != NEW_PAGE || pgbuf_is_lsa_temporary (pgptr)' failed.`
  It fired during `cbrd_26659_oos_fk_actions.sql` (case 323/635), at the first `INSERT` of two rows with 5107-byte OOS `BIT VARYING` keys into `t_fk_parent`. The JDBC client then reported `-21019` (connection lost) and `-922` (`ER_FK_INVALID`, the parent rows are missing). The next case (`cbrd_26659_oos_insert_select.sql`) ran after the server restarted. The preceding OOS cases in the same shard (`oos_alt_*`, `oos_bigone`, `oos_chunk_boundaries`, `oos_constraints`, `oos_delete`, `oos_dml_forms`) were OK.
- **Observed:** The assertion is in the branch where the page was already in the buffer pool: a page fixed as `NEW_PAGE` still had a real, non-temporary LSA. At `59128a630c`, the code paths that fix pages as `NEW_PAGE` are in `file_manager.c` (file header, page table, and `file_alloc` page init), `disk_manager.c`, and the OOS page init that logs `RVPGBUF_NEW_PAGE` (`oos_file.cpp:3327`).
- **Observed:** Chronicle shows that the engines of PR #8868 (`bcb153670b`) and PR #8754 (`64edeb1904`) contain `fc874e82`. Both passed the case after this run. The case had 153 passes before and 1 failure (this run). The crash is intermittent.
- **Inference (hypothesis, low confidence):** The allocator returned a page that still had a live buffer image with a real LSA (a reuse, double-allocation, or deallocation-reset gap). It may be related to the recently merged page-allocation changes (`f4c1a82107` #8251, bestspace map; `db2840352a` #8841, OOS reclaim at commit). No stack exists, so this hypothesis has no direct support.
- **Falsifier:** A core stack that shows a `NEW_PAGE` caller whose page was freshly allocated from disk, or a reproduction of the assertion on an engine without #8251 and #8841.
- **Duplicates:** `cubrid-jira-dup candidate-find` found no matching issue. The nearest candidates are CBRD-20064 and CBRD-21019 (old `pgbuf_fix_debug` assertions with other conditions) and CBRD-27801 (OOS HA applylogdb).
- **Classification:** `new_bug_candidate`, PR relation `unlikely`. It is in the OOS/page-allocation area that this ticket owns.

### `test_shell` history now

- cbrd_27139: 53 FAIL, 0 PASS, about 30 PRs, all since 2026-12-02T05:05Z. Each failure prints `PROBE ERROR Couldn't write extended state status: Bad address` before `Function "qo_plan_cmp" not defined`. The CI runner's gdb cannot debug the process, so the failure is in the testcase or CI environment. The proposed rule above is still not approved.
- cbrd_28270: 2 FAIL, 4 PASS. The S2 NOK also occurred on PR #8868 (run 46883533814). The only failures are on runs after #8740 merged that are not on PR 8740 itself. Flakiness is still not verified.

### Registry writes in this snapshot

- `cubrid-tcr note` on `cbrd_26659_oos_fk_actions.sql` (sql): the assertion text and the intermittency evidence.
- `cubrid-tcr note` on `cbrd_28270.sh` (shell): the second failure on PR #8868.

### Next actions (updated)

1. Reproduce `cbrd_26659_oos_fk_actions.sql` locally on a debug build of `fc874e82` (`cubrid-test-sql-run`), in a loop, to get a core stack. If it reproduces, file a CBRD issue (`new_bug_candidate`, OOS/page allocation).
2. Approve or reject the cbrd_27139 rule, and tell the owner of CBRD-27139 TC #5205 about the gdb `PROBE ERROR` environment failure. Until then, every `test_shell` run is red.
3. After develop run 46915165735 finishes, compare the baseline for cbrd_28270 and the OOS FK case.
4. Report the `cubrid-ci` re-collection defect (immutable `raw/github/collect.log` conflict) and the shard 01 `summary_info` count gap to the collector owner.
5. Decide on a rerun after steps 1–2. A rerun now can only show again whether the OOS crash repeats, and `test_shell` stays red.

Evidence: `~/.local/share/cubrid-ci-data/github-actions/CUBRID-cubrid/pr-8895/59128a630c51e095cbcdfc2c92d6227592c34fde/observations/20261202T163048.042948986Z-3649395-0/result.json`. The job log excerpt is from `gh run view 46882227666 --job 143466302033 --log`, line 1174.

## Update: CBRD-28578 filed and root cause reproduced (2026-12-03 03:30 KST)

- **Issue:** [CBRD-28578](https://jira.cubrid.org/browse/CBRD-28578) (Sub-task of CBRD-26978, Affects guava, relates to CBRD-27151 and CBRD-28378). Draft: `my-cubrid-jira/issues/CBRD-28578-oos-insert-new-page-assert.md`.
- **Root cause (confirmed with forced SQL timing: 3 of 3 crashes, 1 clean control, plus the unchanged CI case pair with a restart):** a stale OOS bestspace hint for a dropped OOS file.
  1. `oos_remove_file` clears the file's OOS bestspace hints at DROP *statement* time (`oos_file.cpp:1285`).
  2. Vacuum learns about the drop only in the commit postpone (`vacuum.c:6866`). Until then it can still reclaim chains of that file: `oos_delete_chain` → `oos_stats_update` → `oos_stats_add_bestspace` (`oos_file.cpp:3707` → `1103`) re-adds a hint. The heap side drops its bestspace after the vacuum notification (`vacuum.c:6881`). The OOS side has no matching step, and OOS file create (`oos_file.cpp:1234`) does not purge hints.
  3. After `file_destroy` (since CBRD-27151, a bulk destroy that leaves typed disk images), a new OOS file reuses the VFID. `oos_find_best_page` fixes the hinted page with `OLD_PAGE_MAYBE_DEALLOCATED` (`oos_file.cpp:686`). That loads the old typed image into the buffer before the ownership check (`:728`) evicts the hint.
  4. `file_alloc` then hands out the same page, and `pgbuf_fix (NEW_PAGE)` hits that BCB and asserts. The local stack matches CI frames #8–#20.
- **Refuted or not needed:** H1 (the bulk discard misses a BCB) is not needed and is unlikely for one-sector files. H2 (OOS dealloc keeps the old image) is refuted: `pgbuf_dealloc_page (CLEAR_CONTENTS)` always runs (`file_manager.c:6700-6710`).
- **Trigger in CI (inferred):** the preceding case `cbrd_26659_oos_dml_forms` (an MVCC UPDATE of OOS values, then DROP) left the stale hint. The window is DROP statement → commit, which explains the intermittency and the 78 local runs on fresh DBs without a reproduction.
- **Release build:** looks harmless by code (body cleared, `RVPGBUF_INIT_NEW_PAGE` logged). Not tested.
- **Fix options (for ANALYSIS, not decided):**
  - (1) Purge OOS hints after the vacuum notification, as the heap side does.
  - (2) Purge hints for a VFID on OOS file create.
  - (3) Check ownership before fixing a hinted page.
  - (4) Audit other long-lived VPID hints read with `OLD_PAGE_MAYBE_DEALLOCATED` after CBRD-27151.
- **Evidence:** `/home/vimkim/cubrid-repro/CBRD-28578-discard-analysis/` (`summary.md`, `analysis.md`, `experiment-repro.md`, `exp/`).
- **PR #8895 relation:** none. This is a develop defect (OOS hint lifecycle combined with CBRD-27151).

## Update: local reproduction and CI stack (2026-12-03 02:48 KST)

**Not reproduced locally. The CI stack was found in the CTP `.err` file.** No CBRD issue was filed, no rule was approved, and no rerun was started. Those actions wait for the user's decision.

- **Asserting stack (observed, CI `ctp_log.tgz`, `cbrd_26659_oos_fk_actions.err`, from core `core.1060`; the core itself was not archived):**
  `pgbuf_fix_debug (fetch_mode=NEW_PAGE)` ← `file_alloc` (`file_manager.c:5453`, the `f_init` NEW_PAGE fix) ← `oos_file_alloc_new` (`oos_file.cpp:3157`) ← `oos_alloc_page_with_reclaim` ← `oos_find_best_page` (`OOS_FINDSPACE_NOTFOUND`, rec_length 5144) ← `oos_insert_single_page_batch` ← `oos_insert_many` ← `heap_oos_insert_serialized_values` ← `heap_oos_finalize_record` ← `locator_finalize_oos_record` ← `locator_insert_force` ← `qexec_execute_insert`.
- **Page:** VPID {8514, 0}, the first data page of the new OOS file VFID {8512, 0} (header 8512, OOS stats page 8513). The worker decoded it from the `undo_log_data_buf` of frame #9.
- **Meaning (code reading):** The assertion fires only on a buffer hit whose BCB still holds a typed page with a permanent LSA. Page 8514 was still in the buffer pool from an earlier life when `file_alloc` gave it to the new OOS file.
- **Hypothesis (untested, low–medium confidence):** Since CBRD-27151 (`063d84e537`, #7785), dropping a permanent file discards its buffered pages in bulk with `pgbuf_discard_pages_of_sectors()` (`page_buffer.c:3705`). That function requires that no one can fix those pages concurrently, and its pool-scan branch reads `bufptr->vpid` without the BCB mutex. A page that survives the discard (for example, one held by vacuum, a flush, or a fixer the unlocked scan misses), and whose sector is then reserved again, would hit this assertion. This ties the crash to file destroy and sector reuse, not to the FK logic.
- **Falsifier:** A stack or trace that shows page 8514 was never in the buffer before this allocation, or a reproduction on an engine without `063d84e537`.
- **Local reproduction (observed):** Worktree `CBRD-28012` (`src/` identical to `fc874e82`), `debug_gcc` (-O0), native cubrid-testkit, testcase SHA `a86a99543dc`. 78 executions of the case, all OK, about 65 minutes:
  - 41 iterations of the whole `cbrd_26659/cases` directory, fresh DB and reused DB
  - the CI shard 09 prefix (cases 1..323) in one DB
  - 30 single-file runs in a reused DB
  - 6 single-file runs, each on a fresh DB
- **Limitations:**
  - CI used an `optdebug` build, the CTP runner, and CI hardware. Locally I used -O0 with gdb attached, which changes timing.
  - Host core capture is broken: systemd-coredump rejects dumps with `Failed to parse dumpable field`, and fixing it needs root. The worker used a gdb watcher (`watch-gdb.sh`) instead.
- **Evidence:** `/home/vimkim/cubrid-repro/CBRD-28012-oos-fk-assert/` (`summary.md`, `run-log.md`, `core-bt-ci.txt`, `ci-core-bt-from-ctp-err.txt`, `ci-artifacts/`). Attempt artifacts are in `/home/vimkim/tk/f28012/a0*` (6.8 GB, kept).
- **Options for the user:**
  - (a) Repeat with an `optdebug` build and the gdb watcher.
  - (b) Review or stress-test `pgbuf_discard_pages_of_sectors` against concurrent fixers (vacuum on dropped heap or OOS files, flush, the unlocked pool scan). A stress test would drop an OOS table while vacuum is busy, then create a new table and insert OOS values at once.
  - (c) File a CBRD issue now, using the CI stack.

## Result

| Item | Value |
| --- | --- |
| PR | [CUBRID/cubrid#8895](https://github.com/CUBRID/cubrid/pull/8895) `[CBRD-28012] Pass the bestspace argument in the OOS vacuum unit tests` (draft, author vimkim) |
| Pinned head | `59128a630c51e095cbcdfc2c92d6227592c34fde` |
| Target / merge base | `develop` tip `fc874e82ad819596628c9503d260dfd7b7b0756a` = merge base (`[CBRD-28270] Place and rebalance connections by active connections (#8740)`) |
| PR diff against merge base | 1 commit, 2 files, both in `unit_tests/oos/` (`test_oos_real_vacuum_server.cpp`, `test_oos_vacuum_server.cpp`): 4 calls of `heap_alloc_new_pages` get a sixth argument `NULL` |
| Run / attempt | [46882227666](https://github.com/CUBRID/cubrid/actions/runs/46882227666) attempt 1 (all four suites) |
| Report mode | `warning` (`regression_conclusions_allowed: false`, `comparison_scope: none`) |
| Request | cubrid-ci-watch request 174 |

Analyzed scope: `test_medium`, `test_sql`, `test_shell`, and `test_sql_by_cci` (the head reported a `gha-ci: test_sql_by_cci` status, so the analysis added it).

Next action: get validated `test_sql` evidence (see [Actions](#actions)). Do not count this run as evidence that the PR causes a failure. Do not count it as evidence that the PR is safe.

## Suite states

| Suite | CI status (head) | Collection state | Verified summary | Counts (validated only) |
| --- | --- | --- | --- | --- |
| `test_medium` | SUCCESS | completed | `validated` | 975 tests, 975 passed, 0 failures |
| `test_sql` | FAILURE | `collection_failed` (integrity) | `absent` | none (raw only, see below) |
| `test_shell` | FAILURE | completed | `validated` | 3767 tests, 3735 passed, 2 failures, 0 errors, 30 skipped |
| `test_sql_by_cci` | SUCCESS | completed | `validated` | 18009 tests, 18009 passed, 0 failures |

Other checks on the head: `github-actions: Check TC PRs` is FAILURE. This analysis does not cover that check. Builds (debug, release), code-style, cppcheck, license, pr-style, and memory-monitor-check are SUCCESS.

## Evidence scope and limitations

- Collector: `cubrid-ci 0.2.0 (fd05d75dc8ab, release)`. `cubrid-ci verify` is available.
- Collection: `collect` exit 4 (trust/integrity), `verify` exit 3. Observation `20261202T154735.918703620Z-2376763-0`, finished `2026-12-02T15:47:43Z`, outcome `incomplete`.
- Evidence directory: `~/.local/share/cubrid-ci-data/github-actions/CUBRID-cubrid/pr-8895/59128a630c51e095cbcdfc2c92d6227592c34fde/`.
- Acquisition ledger: every requested shard is `retained` (medium 1, shell 50, sql 10, sql_by_cci 10). Binary budget: 0 of 536870912 bytes consumed.
- Engine identity: every validated shard records `build.sha = 59128a630c…`.
- Testcase revisions: SQL/medium/CCI `a86a99543dc7229ca87a15f5df9ffbdf9b19cd22` (branch `tc/pr-8895`); shell `269979a2b8aa511d3949c62e4abc0098fdd8bba3`. Both shell testcase objects exist in the local `cubrid-testcases-private-ex` repository.
- Structured diagnostic (`test_sql`, kind `integrity`, `identity_or_integrity`): "shard 01 JUnit omits 19 testcases that summary_info reports (summary_info 3562/0/0, JUnit 3543/0/0 passed/failed/skipped)". The 19 omitted cases are all under `sql/_05_plcsql/_01_testspec/_05_bug_fix/` (cbrd-27500, 27556, 27584, 27633, 27634, 27742, 27927). The diagnostic reports 0 failures on both sides for shard 01.

## Validated failures (`test_shell`)

These two failures come from a validated suite summary. Because the whole observation is incomplete, the PR-relation column records the evidence, not a final attribution.

| # | Testcase | Shard | Observed signature | Baseline | `cubrid-tcr` | Chronicle history |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `shell/_06_issues/_26_2h/cbrd_27139/cases/cbrd_27139.sh` | 41 | Every case: `no CASE line in the gdb output … Function "qo_plan_cmp" not defined. Breakpoint 1 (qo_plan_cmp) pending.` | uncomparable (baseline unavailable) | `no_match` (no rule) | `SEEN_BEFORE`: 50 FAIL, 0 PASS, first 2026-12-02T05:05Z, on many different PRs and engines |
| 2 | `shell/_40_guava/cbrd_28270/cases/cbrd_28270.sh` | 15 | Cases 1–9 OK. Case 10 NOK: `S2: in none of 5 rounds did the busy sessions attach uneven: (10 10 10 10) (10 10 10 10) (10 10 10 10) (10 10 9 10) (10 9 10 11)` | uncomparable (baseline unavailable) | `no_match` (no rule) | `UNKNOWN_HISTORY`: 4 earlier PASS (PR 8740), this run is the first FAIL |

Head counts: 2 failures, 0 errors. Shared with base: 0. Additional on head: 0. Uncomparable: 2. Base-only: not assessed.

### Failure 1: cbrd_27139 (gdb cannot resolve `qo_plan_cmp`)

- **Observed:** The testcase was added in tc commit `3850df5d3` (2026-12-02 13:10 KST, `[CBRD-27139] Add shell testcase for the cost tie of qo_plan_cmp (#5205)`). The testcase sets a gdb breakpoint on `qo_plan_cmp ()` in csql and calls it. In this run, gdb reports that the function is not defined, so no case prints a CASE line. Chronicle has 50 failures of this testcase in about 11 hours across PRs 8803, 8874, 8774, 8792, 8882, 8878, 8824, … 8549, and 8895, each with a different engine SHA. It has no pass.
- **Observed:** The PR changes only `unit_tests/oos/` sources. Unit tests are built only with `UNIT_TESTS`/`UNIT_TEST_*` options (`CMakeLists.txt` at `fc874e82`), and they are separate test executables.
- **Inference:** The failure depends on the testcase and the CI build/runtime (symbol resolution in the CI binary), not on this PR. PR relation: `unlikely`. Confidence: high.
- **Unknown:** Why gdb cannot resolve the symbol in the CI image (inlined or static symbol, stripped library, or a different load path). Matching NOK text on other runs was not byte-compared in retained Chronicle evidence.
- **Falsifier:** A gha-ci run of the same testcase revision that passes on another PR after 2026-12-02, or a failure of this testcase with a different signature only on this PR.
- **Next action:** Report the testcase defect to its owner (CBRD-27139 testcase PR #5205). The registry now has signature `cbrd27139-gdb-qo-plan-cmp-undefined`. A known-issue rule is proposed below. It is not approved.

### Failure 2: cbrd_28270 (S2 precondition not reached)

- **Observed:** The testcase was added in tc commit `0c6a7c045` (2026-12-02 21:11 KST, `[CBRD-28270] Add a shell TC for placing and rebalancing connections by activity (#5150)`). The engine feature merged into develop as `fc874e82` (#8740), which is the merge base of this PR. In S2 the testcase needs a round in which the 40 busy sessions attach unevenly to the 4 workers. In 5 rounds the spreads stayed within 1, so S2 wrote a NOK. All S1 checks passed.
- **Observed:** Chronicle has 4 earlier passes on PR 8740 and no other failure.
- **Inference:** The S2 precondition is probabilistic, so a run can fail without an engine defect. The PR does not change connection placement code. PR relation: `unlikely`. Confidence: medium. Flakiness is suspected, not verified (1 failure, 4 passes, all from at most 2 days).
- **Unknown:** The develop result for this testcase at `fc874e82` (run 46915165735 was still running).
- **Falsifier:** Repeated S2 NOK on develop or on other PRs with the same precondition message, or a failure in S1 or in the rebalance checks after S2.
- **Next action:** Watch the develop run 46915165735 and other PR runs. If S2 fails again, report the testcase precondition to the CBRD-28270 owner (related: CBRD-28323).

## Unvalidated raw evidence (`test_sql`)

This section uses raw retained files that `verify` did not validate. It supports no verdict.

- `test_sql/raw/collect/verdict` = `fail`. `test_sql/raw/collect/failed.list` names one case: shard 09, `sql/_36_guava/cbrd_26659/cases/cbrd_26659_oos_fk_actions.sql`.
- The shard 09 JUnit records `error` with `core file found`. The first `insert into t_fk_parent …` (bit varying OOS key values) returns `Error:-21019` instead of `2`. The next insert into `t_fk_child` returns `Error:-922` (`ER_FK_INVALID`). All later selects return no rows. No core stack is retained.
- Chronicle: 149 earlier passes, including 40 runs on 2026-12-02 with older develop engines. This run is the first failure. `cubrid-tcr --json check --job "shard sql 09"` → `no_match`.
- The engine under test is `fc874e82` + a unit-test-only commit. This analysis did not check whether the engines of the 40 passing runs on 2026-12-02 contain `fc874e82` (#8740, connection placement, merged 2026-12-02T12:12Z).
- **Candidate (not a conclusion):** a server crash in the OOS FK path on the current develop tip, or an intermittent crash. PR relation: `unlikely` (the PR changes no code linked into the server or csql). Confidence: low until the suite is validated and a core stack is available.
- Duplicate check (`cubrid-jira-dup candidate-find`): no matching crash issue. Nearest candidates: CBRD-27801 (OOS + composite PK update, HA applylogdb assertion), CBRD-28560 (HA OOS values), CBRD-28531 (FK restrict error text). None describes a crash on insert into an FK parent with OOS keys.

## Baseline comparison

- `collect-base` exit 3; `verify` → `baseline: unavailable`.
- Pinned identities: head `59128a630c…`, target `develop` tip `fc874e82ad…`, merge base `fc874e82ad…` (resolved with `git merge-base --all`, observed `2026-12-02T15:48:02Z`).
- Discovery: `exact_commit_links` (all paginated exact-commit statuses and check runs; no repository-wide scan). Selected run 46915165735. All four suites were `running` at observation. A read-only status check after collection showed `test_medium` SUCCESS and the other three still pending. That status is context only, not a baseline.
- Comparison: not done. Every head failure is `uncomparable`.

## Testcase history (Chronicle)

- `cubrid-tcc 0.3.0`. Run 46882227666 was synced once for `test_shell` and once for `test_sql` (`--revisit-limit 0`).
- Query: `cubrid-tcc history <case> --suite <suite> --json`.
- Selected occurrences: cbrd_27139 id 206189 (shard 41), cbrd_28270 id 206163 (shard 15), cbrd_26659_oos_fk_actions id 206207 (shard 09). Each records engine `59128a630c…` and the testcase SHA listed above.
- Gap: `cubrid-tcr` reports `sync_hint` `--missing --since 2026-11-19T06:08:07Z --until 2026-11-25T01:56:09Z` for shell and sql. That window was not synced. It does not affect the two new testcases (added 2026-12-02). It can hide older results for `cbrd_26659_oos_fk_actions.sql`.
- `test_sql_by_cci` history: not needed (no failures).

## Registry writes (`cubrid-tcr 0.2.1`)

- `signature add shell/_06_issues/_26_2h/cbrd_27139/cases/cbrd_27139.sh --suite test_shell --id cbrd27139-gdb-qo-plan-cmp-undefined --text 'Function "qo_plan_cmp" not defined'`, then `check --ci-attempt … --record` recorded it for this run.
- `note` on cbrd_27139 (test_shell): systematic failure since the testcase was added; independent of the engine.
- `note` on cbrd_28270 (test_shell): S2 precondition NOK; flakiness suspected.
- `note` on `cbrd_26659_oos_fk_actions.sql` (test_sql): first failure, core found, unvalidated suite.

Proposed rule (dry run only; needs your approval and preferably a JIRA issue):

```text
cubrid-tcr rule add --id cbrd27139-gdb-symbol-ci \
  --signature cbrd27139-gdb-qo-plan-cmp-undefined --expires 2026-12-17 \
  --not-covered "Any cbrd_27139 NOK whose gdb output reaches the breakpoint (a CASE line exists) or reports a wrong verdict, and any server/csql crash."
```

## Actions

1. Get validated `test_sql` evidence. The integrity mismatch is in shard 01 (19 PL/CSQL cases missing from JUnit), not in the failing shard 09. Check whether the same mismatch occurs on other runs, and report it to the `cubrid-ci` owner if it is a collector parsing gap.
2. When develop run 46915165735 finishes, collect the baseline again and compare `cbrd_26659_oos_fk_actions.sql`, cbrd_27139, and cbrd_28270.
3. A `/run rerun 46882227666` can test whether the OOS FK crash repeats on the same head. It does not fix cbrd_27139, which fails on every run. Do not rerun automatically.
4. If the OOS FK crash repeats (on this head or on develop), get the core stack and open a CBRD issue.
5. Approve or reject the proposed cbrd_27139 rule, and tell the testcase owner of CBRD-27139.
6. Separately: `github-actions: Check TC PRs` is red on this head.

## Evidence files

- Head observation: `…/pr-8895/59128a630c…/observations/20261202T154735.918703620Z-2376763-0/result.json`
- Head suite summaries: `…/providers/github-actions/runs/46882227666/attempts/1/{test_medium,test_shell,test_sql_by_cci}/summary.json`
- Shell failure files: `…/test_shell/failures/{shell_06_issues_26_2h_cbrd_27139_cases_cbrd_27139_sh-a09e056b7e,shell_40_guava_cbrd_28270_cases_cbrd_28270_sh-48a72d8e6e}/{message.txt,diff.txt}`
- Raw SQL: `…/test_sql/raw/collect/{verdict,failed.list}`, `…/test_sql/raw/shards/09/linux_sql_64bit_optdebug.xml`, `…/test_sql/raw/shards/01/summary_info`
- Baseline observation: `~/.local/share/cubrid-ci-data/github-actions/CUBRID-cubrid/commits/fc874e82ad819596628c9503d260dfd7b7b0756a/observations/20261202T154918.715402614Z-2391996-0` (run 46915165735, all suites running)
