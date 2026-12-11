# TC re-review 2: CUBRID/cubrid-testcases-private-ex#4921 (CBRD-26232) at head 985eb3859c7a

**Question:** the previous re-review ([tc-4921-rereview.md](tc-4921-rereview.md), head `0276b1d60075`, 2026-12-03) requested changes. Were its open items resolved? Do the commits since then change what the TC does? Do the answers still match the engine PR [CUBRID/cubrid#8547](https://github.com/CUBRID/cubrid/pull/8547) at its current head `ce08bee8953c`?

**Readers:** the TC PR author and the CBRD-26232 reviewers.

**Main result:** all blocking items from the two earlier reviews are resolved. The review found no defect in the TC.

- The conflict with `max_prepared_transactions` (CBRD-27240) is resolved. In all five `cbrd_26111` answers, `temp_writeback_size` now comes right after `max_prepared_transactions`. This is the order that `prm_Def` has at engine head `ce08bee8`, which already contains the merge of engine PR #8886.
- The PR now has a rulebook title and a body that explains the answer changes.
- The author declined the optional `temp_writeback_size=0` control and explained why. I accept the reason.

## Verdict and follow-up

- **Verdict:** `no-confirmed-findings`.
- **GitHub event:** `APPROVE`.
- **Follow-up review required:** no. Two optional checks remain before merge, and neither blocks it. First, run gha-ci on the current engine head: `ce08bee8` has no gha-ci run yet. Second, run `cbrd_26232` once on release, because `btree_load.c` changed in develop since the 12-02 measurement. See [Risks](#unverified-risks-non-blocking).

## Snapshot (2026-12-11 19:40 KST)

| Item | Value |
|---|---|
| TC PR | [#4921](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/4921), `develop` ← `tc/pr-8547`, `OPEN`, not draft, `MERGEABLE` / `CLEAN` |
| Head | `985eb3859c7a0fc562e9d82ed14eaa7ba4b48532` |
| Base (develop) = merge base | `1f360d9a973ce5432e17edfb8361e54f6a3a4033` |
| Previous reviewed head | `0276b1d6007508e7071381eaa37c28c614f0e0d5` (my `CHANGES_REQUESTED`, 2026-12-03) |
| Comparison | `git diff 1f360d9a973ce5432e17edfb8361e54f6a3a4033 985eb3859c7a0fc562e9d82ed14eaa7ba4b48532`: 7 files, +267/-0. SHA-256 `aabb296f21d51d01d13e025325ccede1090a9961bcbfd9160980eb75ee1b6a7a` (the same as the cubrid-review-flow `diff.patch`) |
| Commits since `0276b1d6` (first parent) | `720971bb2c` (merge of develop `7ad538923`: answer conflict resolved), `7eba20bddd`, `f0f4281ee9` and `985eb3859c` (merges of develop that the sync bot made). No commit outside a merge touches the PR's own paths |
| Engine PR | #8547 head `ce08bee8953c79f0c14be1edf2ecae3243aa9da7`, base `211e3290fba0`, `MERGEABLE`. I approved it earlier at `b68bcdac` and did not review it again here |
| Engine PR #8886 (CBRD-27240) | `MERGED` 2026-12-10 as `3521b455baf5`. `ce08bee8` is ahead of `3521b455` (`compare` status `ahead`, behind 0) |

## Delta since the previous review

The PR's own patch has the same added lines as at `0276b1d6` (`diff` of the sorted `+`/`-` lines of both patches is empty). Only the position of the `temp_writeback_size` line in the `cbrd_26111` answers changed, because develop added `max_prepared_transactions` before it.

The history of these answers is as follows:

1. At `720971bb2` the author put `temp_writeback_size` after `max_prepared_transactions`, as the previous review asked.
2. Develop TC then removed `max_prepared_transactions` for a while. At `7eba20bd` the answers end in `eager_receive_window_in_msecs` → `temp_writeback_size`. This matched engine `c06a88d6`, which had no `PRM_ID_MAX_PREPARED_TRANSACTIONS`.
3. Develop TC `1f360d9a97` (CBRD-27240, #5405) added `max_prepared_transactions` back. The merge `985eb3859c` brought it into the branch, and the answers now end in `oos_trigger_threshold` → `eager_receive_window_in_msecs` → `max_prepared_transactions` → `temp_writeback_size`.

`cbrd_26232.sh` and `bug_bts_5423.answer` are byte-identical to `0276b1d6` (`git diff 0276b1d6 985eb3859c -- <paths>` is empty).

## Status of the previous items

| ID | Item (review of 2026-12-03, head `0276b1d6`) | Status at `985eb3859c7a` | Evidence |
|---|---|---|---|
| F-1 [P2] | Five `cbrd_26111` answers conflicted with develop `54c519247` (`max_prepared_transactions`). The line order had to follow whichever engine PR (#8886 or #8547) merged first | **Resolved.** #8886 merged first (2026-12-10). #8547 `ce08bee8` puts `PRM_ID_TEMP_WRITEBACK_SIZE` after `PRM_ID_MAX_PREPARED_TRANSACTIONS` as the last entry in `prm_Def` and `enum param_id` (`PRM_LAST_ID = PRM_ID_TEMP_WRITEBACK_SIZE`). All five answers (both sections of `sc5_both`) have that order. GitHub reports the PR `MERGEABLE`/`CLEAN` | `src/base/system_parameter.c` at `ce08bee8`, lines 5881-5966 of `prm_Def`; `system_parameter.h` lines 592-607; inline reply by the author on 2026-12-03 (id 4782363894); comment on 2026-12-04 |
| R-1 | Rename the PR from the default "Draft: TC changes for PR" and explain the answer change in the body | **Resolved.** Title: `[CBRD-26232] Add a shell_perf TC: an index build does not leave most of its temporary pages dirty in the page cache, and add temp_writeback_size to the parameter answers`. The body summarizes the new TC and the reason for each answer change (server parameter `temp_writeback_size`, default 256 pages = 4.0M) | `gh pr view 4921` |
| O-1 (optional) | Measure with `temp_writeback_size=0` first on the same build, and leave the result unjudged when it is also below half | **Declined, with a reason that I accept.** The pre-fix server does not know this parameter. With the parameter at 0, the fixed server only shows whether the kernel had already cleaned the pages, and kernel writeback cannot make the fixed server fail. CI runs only the fixed code, so the control would not change the verdict | Author's comment of 2026-12-02 15:14Z |
| Earlier N-1, N-2, restart | Debug skip, EPERM / all-files-failed → not judged, restart before the index build | Still in place. The file is unchanged since `0276b1d6` | `cbrd_26232.sh` lines 64-71, 140 and 153, 203-208 |

lht1199's thread about the positive control measuring the load's temporary pages (2026-12-01) was answered by the restart in `dfb52e921`. I confirmed that in the previous review.

## Answer correctness at engine `ce08bee8`

The tail of `prm_Def` at `ce08bee8` and whether each entry appears in `paramdump`:

| `prm_Def` entry | Flags | In the dump |
|---|---|---|
| `PRM_ID_OOS_TRIGGER_THRESHOLD` | `PRM_FOR_SERVER` | yes |
| `PRM_ID_HA_ENABLE_REPLICATION_OPTION` | `... PRM_HIDDEN` | no |
| `PRM_ID_CSS_EAGER_RECEIVE_WINDOW_IN_MSECS` | `PRM_FOR_SERVER` | yes |
| `PRM_ID_PLAN_CACHE_BIND_STATS_CHECK_INTERVAL` | `PRM_FOR_CLIENT ... PRM_HIDDEN` | no |
| `PRM_ID_MAX_PREPARED_TRANSACTIONS` | `PRM_FOR_SERVER` | yes |
| `PRM_ID_TEMP_WRITEBACK_SIZE` | `PRM_FOR_SERVER \| PRM_USER_CHANGE \| PRM_SIZE_UNIT \| PRM_DIFFER_UNIT \| PRM_RELOADABLE`, default 256 pages, shown through `prm_io_pages_to_size` | yes, `4.0M` |

This matches the answer tails (`oos_trigger_threshold`, `eager_receive_window_in_msecs`, `max_prepared_transactions`, `temp_writeback_size`) and the `[S ]` section of `sc2_*`. `bug_bts_5423` dumps `paramdump -S | grep size`. None of the parameters added to develop after `auto_increment_cache_size` has `size` in its name, so `temp_writeback_size=4.0M (4.0M)` stays the last line.

## Verification

| Check | Command / source | Result |
|---|---|---|
| Patch identity | `git diff 1f360d9a…6a4033 985eb385…48532 \| sha256sum` | `aabb296f…`, equal to the staged `diff.patch` |
| Delta of the PR's own lines since `0276b1d6` | `diff` of the sorted `^[+-][^+-]` lines of `git diff 82c87f50 0276b1d6` and of the current patch | empty |
| Script unchanged | `git diff 0276b1d6 985eb3859c -- shell_perf/_40_guava/cbrd_26232 shell/_06_issues/_11_2h/bug_bts_5423` | empty |
| Engine parameter order | `gh api …/contents/src/base/system_parameter.{c,h}?ref=ce08bee8…` | order as in the table above |
| #8886 included in #8547 | `gh api repos/CUBRID/cubrid/compare/3521b455…ce08bee8` | `ahead`, behind 0 |
| Earlier CI for the same pairing logic | `cubrid-tcc history <case> --pr 8547 --since 2026-12-01` | `cbrd_26111` and `bug_bts_5423` PASS in run 47530972778 (engine `c06a88d60e7f`, TC `7eba20bddd0f`, answers without `max_prepared_transactions`, engine without it) and in run 46916089859 (engine `67730156`, TC `0276b1d6`) |
| Rulebook | `cubrid-tc-rules-check --repo <tc worktree> --branch 985eb385… --base 1f360d9a…` | PASS. All 7 files are skipped, because the rulebook covers SQL TCs only. One warning: the base has no `sql/rules/writing-rules.md` |
| Shell syntax | `bash -n cbrd_26232.sh` | OK |
| Review threads and comments | three REST endpoints (`pulls/comments`, `pulls/reviews`, `issues/comments`) | every root comment by a reviewer has an author reply. No open question is left (see above) |

I did not build or run CUBRID. The pre-fix NOK / post-fix OK numbers of `cbrd_26232` are the author's measurements (12-02: 63/63 MB pre-fix, 22/11 MB post-fix, temporary cache 63 MB).

## Unverified risks (non-blocking)

- **U-1: no gha-ci run for the current pair.** Engine `ce08bee8` with TC `985eb385` has no gha-ci run yet. `cubrid-ci status 8547` shows every gha-ci check at the head as `NOT OBSERVED`. The latest run is at `c06a88d6`. The source comparison above is decisive for the order of the answer lines. Still, a gha-ci run at `ce08bee8` before merge would confirm `cbrd_26111` and `bug_bts_5423` on the real dump. The engine check "Check TC PRs" fails only because the TC changes are not on TC develop yet. That is expected until this PR merges.
- **U-2: margin of the `cbrd_26232` positive control.** Between `c06a88d6` and `ce08bee8`, develop changed `src/storage/btree_load.c` and other paths, and that can change how much temporary data an index build writes. The 48 MB threshold had a 15 MB margin on 12-02 (63 MB). `cbrd_26232` is a `shell_perf` case, so gha-ci (debug shell) does not run it. One release run after merge, or before it, would confirm the margin. If the cache falls below 48 MB, case 1 reports NOK with the measured value. It does not pass by mistake.

## Coverage and budget

| Path | Owner | Result |
|---|---|---|
| `shell/_40_guava/cbrd_26111/cases/{sc2_both_-C,sc2_both_-S,sc2_exclude_ha,sc5,sc5_both}.answer` | coordinator | order checked against `prm_Def` at `ce08bee8`. No defect |
| `shell/_06_issues/_11_2h/bug_bts_5423/cases/bug_bts_5423.answer` | coordinator | `grep size` filter checked. No defect |
| `shell_perf/_40_guava/cbrd_26232/cases/cbrd_26232.sh` | coordinator | unchanged since the previous review, which checked it fully (cleanup, sampler, EPERM path, restart, cases 1-3). No defect |

The engine-side roles (systems, concurrency, storage, recovery, HA) do not apply. The change is answer files plus one shell script that the previous reviews already checked line by line. The only new fact to check was the parameter order. Budget mode: bounded, coordinator only, no reviewer agents, no hard cap enforced. Usage was not measured.
