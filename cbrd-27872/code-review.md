# CBRD-27872 PR #9299 code review (0aaeeb19cf)

- PR: https://github.com/CUBRID/cubrid/pull/9299 (vimkim, `CBRD-27872` → `develop`, draft), "[CBRD-27872] Bound the OOS empty-page check after a restart"
- Head: `0aaeeb19cf1898fae88a16410a9f04c285be4f0a`
- Base and merge base: `20414a2d097b48f6e5f44f6f626d7a140330d702`
- Comparison: `git diff 20414a2d097b48f6e5f44f6f626d7a140330d702 0aaeeb19cf1898fae88a16410a9f04c285be4f0a`. 3 files, +815/-183. Patch SHA-256 `c061177f520af72e16f43c2a2ec678222e397f942fa645b0595112c935cbaa16`.
- Shell TC: [cubrid-testcases-private-ex#5909](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/5909) at `301d2fab4cebeb28497ef4de51be67430ad4adbb`, 1 file, +200 (`shell/_40_guava/cbrd_27872/cases/cbrd_27872.sh`).
- SQL TC: [cubrid-testcases#5163](https://github.com/CUBRID/cubrid-testcases/pull/5163) at `d38461a80d17c2e3fe881bff69c38e0b2d1e2543`, no changed file.
- Spec: [OOS-ADR-0012](https://github.com/vimkim/cubrid-oos-context/blob/main/docs/adr/0012-bound-the-growth-lap-per-growth.md) (cubrid-oos-context `c31e8f5105`), which amends ADR-0009 and ADR-0011.
- Gate: cubrid-pr-flow review attempt 1, 2026-12-17
- Coverage: [code-review-coverage.md](code-review-coverage.md)

## Goal and result

The PR changes how an OOS file finds empty pages after a restart. Before, the first growth of an unknown file read every data page of the file under the growth lock. Now each growth checks at most 512 pages (`OOS_RECLAIM_LAP_BUDGET`), and the next growth resumes where the last one stopped. The file is marked known again only after a lap has covered the whole file and the set lost no page during that lap. The state is in memory only: no log record, page format, parameter, or SQL behavior changes.

The review asked whether the bounded, resumed lap keeps the ADR-0012 invariant: a known file never has an empty page that the emptied-page set does not hold, and the extra allocations stay inside the stated allowance.

## Verdict

**No confirmed findings** (`no-confirmed-findings`). Blocking count: 0. Follow-up review required: no.

- **The engine change holds its invariant.** Two reviewers on different models answered the shared question independently. Both traced every path that can lose a page and found that `unknown` is cleared only after a full lap and only when `lost_page` is still false. Each also ran an independent probe of the lap logic. One copies the production loop verbatim. The other ports it and runs mutants. The coordinator replayed both: 0 violations, and the three mutants (ignore `lost_page`, drop the refused-page re-add, never wrap) were each caught.
- **The new unit tests pass and discriminate.** `test_oos_growth_sweep` (38 cases, 10 new) passed on the pinned debug unit build. Eight of the ten new tests fail on the base whole-file lap. The other two catch a specific mutation of the new code.
- **The shell TC follows the rulebook and takes the bug path.** `cubrid-tc-rules-check` passed on both TC repos. Reading the TC found no breach. Its first verdict fails on the base build: the TC PR reports 3,068 page fetches there.
- **Eight P3 items do not block.** Five are engine or unit-test notes and three are TC notes, listed under [Minor findings](#minor-findings).

## Confirmed findings

None.

## Minor findings

None of these blocks the PR. Each one has a concrete but small consequence, or is hardening or cleanup.

| ID | Area | Finding | Suggested action |
| --- | --- | --- | --- |
| LC-1 | `oos_reclaim_lap` write-back (`src/storage/oos_file.cpp:2292-2303`) | If the file's state entry were erased and re-created between the lap read and the write-back, a completed step could clear `unknown` on the fresh entry. That entry no longer holds the pages the lap handed over. The base lap could only set `unknown` back to true, so this window is new. Production cannot reach it: the only eraser, `oos_reclaim_forget_file`, runs from `oos_remove_file` ← `xheap_destroy` / `xheap_destroy_newly_created`, under an exclusive class lock that excludes DML growth of the same file. | Optional hardening: write back only when the entry still has `sweep_in_progress` set (a fresh entry has it false), or add a generation counter. |
| ST-1 | `oos_reclaim_lap_step` refused-page branch (`oos_file.cpp:2229-2234`) | When the set refused an empty page and the step's take returns `SKIPPED` (the page was refilled, retyped, or is gone), the branch still calls `oos_reclaim_add_emptied`. If the set is still full, `lost_page` is set and the episode repeats once more than needed. If the set has drained, a non-empty page enters it and the next check drops it. This is conservative and never unsafe. | Re-add only on `OOS_REUSE_BUSY`, or when the page was proven empty. |
| ST-2 | `oos_Reclaim_lap_budget` (unit-test builds only) | The step reads it without `bestspace_mutex`, while the setter writes it under the mutex. The header requires "call while no growth runs", and every caller obeys it. | Read it once into a local at step entry, or make it atomic under `CUBRID_UNIT_TEST_ENABLED`. |
| ST-3 | `RestartLapWithNoFreePageExpandsOnce` (`unit_tests/oos/test_oos_growth_sweep.cpp:1137-1189`) | ADR-0012 decision 7 asks for two things. The test should state the expansion size `max(1, floor(sectors/100))`; it hard-codes `sectors_full + 1`, which matches only for a file under 200 sectors. And a later refill of the same size, after the episode with no restart, must add no sector; the unit test never runs that second refill. The shell TC's verdicts 4 and 5 do cover that property. | Add the post-episode refill and derive the expansion size from the ADR formula. |
| ST-5 | Test comment (`test_oos_growth_sweep.cpp:1365`) | "the pages added after it lie behind that position": the added pages are after the lap's end in VPID order, and the next assertion checks `OID_GT`, so "behind" reads backwards. | Reword to "after that position". |
| T-1 | Shell TC verdict 5 (`cbrd_27872.sh:182`) | The sector check uses a range (`first_sectors` to `first_sectors + expansion`). Its reason is in description item 5 but not in a comment next to the check. The other two range checks carry an inline reason (lines 144 and 165). | Add a one-line comment above line 182 that gives the reason: the file may have had no free page at the restart, so one expansion is allowed. |
| T-2 | Shell TC description block (`cbrd_27872.sh:11-26`) | The setup line numbers "scenarios" 1 to 3, as the code comments do, while the list numbers six items and calls them "steps". The items do match verdicts 1 to 6 in order. Only the wording is mixed. | Use one numbering, for example "verdict N", in the block and in the code comments. |
| T-3 | Shell TC payload (`cbrd_27872.sh:101,118-119,137`) | Values are built with `REPEAT(LPAD(HEX(id), 8, '0'), 2500)`, a compressible pattern. The TC does check OOS placement (it aborts unless `Oos_num_user_pages >= 3000`), so it is correct as written. A later change to compression or the OOS threshold would turn that into an abort rather than a silent pass. | No change required. A less compressible value would make the TC independent of compression. |

## Safety facts and effects outside the diff

| Behavior | Safety fact | Source (head) | Owner | Evidence |
| --- | --- | --- | --- | --- |
| `unknown` is cleared only when no empty page can be missing from the set | (1) The clear is gated on `completed && !lost_page`, read live under `bestspace_mutex`. (2) Every loss (set full, `bad_alloc`, refused page not taken, busy page with a full set, recovery with no VFID, `check_emptied` `bad_alloc`) goes through `oos_reclaim_mark_unknown_locked`, which sets both flags under the same mutex. (3) `lost_page` resets only at lap start, and that lap then visits every page that existed before it started. | `oos_file.cpp:1522-1528, 1555-1569, 1608-1619, 2051, 2213, 2229-2234, 2275-2277, 2296-2301` | both reviewers (shared question) | Level 3 source argument. Level 4 for the loop and state logic: the verbatim-fragment probe (2,000 replayed runs, 0 wrong clears) and the ported model (5,000 replayed runs, 0 violations; mutants caught). |
| The lap visits every page once, across resumption, wrap, header skip, budget break, take, and error | Sector order (`disk_compare_vsids`, volid then sectid) matches `VPID_LT` order. `oos_next_data_page` returns the smallest allocated page after `position`. `position` moves only forward, except for the single wrap to NULL. Completion is checked before the budget break. An error or budget break leaves `position` before the unfinished page. | `oos_file.cpp:2088-2110, 2156-2242`; `disk_manager.c:6973` | lap-correctness | Level 4 (logic): the verbatim probe covers 1-3 volumes, shuffled sectors, gone origin and position pages, pages added before or after `position`, and edge cases (header-only file, no sectors, budget equal to the page count). |
| One stepper per file | `oos_reclaim_lap` is reached only from `oos_grow_into_existing_page`, which runs only when `oos_reclaim_claim_growth` returned `claimed`. A grower without the lock skips straight to `file_alloc`. | `oos_file.cpp:4055-4058` | lap-correctness | Level 3 |
| Lock order unchanged | The step takes a READ latch, then `bestspace_mutex`. The base lap and the delete path use the same order. `file_get_all_data_sectors` fixes the file header unconditionally under the growth lock with no data latch held, as before. | `oos_file.cpp:2196-2216, 2134` | lap-correctness | Level 3 |
| Allowance: at most `ceil(P/N)` extra pages per episode, and one expansion up to about 16M pages | `file_perm_alloc` expands only when no free page is left. The expansion size is clamp(1% of sectors, 1 sector, min(1024 sectors, header partial capacity of about 500 entries)). With N = 512, `ceil(P/512)` fits one expansion for P up to about 16.4M pages. | `file_manager.c:4698-4705, 5239-5246, 3664-3672`; `oos_file.cpp:1236-1238` | storage-tests | Level 3. The numbers are computed from code, not observed. |
| Cost per growth is bounded except for the sector table | Each step checks at most 512 pages (busy and gone pages count, the header page does not). It re-collects and sorts the sector table, at O(P/64) per step, so the total per episode is quadratic in P. ADR-0012 consequence 2 states this. | `oos_file.cpp:2133-2155, 2186-2189` | storage-tests | Level 2-3 model. The PR's 600/604 first-INSERT fetches match 512 + header, ftab, and the INSERT's own fixes. |
| No recovery or HA effect | No log record, page format, or replication change. The lap state is an in-memory hint: a crash or restart discards it, and the boot rule marks every file unknown, so recovery reads nothing new. | diff scope | coordinator | Level 2. A crash during an episode was not run; by construction it only starts a new episode. |
| Error propagation | `ER_INTERRUPTED` from the READ fix propagates and keeps the lap's progress. The collector is freed on every return path. New STL calls that can throw are inside `try/catch (std::bad_alloc &)`. | `oos_file.cpp:1688-1730, 2133-2147, 1535-1569` | both | Level 3. The unit test `InterruptDuringBudgetedLapKeepsProgress` passed. |

## Coverage and verification

Coverage is complete for the three changed engine paths and both TC PRs. See [code-review-coverage.md](code-review-coverage.md).

Two reviewers were asked the same question independently: "Can `oos_reclaim_lap` clear `unknown` while an empty, allocated OOS data page exists that is neither in the emptied set nor guaranteed to be reported to it later?"

- **lap-correctness (Opus):** No. The only exception is the erase-and-re-create window of LC-1, which production cannot reach.
- **storage-tests (Sonnet):** No. It gave the same safety facts with its own line references.

Checks run (the artifact paths are in the local review run directory and are not published; the essential results are given inline):

| Check | Revision and configuration | Result | Artifact |
| --- | --- | --- | --- |
| `direnv exec . just configure-build-and-install` (preset `debug_gcc_unit`) | engine `0aaeeb19cf` | passed (exit 0) | `evidence/build.log` |
| `ctest -R '^test_oos_growth_sweep$' --output-on-failure --no-tests=error` (with the `oos_setup_db` fixture) | engine `0aaeeb19cf`, debug_gcc_unit | passed: 3/3, 38 gtest cases | `evidence/ctest-growth-sweep.log`, `evidence/growth-sweep-list.txt` |
| `ctest --output-on-failure --no-tests=error` (all 100 tests) | engine `0aaeeb19cf`, debug_gcc_unit | 99/100 passed. `test_oos_vacuum_server` failed at `test_oos_vacuum_server.cpp:362` (expected -1396, got -1) in `heap_recdes_get_oos_refs` (`heap_file.c`), which this PR does not change. It matches the PR body and open [CBRD-29089](https://jira.cubrid.org/browse/CBRD-29089). Not attributed to this PR. | `evidence/ctest-all.log` |
| `bash run.sh 2000`: lap-correctness probe of verbatim head fragments | g++ C++17, head fragments re-extracted and checked against HEAD | passed: 2×2,000 runs, 0 violations, 0 wrong clears, 0 nonterminating | `evidence/replay/replay-lap-probe.txt` |
| storage-tests lap model and three mutants, 5,000 runs each | g++ -O1 with ASan | model 0 violations (exit 0). Each mutant was caught: ignoring `lost_page` 2,422,132 violations, dropping the re-add 426, never wrapping 3,286,695. | `evidence/replay/replay-model.txt` |
| `cubrid-tc-rules-check --repo <cubrid-testcases> --pr 9299 --base origin/develop --fetch` | `tc/pr-9299` `d38461a80d` vs merge base `7c75ff2803` | PASS: 0 errors, 0 warnings, 0 TC files | `tc/tc-rules-check.txt` |
| `cubrid-tc-rules-check --repo <cubrid-testcases-private-ex> --pr 9299 --base origin/develop --fetch` | `tc/pr-9299` `301d2fab4c` vs merge base `2f98feb732` | PASS: 0 errors, 0 warnings, 1 TC file checked | `tc/tc-rules-check.txt` |

The checker output, verbatim:

```text
=== cubrid-testcases (/home/vimkim/gh/cubrid-testcases/develop)
$ cubrid-tc-rules-check --repo /home/vimkim/gh/cubrid-testcases/develop --pr 9299 --base origin/develop --fetch
cubrid-tc-rules-check origin/tc/pr-9299 (d38461a80d) vs origin/develop (merge-base 7c75ff2803)
PASS: 0 error(s), 0 warning(s), 0 waived, 0 TC file(s) checked, 0 skipped
Format only: label truth, the bug path, placement, and known wrong results need a reviewer.
exit=0
=== cubrid-testcases-private-ex (/home/vimkim/gh/cubrid-testcases-private-ex/tc-pr-9299)
$ cubrid-tc-rules-check --repo /home/vimkim/gh/cubrid-testcases-private-ex/tc-pr-9299 --pr 9299 --base origin/develop --fetch
cubrid-tc-rules-check origin/tc/pr-9299 (301d2fab4c) vs origin/develop (merge-base 2f98feb732)
PASS: 0 error(s), 0 warning(s), 1 TC file(s) checked, 0 skipped
Format only: label truth, the bug path, placement, and known wrong results need a reviewer.
exit=0
```

Not run:

- **The shell TC itself.** The TC PR reports these results: base `71fa3bcf84` release NOK (3,068 fetches); fix release OK 6/6 (580); fix debug OK 6/6 (586). A focused testkit run would be the next check if the TC changes.
- **Files above about 80,000 pages, cold-disk reads, a crash during an episode, and HA.** The PR and ADR-0012 state these limits too.

### Shell TC review against the rulebook

I read `AGENTS.md`, `shell/AGENTS.md`, `shell/rules/test-perspectives.md`, and `shell/rules/writing-rules.md` of `cubrid-testcases-private-ex` at `301d2fab4c` before judging.

| Point | Judgment |
| --- | --- |
| Placement | Correct. CBRD-27872 is a Sub-task (not Correct Error) with Planned Version `guava` and no code-name Fix Version, so the TC goes under `_40_guava/`. Its parent, CBRD-26583, has no TC directory to extend, and its siblings (for example `cbrd_27781`) sit at the top level. |
| File split and SQL place | One flow TC: its SQL runs between server restarts, `diagdb`, and vacuum waits, and the SQL is in heredocs. `t1_insert.sql` is written at run time with `echo` in a loop rather than with a heredoc. The rule's subject is a run-time input instead of a committed one, so this is not a breach. Same judgment as the CBRD-28820 review. |
| Description block versus verdicts | Items 1-6 match verdicts 1-6 in order, and each item's claim matches its check and its `write_nok` message. Item 1's "more than 3000 without the fix" matches the base run (3,068). Only the scenario/step wording is mixed (T-2). |
| Bug path | Verdict 1 requires 512 to 1,024 fetches for the first INSERT into a 3,000-page file with no empty page, and the base whole-file lap exceeds the upper bound. Verdict 2 shows the lap finishes and stops: the eighth INSERT fetches fewer than 512 pages after `ceil(3008/512) = 6` steps. Verdicts 3-5 are positive controls showing that pre-restart empty pages are still reused, within ADR-0012's page and one-expansion allowance. |
| Range checks | Every range has a reason: lines 35-36 and 144 for the fetch counts, which differ by build (release 580, debug 586) so `-eq` is impossible; line 165 for the page count; and description item 5 for the sector count (T-1 asks for an inline comment). |
| States versus resource use | The fetch counts are this session's `SHOW EXEC STATISTICS` counters, which other machine load does not change. They are the bug-path evidence that test-perspectives requires. Not a timing or `shell_perf` check. |
| Setup check, abort path, waits, cleanup | Setup aborts unless both OOS files hold at least 3,000 pages, which proves OOS placement. The abort path is `write_nok` → cleanup → `finish` → `exit 1`. Vacuum is awaited with `wait_until 180` on a function, with no fixed `sleep`. Cleanup stops the server, runs `deletedb </dev/null`, removes files, then calls `finish`. Heredocs are quoted. No `exit` at the end. Every `write_nok` carries a message or a log. |
| Before and after the fix | The TC PR states base NOK, release OK 6/6, and debug OK 6/6, and its title follows the rule. |
| Known wrong results | None in the TC. |

## Unverified risks and dropped candidates

There is no material unverified risk.

- **LC-1** is unreachable in production, as argued from source at level 3. No runtime probe exists, because forcing it would need test hooks that erase the entry in the middle of a step.
- **ST-4 (storage-tests, flaky risk):** `RestartLapIsBoundedPerGrowth` assumes that pages added during the episode lie after the lap position. It passed in the coordinator run. It stays as a low-probability note; no failure was observed.

Dropped or rejected candidates:

| Reviewer | Candidate | Disposition |
| --- | --- | --- |
| lap-correctness | Two steppers at once; write-back overwriting a concurrent loss; `bad_alloc` creating the entry mid-lap; `is_gone` misclassifying an allocated page | Disproven from source: growth-lock gate, live read of `lost_page`, an existing entry implies no allocation, and `ER_PB_BAD_PAGEID` comes only from `PAGE_UNKNOWN` |
| lap-correctness | `file_collect_data_sectors` turns a table-walk error into `ER_FAILED` and can hide `ER_INTERRUPTED` | Pre-existing; the base lap behaved the same. Not attributed to this PR. |
| storage-tests | Collector leak; persistent-error loop; header default argument ODR; compressible unit-test payload | Disproven. The unit tests call `oos_insert` directly, and `oos_file.cpp` has no compression path. |
| storage-tests | `oos_stats_sync_bestspace` builds a vector of all P page ids per growth | Pre-existing O(P) allocation outside the lap. Not attributed to this PR. |
| coordinator | `t1_insert.sql` built with `echo`, not a heredoc | Rejected as a breach (see the TC review table). |

Pre-existing, unrelated: the `test_oos_vacuum_server` failure (CBRD-29089).

## Budget accounting

- **Mode:** bounded, with no absolute budget from the user. No hard cap was enforced; per-reviewer targets were prompts only.
- **Agents:** 2 reviewers plus the coordinator. No retries, no continuation agents, no extra specialists.
  - lap-correctness (Opus, effort xhigh): about 193k subagent tokens, 49 tool uses, 21 minutes.
  - storage-tests (Sonnet, effort xhigh): about 250k subagent tokens, 47 tool uses, 14 minutes.
  - These are the harness's reported totals, not a cap.
- **Coordinator:** usage unknown. It covered the build, ctest, replays, TC review, adjudication, and publication.
- **Targets:** the targets of about 60 tool calls per reviewer were met by both reviewers.
- **Roles not seated:** recovery and HA were not seated separately. The change is in-memory hint state with no log or replication effect, so the coordinator recorded that reason instead.

## Follow-up

Follow-up review required: **no**. The minor items are optional. A new head needs only a check of the changed lines, plus a rerun of `test_oos_growth_sweep`.
