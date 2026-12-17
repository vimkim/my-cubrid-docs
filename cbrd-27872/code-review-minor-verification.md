# CBRD-27872 PR #9299 code review: minor-fix verification (a8f20c1961)

- PR: https://github.com/CUBRID/cubrid/pull/9299 (vimkim, `CBRD-27872` → `develop`, draft), "[CBRD-27872] Bound the OOS empty-page check after a restart"
- Head: `a8f20c1961443f7560ccf70ce55b1875911a8e40`
- Base and merge base: `20414a2d097b48f6e5f44f6f626d7a140330d702`
- Previous review: [code-review.md](code-review.md), at head `0aaeeb19cf1898fae88a16410a9f04c285be4f0a`. It found no defect and listed 8 minor items. That snapshot is kept as it was.
- Comparison reviewed in this round: `git diff 0aaeeb19cf1898fae88a16410a9f04c285be4f0a a8f20c1961443f7560ccf70ce55b1875911a8e40`. 2 files, +30/-12. Patch SHA-256 `90fea79d1aaa8bce6548bb1ffd49f866783b388a1b55d17f5c6e7be32fb7f183`.
- Full PR diff at this head, for context: `git diff 20414a2d09… a8f20c1961…`. 3 files, +833/-183. SHA-256 `643438eb12a5107183d6aca68bb8f8dc7ab5477bf181075a8cd736042f387bd7`.
- Shell TC [cubrid-testcases-private-ex#5909](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/5909): head moved from `301d2fab4c` to `88d560a53430b3ffc874551edf6fda4f520ef52e` (1 commit, +12/-10). The SQL TC [cubrid-testcases#5163](https://github.com/CUBRID/cubrid-testcases/pull/5163) did not move (`d38461a80d`).
- Spec: [OOS-ADR-0012](https://github.com/vimkim/cubrid-oos-context/blob/main/docs/adr/0012-bound-the-growth-lap-per-growth.md)
- Gate: cubrid-pr-flow, Option-A minor-fix verification round, 2026-12-17

## Goal and result

Commit `a8f20c1961` addresses the minor items of the previous review. This round checks that the commit adds no new P0, P1 or P2 defect. It does not reopen style points outside the commit.

**Verdict: no confirmed findings** (`no-confirmed-findings`). Blocking count: 0. Follow-up review required: **no**.

- The commit fixes or narrows LC-1, ST-1, ST-2, ST-3 and ST-5 in the engine and unit test. The TC commit fixes T-1 and T-2.
- Two reviewers on different models answered the shared question independently: "Can the BUSY-only re-add or the `sweep_in_progress` write-back gate leave an empty page outside the emptied-page set while the file is marked known?" Both answered no and traced every path.
- `test_oos_growth_sweep` passed all 38 cases on the installed head build (debug unit preset), including the changed `RestartLapWithNoFreePageExpandsOnce`.
- Four new P3 notes, listed below. None of them blocks the PR.

## Status of the previous minor items

| ID | Previous item | Change in this round | Status |
| --- | --- | --- | --- |
| LC-1 | A lap write-back could clear `unknown` on an erased and re-created entry. | `oos_reclaim_lap` writes back only while the entry has `sweep_in_progress` set (`oos_file.cpp:2294-2296`). | Narrowed. One theoretical case remains, see F1. Production cannot reach it. |
| ST-1 | A refused page was re-added on `SKIPPED` as well as `BUSY`. | Re-added only on `OOS_REUSE_BUSY` (`oos_file.cpp:2228`). | Fixed |
| ST-2 | The unit-test lap budget was read without the mutex. | `std::atomic<int>` under `CUBRID_UNIT_TEST_ENABLED`, and the setter takes no mutex (`oos_file.cpp:1496, 6431-6436`). Production builds keep `static const int`. | Fixed |
| ST-3 | The test hard-coded the expansion size and had no refill after the episode. | `expansion = std::max (1, sectors_full / 100)`, plus a refill loop after the episode (`test_oos_growth_sweep.cpp:1226, 1255-1269`). | Fixed. P3 notes T1 to T3 cover the new assertions. |
| ST-5 | Test comment "lie behind that position". | Changed to "come after that position" (`test_oos_growth_sweep.cpp:1384`). | Fixed |
| T-1 | Shell TC verdict 5 range check had no inline reason. | Comment added: "step 5, a range: the file can have no free page at the restart of step 3…". | Fixed (TC `88d560a534`) |
| T-2 | Mixed "scenario" and "step" numbering. | Uses "step N" throughout; "step 6" added for the value check. | Fixed (TC `88d560a534`) |
| T-3 | Compressible payload. | No change. The previous review required none. | Unchanged, as accepted |

ST-4 is not listed: the previous report did not raise it as a minor item.

## Confirmed findings

None.

## Minor findings (non-blocking, P3)

| ID | Location | Finding | Suggested action |
| --- | --- | --- | --- |
| F1 | `oos_reclaim_lap` comment, `src/storage/oos_file.cpp:2294-2295`, and the commit message | "An entry … erased and created again … cannot become known" holds only if no other grower claims the re-created entry first. Suppose grower B claims the file after the erase: its claim creates an entry with `sweep_in_progress = true` and `lost_page = false`. Grower A, which was mid-step, then passes the gate and writes its completed lap into B's entry. A's release would also clear B's lock. The cost would be leaked empty pages until the next restart, not corruption. This needs an erase while a grower holds the lock. The only erasers are `oos_reclaim_forget_file` (DROP, under an exclusive class lock) and `oos_reclaim_clear_all_states` (shutdown and tests), so production cannot reach it. The case existed before this commit, and the old ungated write-back was strictly weaker. | Optional: reword the comment to "relies on no erase while a grower holds the lock", or record a per-entry generation at claim and compare it at write-back and release. |
| T1 | `test_oos_growth_sweep.cpp:1267` | `EXPECT_EQ (refill.steps, 0) << "the file is unknown again after the episode"` cannot detect an unknown file. A refill takes its page from the set (`oos_reclaim_check_emptied` runs before `oos_reclaim_lap`, `oos_file.cpp:3986`), and `reclaim_growth_laps` counts only lap steps (`:2286`). So `steps == 0` holds whether the file is known or not. Known state is already proven by the end condition of `grow_until_known` (`:1103`). | Reword the message, or drop the assertion. |
| T2 | `test_oos_growth_sweep.cpp:1269` | The final sector check cannot fail on its own. After the episode, the 64-page expansion sector still has free pages, so three more allocations add no sector. The real check is `EXPECT_FALSE (refill.allocated)`. This is a source estimate, not measured. | Optional: fill the reserved sector first if the sector check should stand on its own. |
| T3 | `test_oos_growth_sweep.cpp:1262` | The loop bound `emptied.size ()` assumes it equals the number of re-emptied pages. That holds only when the earlier `is_page_reused` checks pass. Otherwise the loop adds a cascading failure on top of the real one. Also, nothing explains why `expansion` is 1 here (`sectors_full == 2`). | Use `growths.size () - count_allocated (growths)`, and add a one-line comment on the expansion value. |

## Safety facts and effects outside the diff

| Behavior | Safety fact | Source (head) | Evidence |
| --- | --- | --- | --- |
| The write-back gate never skips the lock holder in production | `oos_reclaim_lap` is reached only from `oos_grow_into_existing_page`, which `oos_grow` calls only when `claimed` is true. The claim sets `sweep_in_progress`. Only the owner's `scope_exit` release clears it, after the lap returns. | `oos_file.cpp:1951-1954, 4013, 4046-4059, 1511, 1990` | Level 3, two reviewers independently |
| A skipped write-back cannot make a file known | Only `:2300-2303` clears `unknown` from a lap, inside the gate. A skip leaves `unknown`, `lap` and `lost_page` as they were, so the only cost is the lost lap progress. | `oos_file.cpp:2289-2303` | Level 3 |
| BUSY-only re-add loses no empty page | `oos_try_reuse_page` returns `SKIPPED` in these cases: the header page (the lap skips it before this point), a deallocated page (OOS never deallocates data pages of a live file, and reallocating one to the same file needs the growth lock this grower holds), a stale or foreign page (proven under the WRITE latch), or a page with records. Errors return before `lap.position` advances, so the page is checked again. A refilled page that is emptied later is re-added under its latch by delete, an insert error path, or undo. If the set is full, the file is marked unknown instead, which sets `lost_page`. | `oos_file.cpp:1827-1847, 2172, 2216-2235, 2514, 3104, 4565, 5584, 486, 1522-1528, 1555-1565` | Level 3, two reviewers independently. Level 4 for the unit-test scenarios that passed. |
| The atomic budget is correct and compiles in every build | `<atomic>` is included under the same macro. The only read is `:2181` (implicit load) and the only write is `:6435` (store), with no read-modify-write. The mutex never covered the reader. Production builds use `static const int`, which this commit did not change. `oos_file.cpp` is built by `cubrid/` and `sa/` only. | `oos_file.cpp:20-22, 1495-1499, 2181, 6431-6436` | Level 2-3. The debug unit build compiled and ran. The release build was not compiled in this round. |
| The test's expansion formula matches the file manager | `oos_create_file` sets ratio 0.01, a minimum of 1 sector and a maximum of 1024. `file_perm_expand` computes `(int)((float) n_sector_total * 0.01f)` and clamps it. This equals `max(1, sectors/100)` for every n ≤ 2,000,000 before the clamps (numeric check). ADR-0012 decision 7 states the same formula. | `oos_file.cpp:1231-1238`; `file_manager.c:3557, 4698-4705` | Level 3 |
| No recovery, log, page-format or HA effect | The commit changes only in-memory hint handling and a unit-test-only variable. | diff scope | Level 2 |

## Coverage and verification

- Coverage: [code-review-minor-verification-coverage.md](code-review-minor-verification-coverage.md)
- Every hunk of the incremental diff has an owner, and so do its callers and lifecycle sites. The shell TC delta is comment and message text only, and the coordinator read it in full.
- Checks run:
  - **Build:** `ninja -C build_preset_debug_gcc_unit -j 16 test_oos_growth_sweep` at `a8f20c1961`, exit 0. Then `ninja … install` into the worktree's own prefix (`~/.cub/install/CBRD-27872-pr-9299/debug_gcc_unit`), under `cubrid-build-coordinator.sh installation-use`.
  - **Unit test:** `ctest --test-dir build_preset_debug_gcc_unit -R '^test_oos_growth_sweep$' --output-on-failure --verbose`, run through `cubrid-worktree-env-exec` and the build coordinator. Exit 0. All 3 ctest entries passed (fixture setup, the test, cleanup), and all 38 gtest cases passed, including `RestartLapWithNoFreePageExpandsOnce` (144 ms).
  - A first ctest attempt without the worktree environment failed with "$CUBRID is not set". That was an environment error, not a test result.
- Not run in this round:
  - a release build of `oos_file.cpp` (the `static const int` branch did not change)
  - the full ctest suite
  - the shell TC (only comments and messages changed)
  - `cubrid-tc-rules-check` on TC `88d560a534`
  - an attribution run of the base for the BUSY-only change (no candidate defect called for one)

## Unverified risks and dropped candidates

- Unverified risks: none of material impact. F1 is a theoretical case that production cannot reach. It is kept as a P3 note.
- Dropped candidates:
  - concurrency-recovery reviewer: 4 hypotheses rejected.
    - GONE or STALE pages no longer re-added: they are not data pages of this file.
    - A non-empty SKIPPED page emptied later: every emptying site re-adds it.
    - The gate blocking a legitimate write-back: only the owner clears its own flag.
    - The setter needing the mutex: a single scalar with no read-modify-write.
  - systems-tests reviewer: 6 hypotheses rejected.
    - A compile or ODR break.
    - A hidden reliance on the setter's mutex or its assert.
    - The BUSY-only change dropping a possibly-empty page.
    - The gate skipping a legitimate lock holder.
    - The expansion formula flaking on rounding or clamps.
    - The comment change misdescribing the test.
- Documentation drift (not a finding): the header of `oos_reclaim_lap_step` (`:2116-2119`) still says "Pages the step finds busy enter the set", which matches the new behavior.

## Budget accounting

- Mode: bounded (default). No hard cap was enforced, so overshoot was possible.
- Agents: 2 reviewers. The concurrency-recovery reviewer ran on opus: about 81k tokens, 12 tool uses, about 113 s. The systems-tests reviewer ran on sonnet: about 162k tokens, 29 tool uses, about 343 s. Each target was about 25 minutes, and both were met.
- The coordinator ran the build, install, unit test, adjudication and publication. Coordinator token usage was not measured.
- Retries: 0.

## Follow-up

Follow-up review required: **no**. The P3 notes F1 and T1 to T3 are optional and can be addressed in this PR or later.
