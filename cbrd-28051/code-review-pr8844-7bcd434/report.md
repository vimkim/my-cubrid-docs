# Code review: CUBRID/cubrid PR #8844 (CBRD-28051) at head 7bcd434255 (attempt 3)

- **Goal:** `cubrid-pr-flow` self-review gate, attempt 3, for Draft PR [#8844](https://github.com/CUBRID/cubrid/pull/8844), "Reject tables whose fixed-length part exceeds a page".
- **What changed:** the pinned head `7bcd434255` is a merge of `develop` (`26c69b7c69`) into the previously reviewed head `37dd43c4cc` ([attempt-2 report](../code-review-pr8844-37dd43c/report.md)). It adds no new PR commit.
- **Most consequential result:** the merge is correct and introduces no regression.
  - The PR's own hunks are byte-identical to attempt 2 except that its error code moved from -1425 to -1426 (and `ER_LAST_ERROR` to -1427), because `develop` took -1425 for `ER_VACUUM_OOS_RECLAIM_DEFERRED`.
  - The `develop` change that matters most here, the configurable `oos_trigger_threshold` (CBRD-28062), does not change the PR's decisions. A differential replay shows the `ADD COLUMN` check and a real INSERT accept and reject at the same boundary, with T = 0 and with T = 16236.
  - The only open defect is attempt 2's **F-D1 (P3)**, which this head does not touch and which still reproduces.

| Field | Value |
|---|---|
| Repository | CUBRID/cubrid |
| PR | #8844, Draft, author `vimkim`, base `develop` |
| Base (PR base ref) | `26c69b7c6962fc56f69a7273a6b2fb225e1a030e` |
| Head | `7bcd43425574f35798c8288a666f85b19d6f6932` (merge commit; parents `37dd43c4cc`, `26c69b7c69`) |
| Merge base | `26c69b7c6962fc56f69a7273a6b2fb225e1a030e` |
| Previous reviewed head | `37dd43c4ccdee3ad0658592b482cffb3eccedf1b` (first parent of the head) |
| PR comparison | `git diff 26c69b7c6962fc56f69a7273a6b2fb225e1a030e 7bcd43425574f35798c8288a666f85b19d6f6932`: 9 files, +296/−29, sha256 `8a3fad0ad9b620365b135e27c8fda9754ee905e19aded68ff931e8e83c9e3268` |
| Incremental comparison (reviewed first) | `git diff 37dd43c4ccdee3ad0658592b482cffb3eccedf1b 7bcd43425574f35798c8288a666f85b19d6f6932`: the 4 merged `develop` commits plus conflict resolution, sha256 `c4c036086d41004c65efb6ae0808492271f9ee33581712ae9040ae555aad0386` |
| Merged `develop` commits | `18607263cc` CBRD-28379 conditional latch; `a09a504592` CBRD-28062 `oos_trigger_threshold`; `c0eea28d87` CBRD-28404 log writer and copylogdb; `26c69b7c69` CBRD-28377 deferred OOS reclaim and `ER_VACUUM_OOS_RECLAIM_DEFERRED` |
| Snapshot | 2026-12-01 KST. PR head and base were rechecked as unchanged before publication. |
| Review mode | `cubrid-code-review`, attempt 3 (merge delta), bounded budget, 1 specialist reviewer plus coordinator replay |

## Verdict and follow-up

- **Verdict:** `changes-required`, with no blocking defects (`blocking_count = 0`). The one confirmed defect is F-D1 (P3), carried over unfixed from attempt 2.
- **Follow-up review required:** **no**. No unverified safety fact remains. Fixing F-D1 needs only a delta check of the one-line change.
- **Findings by severity:** P0 0, P1 0, P2 0, **P3 1**.

## Status of earlier findings

| ID | Finding | Status at `7bcd434255` | Evidence |
|---|---|---|---|
| F-C1 to F-C4 (attempt 1) | The coverage gaps in the DDL check, plus the test and comment issues | Still fixed. The source hunks are unchanged since attempt 2. | `git diff 37dd43c4cc 7bcd434255` on `schema_manager.c`, `execute_schema.c`, `test_oos_sql_bigone.cpp` and `test_oos_workspace.cpp` is empty. The attempt-2 replays (`fc1_fc2`, `drop_unwind`, `drop_unwind2`, `diamond2`) were rerun on a fresh database with identical results. |
| F-D1 (attempt 2) | A DROP rejected by the subclass check leaks `template_` | **Open** (P3) | No change at `schema_manager.c:13979-13986`. The gdb replay still shows each `MAKE template_` address never freed, now with `error=-1426` (see below). |

## Confirmed findings

### F-D1 [P3] A DROP rejected by the new subclass check leaks the class template (carried over)

- **Location:** `sm_delete_class_mop` in `src/object/schema_manager.c`. `template_` is created at [L13937](https://github.com/CUBRID/cubrid/blob/7bcd43425574f35798c8288a666f85b19d6f6932/src/object/schema_manager.c#L13937). When the check at [L13979](https://github.com/CUBRID/cubrid/blob/7bcd43425574f35798c8288a666f85b19d6f6932/src/object/schema_manager.c#L13979) fails, the branch runs `abort_subclasses (oldsubs); goto end;` without `classobj_free_template (template_)`.
- **Details:** unchanged from the [attempt-2 report](../code-review-pr8844-37dd43c/report.md#f-d1-p3-a-drop-rejected-by-the-new-subclass-check-leaks-the-class-template). Each rejected DROP leaves one `SM_TEMPLATE` from `Template_area`, plus its copied lists, in the client process (CAS or csql) until the process exits.
- **Replay at this head** (`replay/leak2.gdb`, `replay/leak2.gdb.out`):
  ```
  MAKE template_=0x555555648fd0 (sm_delete_class_mop)
  REJECT path: abort_subclasses, error=-1426, template_=0x555555648fd0
  FREE 0x555555649140
  MAKE template_=0x555555649088 (sm_delete_class_mop)
  REJECT path: abort_subclasses, error=-1426, template_=0x555555649088
  FREE 0x5555556491f8
  ```
  Neither `template_` address is freed. The frees shown belong to the subclass `new_` templates.
- **Fix direction:** call `classobj_free_template (template_);` before `goto end` in that branch.

## Merge review: safety facts

| Effect | Safety fact | Evidence |
|---|---|---|
| Conflict resolution | `git show --cc` conflicts only in `error_code.h` and the two `cubrid.msg` files. Every other PR-touched file contains exactly the PR's hunks plus `develop`'s additions, which are intact (the trigger-threshold tests and `test_pgbuf_conditional_latch_server`). | Reviewer S1, level 2. |
| Error-code renumbering | `error_code.h:1832-1836` gives -1425 `ER_VACUUM_OOS_RECLAIM_DEFERRED`, -1426 `ER_SM_FIXED_PART_EXCEEDS_MAX_RECORD_SIZE` and -1427 `ER_LAST_ERROR`. Catalog `$set 5` IDs run contiguously from 1 to 1427, with the same IDs and the same printf arguments in en and ko. No code, test or TC answer hardcodes the old numbers. TC PR `cubrid-testcases#4582` expects `Error:-1426` in 12 places. | Reviewer S2-S4, level 2. At runtime the gdb trace shows `error=-1426` on the reject branch, and csql prints the catalog-1426 text ("Cannot define class …") rather than the -1425 vacuum message (level 5). |
| `oos_trigger_threshold` (CBRD-28062) | The `check_only` scan (`locator_sr.c:14810`) and real writes (`locator_sr.c:10012`) both go through `heap_attrinfo_transform_to_disk_internal` and `heap_attrinfo_determine_disk_layout`, with the same per-class `heap_oos_inline_target_size (&class_oid)`. Boot rejects any T outside `auto <= T <= heap_Maxslotted_reclength`. So the decision reduces to whether the row is still over `heap_Maxslotted_reclength` after every eligible column moves to OOS, which does not depend on T. `sm_min_record_size` does not read T. The PR comment about which rows stay inline remains accurate. | Reviewer S7-S10, level 3. Coordinator differential replay, level 5; see below. |
| Deferred OOS reclaim (CBRD-28377) | `ER_VACUUM_OOS_RECLAIM_DEFERRED` is raised only from `oos_reclaim_defer_notification`. That runs only on vacuum worker threads (`defer_transient` comes from `vacuum_is_thread_vacuum_worker`) through `vacuum_process_log_block`. The ALTER `check_only` scan (`heap_vacuum_all_objects` → `vacuum_heap_page`) never reaches it, and `develop` did not change that path. | Reviewer S13, level 3. Not executed. This is a sanity-level gap, not a material risk. |
| Size primitives the PR mirrors | `develop` did not change `heap_is_big_length`, `heap_get_maxslotted_reclength`, `heap_attrinfo_get_record_header_size`, `object_representation*.h`, `object_domain.c` or `object_primitive.c`. | Reviewer S16, level 2. Boundary replays reproduce 16236 accepted and 16237 or more rejected. |

**Threshold differential replay** (`replay/threshold_diff.py`, `threshold_t0.out`, `threshold_tmax.out`):
- **Setup:** one row with a 16000-byte FORCE_INLINE `f` and a 2000-byte OOS-eligible `v`.
- **Twin tables:** each declares `c BIT(8k)` at CREATE and receives the same row, for k in {200, 160, 140, …, 8}.
- **ALTER table:** without `c`, then `ALTER TABLE … ADD COLUMN c BIT(8k)` for the same descending k.

| T | ALTER outcome | INSERT outcome |
|---|---|---|
| 0 (auto) | k=200 rejected (16280), k=160 rejected (16240), k=140 accepted; the following UPDATE succeeds | k=200 rejected (16280), k=160 rejected (16240), k=140 and below accepted |
| 16236 (max) | identical | identical |

The `CUBRID_CONF_FILE` override was shown to be in effect: the same file with `oos_trigger_threshold=100` makes boot fail with "Unknown system parameter or bad value" (`threshold_bad_conf.out`).

## Coverage and verification

See [coverage.md](coverage.md).

Checks run against `7bcd434255`:
- **Build:** a `debug_gcc` full rebuild exited 0. Its 12 `-Wmaybe-uninitialized` warnings are all in `network_interface_cl.c`, which neither the PR nor the merge touches.
- **Full ctest:** 77 of 78 passed ([replay/ctest-full-summary.out](replay/ctest-full-summary.out)). The failure was `test_oos_update_reuse_rollback`, case `OosUpdateReuse.TransactionRollbackKeepsTheChains`.
  - Five reruns of that test passed 4/4 each time ([replay/ctest-rerun52.out](replay/ctest-rerun52.out)).
  - The test saves a record's raw bytes right after a commit and compares them byte-for-byte after a rollback (`test_oos_update_reuse_server.cpp:740-755`). The failing diff shows the insert MVCCID stripped, which is consistent with vacuum running in between.
  - The test predates the PR (#7990), and no PR code runs on that path. This is a **pre-existing timing flake**, not attributable to this PR.
- **Replays on a fresh `revdb3` (`csql -S`):**
  - attempt-2 F-C1/F-C2 (`fc1_fc2`);
  - DROP unwind (`drop_unwind`, `drop_unwind2`);
  - the diamond ADD COLUMN scan under gdb (`diamond2_*`);
  - the F-D1 leak trace (`leak2.gdb`);
  - the threshold differential.

  Each matches attempt 2 or the predictions above.

**Not run:**
- client/server mode;
- the testcase SQL suite, including TC PR #4582;
- an HA pair;
- a large-table timing;
- page sizes other than 16K;
- the reviewer's probe P-C (confirming -1425 never reaches an ALTER, at runtime).

`cubrid-testcases-private-ex#5283` listed no changed files, so it is unverified whether it needs one; the PR's message change is covered by #4582.

## Minor, non-blocking notes (not counted as defects)

1. **N1 (carried over):** a rejected DROP of a superclass reports -1426 as "Cannot define class <subclass> …", which may confuse someone who only issued a DROP.
2. **N2 (carried over, extended):** no regression test in the engine repository covers:
   - the DROP-time subclass check;
   - the self-reference size count;
   - the diamond single scan;
   - the `ADD COLUMN` check-only decision. The reviewer's C1 proposes a T = 0 / T = max differential like `threshold_diff.py`.
3. **Pre-existing, outside this PR:**
   - `cubrid-cci/src/cci/base_error_code.h:1789` still has `ER_LAST_ERROR -1386`. It had already drifted on the base, and engine PRs do not update `cubrid-cci`.
   - The flaky `TransactionRollbackKeepsTheChains` byte comparison described above.

## Unverified risks and dropped candidates

- **Unverified risks:** none material. S13 (-1425 cannot reach the ALTER thread) rests on a level-3 source argument; the reviewer's probe P-C would be the execution check. It is listed as optional.
- **Dropped by the reviewer, all disproven at level 2-3, with H1 and H4 also checked by execution:**
  - H1: T changes the accept/reject decision. Also disproven at level 5 by the differential replay.
  - H2: the check-only scan is stricter than a real UPDATE because of stub reuse.
  - H3: the ALTER thread sees -1425 or -1402.
  - H4: `sm_min_record_size` depends on T.
  - H5: something compares the numeric -1425.
  - H6: something hardcodes the old `ER_LAST_ERROR`.
- **Coordinator:** the ctest failure was attributed to a pre-existing flake (five clean reruns; mechanism above).

## Budget accounting

- **Mode:** bounded (the default). No hard cap was enforced.
- **Agents:** one reviewer (sonnet, merge interaction): target about 40 tool calls, used 52, about 30% over the target; harness-reported subagent tokens about 187K.
- **Coordinator:** full rebuild, full ctest plus five reruns, about 8 replay runs including two gdb sessions, and the threshold differential at two configurations.
- **Usage:** no other usage telemetry was available.

## Artifacts

- **Published with this report:** [coverage.md](coverage.md), [manifest.md](manifest.md), [reviewers/r1-merge-interaction.md](reviewers/r1-merge-interaction.md) and [replay/](replay/).
- **Local run directory:** `~/.local/state/cubrid-code-review/runs/pr-8844-7bcd434255-a3/`, which also holds the full ctest log and the build log.
