# Code review: PR #8845 (CBRD-27924), minor verification at `2ce36e1707`

**Goal.** This round verifies the Option-A cleanup in `cubrid-pr-flow` for [CUBRID/cubrid#8845](https://github.com/CUBRID/cubrid/pull/8845). The previous review, [attempt 2 at `24d9de4fde`](../code-review-pr8845-24d9de4/report.md), found no confirmed defects and four non-blocking notes. This round checks that the changes since then introduce no P0–P2 regression.

**Result.** There is no regression and no confirmed defect. The PR's own change is a debug-only assert, which resolves attempt 2's optional suggestion. A `develop` merge also came in. It leaves the PR's diff unchanged apart from that assert, and it does not interact with the PR's code paths. Replays of attempt 2's F1 probe and its OOS fault-injection probe on the new head give the same results.

## Verdict

| Item | Value |
|---|---|
| Verdict | `no-confirmed-findings` |
| Confirmed findings | none (P0 0, P1 0, P2 0, P3 0) |
| Blocking | 0 |
| Follow-up review required | **no** |
| Approval | Not submitted, because the PR author (`vimkim`) is the authenticated account. |

## Snapshot

- Comparison: `git diff 26c69b7c6962fc56f69a7273a6b2fb225e1a030e 2ce36e1707954672d83dd4a31715175bbbb2e0a2`
  - base (develop) = merge base `26c69b7c6962fc56f69a7273a6b2fb225e1a030e`. The base moved from `7bfcaf7c8c` because the head merges develop.
  - head `2ce36e1707954672d83dd4a31715175bbbb2e0a2`, a merge commit with parents `90484873d7` and `26c69b7c69`.
  - previous reviewed head `24d9de4fde4b58e5eb0412c5f9eea17adae2940a`
- Changes since `24d9de4fde`:
  1. `90484873d7` "Assert that the row rewrite leaves its system operation the innermost one" (`src/storage/compactdb_sr.c`, +8).
  2. The merge of develop `7bfcaf7c8c..26c69b7c69`, which brings CBRD-28379, CBRD-28062, CBRD-28404 and CBRD-28377 (26 files).
- Full PR paths are unchanged: `compactdb.c`, `compactdb_sr.c`, `heap_file.c`, `boot_sr.h`.

## What changed and why it is safe

### The assert commit

[`compactdb_sr.c:540-613`](https://github.com/CUBRID/cubrid/blob/2ce36e1707954672d83dd4a31715175bbbb2e0a2/src/storage/compactdb_sr.c#L536-L625) records `log_get_system_op_level (thread_p)` right after `log_sysop_start`. After `locator_attribute_info_force` it asserts that the level is unchanged, before the abort or the attach.

- **Builds:** `sysop_level` is declared and set only under `#if !defined (NDEBUG)`. The `assert` compiles away in release builds, so no unused or uninitialized variable remains there.
- **Strength of the check:** it compares against the level captured at start, not a hardcoded `0`. That is a stronger form of attempt 2's suggestion N-2. A callee that leaks a nested system operation now fails in debug builds instead of having only its inner level aborted.
- **Execution:** the fault-injection replay below runs five rows through it. Four take the success path and one takes the injected-failure path, and the assert holds in every case.

### The develop merge

- **PR diff unchanged.** `git diff 26c69b7c69 2ce36e1707` equals attempt 2's PR diff plus `90484873d7`, ignoring hunk offsets. No PR file needed a conflict resolution.
- **CBRD-28062 (configurable `oos_trigger_threshold`):** `heap_oos_inline_target_size` now takes a class OID and can return a user-set target.
  - The PR calls neither changed function. Its rewrite goes through `heap_attrinfo_*` layout, so it follows the new target automatically.
  - The PR's `heap_may_write_bigone` asserts depend on the REC_BIGONE rejection in `heap_file.c:15639-15650`. That check uses the full MVCC header and `heap_Maxslotted_reclength`, and does not depend on the threshold. `heap_oos_check_trigger_threshold` also caps the threshold at `heap_Maxslotted_reclength`.
  - The asserts therefore still hold. Evidence level 3.
- **CBRD-28377 (OOS notification reclaim on a timed-out wait):** it changes `oos_reclaim_notified_chains` and related code. The compactdb path reclaims through `oos_rv_reclaim_on_postpone`, which still reclaims with outcome 1 in the replay.
- **CBRD-28379 (latch waiter flag) and CBRD-28404 (log writer and copylogdb):** these do not touch the SA compactdb path.

## Checks

All checks ran through `coordinator/env.sh` against a debug_gcc build of `2ce36e1707`, installed to a private prefix. The install contains the new assert string and the merged `heap_oos_check_trigger_threshold`.

| Check | Command | Result | Artifact |
|---|---|---|---|
| F1 replay | [`replay-r1.sh`](../code-review-pr8845-24d9de4/evidence/coordinator/replay-r1.sh) `<work>` | `3 objects processed`, compactdb exit 0, `checkdb` 0 | [replay-r1.txt](evidence/coordinator/replay-r1.txt) |
| Per-row abort and postpone skip | [`replay-probe-oos.sh`](evidence/coordinator/replay-probe-oos.sh) `<work> <db> 3 none`. Breakpoints were remapped to the new lines `oos_file.cpp:4201`, `compactdb_sr.c:619` and `627`; `locator_sr.c` is unchanged. | Row 3 aborted with `ER_INTERRUPTED`. Rows 1, 2, 4 and 5 rewritten. Exactly 4 reclaims; row 3's old chain `4931\|0` is untouched, and run 2 reclaims it with outcome 1. `checkdb` 0 twice. The data md5 of all 5 rows is identical across 3 reads. No assertion failure. | [replay-oos-row3-none.txt](evidence/coordinator/replay-oos-row3-none.txt) |
| Diff identity across the merge | `diff <(git diff 7bfcaf7c8c 90484873d7 \| grep -vE '^(index \|@@)') <(git diff 26c69b7c69 2ce36e1707 \| grep -vE '^(index \|@@)')` | Identical | — |

Coverage: [coverage.md](coverage.md).

## Non-blocking notes (`minor_findings`, carried over)

1. **F5 (model only):** per-row setup cost, plus one system operation per row. Measure on a large table if compactdb time matters.
2. **Optional:** `compactdb -C` (`compactdb_sr.c:~267`) still passes `not_check_fk = false`. That is the behaviour before this PR.
3. **Pre-existing issues for separate tickets:**
   - PE-1: a stale `ER_HEAP_UNKNOWN_OBJECT` is left set.
   - PE-4: `updated_flag` is never reset per row.
   - PE-2: unverified.

Attempt 2's suggestion N-2 (a debug assert on the system-operation level) is resolved by `90484873d7`.

## Limits

- This round used no reviewer agents: the PR's delta is 8 debug-only lines, and the merge left the PR diff byte-identical. There is no independent second check for this round.
- Attempt 2's crash-restart replays were not rerun, because the delta does not touch recovery code.
- No release build was run.

## Budget

- Bounded mode, coordinator only, with no hard cap.
- Build: the author's build was already up to date at this head, so only a private install was needed.
- Two replays, about 3 minutes in total.
