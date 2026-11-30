# Delta re-review — CUBRID/cubrid#8761 (CBRD-27800) at head `9bee33929d`

**Goal.** Finish vimkim's requested review of [CUBRID/cubrid#8761](https://github.com/CUBRID/cubrid/pull/8761) — `[CBRD-27800] Keep the HA applylogdb from reusing the record buffer of an item it has not flushed` (author `H2SU`). The prior review ([pr8761-review.md](pr8761-review.md), snapshot `83bfa2dbff`, posted as a PR comment on 2026-11-27) required a delta review of the current head and judged the PR `changes-required`. This report revalidates that snapshot's findings at the current head and corrects their attribution.

**Most consequential result.** **No confirmed defect is introduced by this PR (`no-confirmed-findings`).** The core fix — never handing out a `RECDES` that an unflushed replication object still points to — holds on every path (two independent source traces plus the retained real-code probe under Valgrind). The prior review's `F-01` (P1) and `F-02` (P2) still reproduce at this head, but a new base-vs-head probe shows that **both reproduce identically at the merge base `6f5ac7a9f9`** through a retryable failure in `la_repl_add_object()`. They are pre-existing defects in applylogdb's retry path, not regressions of this PR. The PR's `db_find_class()` error-code fix changes one of their triggers from *silently dropping the item* (base) into the same pre-existing failure. The prior review's attribution ("PR-exposed") is withdrawn. `F-03` is not reachable at head.

| Item | Value |
|---|---|
| Engine PR | https://github.com/CUBRID/cubrid/pull/8761 (`OPEN`, non-draft, author `H2SU`) |
| Base / Head / Merge base | `6f5ac7a9f95244b21b32ed0034d4ddef3464943a` / `9bee33929dcf8c558fb90141f0ec7be7fc55c599` / `6f5ac7a9f95244b21b32ed0034d4ddef3464943a` |
| Comparison | `git diff 6f5ac7a9f95244b21b32ed0034d4ddef3464943a 9bee33929dcf8c558fb90141f0ec7be7fc55c599` — `src/transaction/log_applier.c` only (`+178/-20`); patch sha256 `37d3777bb87190ed65410054c2f41c590b5a0f0f645e067a1bc5ddc61a25a95b` |
| Delta from prior snapshot | `83bfa2dbff..9bee33929d` is `Merge branch 'develop'`; it does not touch `log_applier.c` (blob `53bc667d49` at both) and its only replication-adjacent change is FK error-message printing in `locator_sr.c:4376-4384`. The PR patch is byte-identical to the prior snapshot's (same sha256). |
| Linked TC PRs | `CUBRID/cubrid-testcases#4482` and `cubrid-testcases-private-ex#5173`: open drafts, `changedFiles=0` |
| Snapshot | 2026-11-30 19:45 KST (rechecked before publication) |

## Verdict and follow-up

- **Verdict:** `no-confirmed-findings` for the reviewed change. GitHub review: **APPROVE with comments**.
- **Follow-up review of this PR required:** `no`. No defect attributable to the change remains, and the remaining runtime gap (live two-node HA) is covered by the author's own two-host before/after matrix in the PR description.
- **Recommended separately (non-blocking):** `F-01`, `F-02`, and `F-04` are pre-existing applylogdb retry/skip defects in the same functions. `F-01` silently stores a truncated OOS value and deserves its own CBRD issue, or a one-line fix in this PR if the author prefers (see below). No existing CBRD issue covers them; the nearest is CBRD-28391 (applylogdb row-copy path refactoring).

## What the PR changes and why it is safe

`la_recdes_pool` hands each replicated INSERT/UPDATE/OOS item a `RECDES` buffer; `ws_add_to_repl_obj_list()` stores only the pointer (`src/object/work_space.c:5590`), and `locator_repl_mflush()` reads it when the batch is flushed. At base the pool was a 200-slot ring that relied on "flush before 200 unflushed items", which `pending_oos_flush` (OOS items wait for their heap row) breaks. The PR counts assignments since the last flush (`num_assigned`), allocates `LA_RECDES_EXTRA` buffers past 200 (`log_applier.c:2478-2484`, `2512-2534`), frees them only after the batch is flushed and the object list cleared (`2588-2600`, `5893-5898`, `6006-6009`), and returns the buffer of a failed item (`2559-2580`).

### Safety facts

| # | Safety fact | Evidence | Level |
|---|---|---|---|
| S1 | **Q1 (shared question, two independent reviewers):** no `RECDES` still referenced by an unflushed repl object is reassigned or freed. Every repl object carrying a recdes is added last in its item function (`la_repl_add_object` → `ws_add_to_repl_obj_list` at `6083`), so an error at `end:` means nothing points to the returned recdes; `num_unflushed == 0` ⇔ empty list (counter incremented only on success: `6185`, `6356`, `6629`, `6694`, `6814`); release runs only on an empty list or after `ws_clear_all_repl_objs()`; flush-error returns (`5985`, `6003`) do not release and lead to restart. | Systems (opus) and HA (sonnet) reports, both independently "no"; retained probe Probe 1 at head: 250 consecutive buffers (200 pool + 50 extra) isolated, realloc/return/release/re-init clean, Valgrind `ERROR SUMMARY: 0`, `definitely lost: 0` | 4 (probe) + 3 (full path argument) |
| S2 | LIFO return is valid: exactly one assign per item call (`6283`, `6515`, `6740`), none nested in `la_get_recdes`/`la_rebuild_oos_recdes`; once extras exist every later assign is an extra until release, so the `assert (false)` branch at `2575-2579` is unreachable. | both reviewers | 3 |
| S3 | `LA_RECDES_EXTRA` layout: 32-byte header, data 16-byte aligned, `area_size == db_page_size`, so `la_realloc_recdes_data()` and `la_free_extra_recdes()` free `data` exactly when it was reallocated; extras are freed before `db_page_size` changes (`2397` before `2417`; `2618`). | systems reviewer; Probe 1 under Valgrind | 4 |
| S4 | OOM restart does not advance the slave past the failed item: `LA_IS_RESTART_ERROR` returns before `committed_lsa` is copied (`7715` vs `7727`); `_db_ha_apply_info` is written only by `la_log_commit()`; `db_shutdown()` aborts the open transaction with the default `commit_on_shutdown=no` (`boot_cl.c:1664-1673`); applylogdb exits (`util_cs.c:3590-3607`) and cub_master respawns it. Same path as the existing `ER_LC_FAILED_TO_FLUSH_REPL_ITEMS` restart. | HA reviewer; coordinator source check | 3 |
| S5 | Remaining `LA_IS_FLUSH_ERROR` sites (`9861`, `10110`, `10136`), raised as `U1` in the prior review: `la_flush_repl_items(true)` remaps every flush failure to `ER_LC_FAILED_TO_FLUSH_REPL_ITEMS`, so OOM there can only come from `db_commit_transaction()`; an ignored commit failure leaves data and apply info in the same open transaction and the next commit retries both; `10136` still shuts down. No data loss. **`U1` dismissed.** | HA reviewer | 3 |
| S6 | No protocol, log-format, or server change; `locator_repl_mflush()` has no item-count cap, and >200-item batches already occurred at base through the same deferral. Extras are bounded by one row's OOS items plus its heap row. | HA reviewer | 3 |
| S7 | The PR also fixes a second base wrap: at base a failed item consumed a ring slot without counting in `num_unflushed`, so the ring could wrap before 200 queued items (e.g. 150 successes + 51 failures overwrite success #1). `la_return_recdes_to_pool()` closes this. | systems and HA reviewers | 3 |
| S8 | The PR's `db_find_class() == NULL` change fixes an inverted check at base (`if (er_errid () == NO_ERROR) error = ER_FAILED;` at base `6181`, `6372`, `6591`): a real failure left `error == NO_ERROR`, counted the item as applied, and queued nothing. At head the failure is logged, retried, skipped, or restarted like `la_apply_delete_log`/`la_apply_oos_reuse_log` already were. | both reviewers; attribution probe below (base `queued_objs=0`) | 4 |

## Revalidated prior findings (attribution corrected)

The retained probe (`probe_log_applier.cpp`, includes the unmodified pinned `log_applier.c` and links `libcubridcs.so`, faults injected with `--wrap`) was replayed against the head source. A second probe ran the same scenarios against the base and head sources with the fault placed either in `db_find_class()` (the call whose handling this PR changed) or in `au_fetch_class()` inside `la_repl_add_object()` (unchanged by this PR).

Probe source, runner, and raw output: [pr8761-delta-review-probe/](pr8761-delta-review-probe/) ([probe_attr.cpp](pr8761-delta-review-probe/probe_attr.cpp), [run_attr.sh](pr8761-delta-review-probe/run_attr.sh), [attr.log](pr8761-delta-review-probe/attr.log)). Command (coordinator): `bash run_attr.sh` → both variants compile (`COMPILE_EXIT=0`) and run (`RUN_EXIT=0`). Output:

```text
base mode=0 (no fault):              queued_objs=1 queued_len=2032 expected_len=2032
base mode=1 (db_find_class fault):   queued_objs=0 queued_len=-1   expected_len=2032   <- item silently dropped
base mode=2 (au_fetch_class fault):  queued_objs=1 queued_len=532  expected_len=2032   <- F-01 at base
head mode=0 (no fault):              queued_objs=1 queued_len=2032 expected_len=2032
head mode=1 (db_find_class fault):   queued_objs=1 queued_len=532  expected_len=2032
head mode=2 (au_fetch_class fault):  queued_objs=1 queued_len=532  expected_len=2032
base F02 db_find_class fault:  flush_calls=0; 200 objects stay queued, heap row never queued  <- heap row silently dropped
base F02 au_fetch_class fault: flush_calls=1 [objs=200 last_op=LC_FLUSH_INSERT_OOS]          <- F-02 at base
head F02 db_find_class fault:  flush_calls=1 [objs=200 last_op=LC_FLUSH_INSERT_OOS]
head F02 au_fetch_class fault: flush_calls=1 [objs=200 last_op=LC_FLUSH_INSERT_OOS]
```

### F-01 — pre-existing (was P1 "PR-exposed"): a retried multi-chunk OOS insert stores only its tail chunk

- **Location:** `la_apply_oos_insert_log()` `end:` clears `apply->need_oos_rebuild` even on error — [`log_applier.c#L6607-L6611`](https://github.com/CUBRID/cubrid/blob/9bee33929dcf8c558fb90141f0ec7be7fc55c599/src/transaction/log_applier.c#L6607-L6611); retry at [`#L7316-L7325`](https://github.com/CUBRID/cubrid/blob/9bee33929dcf8c558fb90141f0ec7be7fc55c599/src/transaction/log_applier.c#L7316-L7325).
- **Failure:** on a retryable error (`la_retry_on_error()` or `ha_applylogdb_retry_error_list`) the retry takes the single-chunk branch, reads only `item->target_lsa` (the tail chunk), and queues it; `locator_oos_insert_force()` checks only `length > OOS_RECORD_HEADER_SIZE`. The slave silently stores a truncated OOS value. Reproduced at head (`queued_len=532`, expected `2032`; Probe 2 replay and attribution probe).
- **Attribution:** pre-existing. The same `end:` block exists at base and the base reproduces it through an `au_fetch_class()` fault (`mode=2`). With a `db_find_class()` fault, base drops the OOS value entirely and head truncates it; both corrupt the slave.
- **Action (non-blocking for this PR):** clear `need_oos_rebuild` only on success or when the item is finally skipped (one-line change in the block this PR already edits), or track it in a new CBRD issue. The same pattern exists for `la_apply_oos_reuse_log()` at `6667`.

### F-02 — pre-existing (was P2 "PR-exposed"): a retried item after an OOS item can flush OOS items without their heap row

- **Location:** error paths set `la_Info.pending_oos_flush = false` — insert `6808`, oos_insert `6619`, oos_reuse `6685`; flush threshold `5900-5906`.
- **Failure:** with `num_unflushed >= 200`, the retry's `la_flush_repl_items(false)` flushes the queued OOS group alone; `xlocator_repl_force()` aborts the whole batch (`locator_sr.c:9439-9445`), applylogdb gets `ER_LC_FAILED_TO_FLUSH_REPL_ITEMS`, exits, and replays from the last commit. Self-healing unless the trigger is deterministic. Reproduced at head (Probe 3 replay).
- **Attribution:** pre-existing; base reproduces it through an `au_fetch_class()` fault. With a `db_find_class()` fault, base silently drops the heap row and leaves its OOS objects queued.
- **Action:** keep `pending_oos_flush` across retryable failures; track with `F-01`.

### F-03 — not reachable at head (was P3): `la_realloc_recdes_data()` OOM leaves `recdes->data == NULL`

- Replay confirms the mechanism in isolation (`r->data=(nil)`; a reassigned slot aborts on the `assert` at `2487`). In applylogdb, the OOM keeps its error code to `la_apply_repl_log()`, where `LA_IS_RESTART_ERROR` exits before another assignment, and `la_clear_recdes_pool()` does not free the NULL slot. At base this was reachable (item skipped, ring later reached the poisoned slot: assert in debug builds, leaked buffer in release builds). The PR removes the reachable path. Optional hardening: allocate into a temporary pointer in `la_realloc_recdes_data()`.

## Minor comments (non-blocking)

- **N1 (P3, design; PR-introduced by intent):** any item error equal to `ER_OUT_OF_VIRTUAL_MEMORY` now restarts applylogdb — including statement, delete, and `oos_reuse` items and `ws_add_to_repl_obj_list()` failures — and `LA_IS_RESTART_ERROR` is checked before `ha_applylogdb_ignore_error_list`. A deterministic OOM for one item keeps the slave restarting at least every 30 s (`HB_PROC_RECOVERY_DELAY_TIME`) with no demotion. Base silently skipped the item and diverged, so fail-stop is the safer trade-off, and the PR description states it. Suggest stating the operator action (memory limits) in the error message or JIRA.
- **N2 (nit):** the comment at `7286` ("reconnect to server ... or memory ran out") does not describe the OOM path: applylogdb exits and cub_master respawns it (`util_cs.c:3590-3607` retries in-process only for server-down and `ER_LC_PARTIALLY_FAILED_TO_FLUSH`).
- **F-04 (pre-existing, not this PR):** when a heap row is permanently skipped after its OOS items were queued, the orphan OOS objects attach to the next row. If that row has OOS columns, the server rejects it ("too many OOS OIDs", `locator_sr.c:17178-17183`) and applylogdb restarts. Otherwise the orphan OOS records are committed with nothing referencing them. Track with `F-01`.
- **Tests:** both linked TC PRs are empty. A two-node HA shell test of the issue's minimal reproduction (67 rows × 2 OOS values via `INSERT … SELECT`, row-by-row comparison) would protect this fix; the author's matrix shows the cases.

## Coverage and verification

See [coverage.md](pr8761-delta-review-coverage.md) for path ownership. Checks actually run at this snapshot:

| Check | Command / revision | Result |
|---|---|---|
| Patch identity | `git diff 6f5ac7a9f9 9bee33929d \| sha256sum`; `git rev-parse <c>:src/transaction/log_applier.c` | identical to prior snapshot (`37d3777b…`; blob `53bc667d49`) |
| Retained real-code probe replay | `run_probe.sh` with `log_applier.c` from the head checkout, headers and `libcubridcs.so` from the `83bfa2dbff` debug_gcc build (identical `log_applier.c` blob) | `COMPILE_EXIT=0`, `RUN_EXIT=0`, `VALGRIND_EXIT=0`; Probe 1 PASS, Probes 2–4 reproduce F-01/F-02/F-03 mechanisms; Valgrind `ERROR SUMMARY: 0`, `definitely lost: 0` |
| Base-vs-head attribution probe | [`run_attr.sh`](pr8761-delta-review-probe/run_attr.sh) (base `6f5ac7a9f9` and head `9bee33929d` `log_applier.c`) | output above; `RUN_EXIT=0` for both |
| Release-flag compile of the changed TU | head `log_applier.c`, `g++ -O2 -DNDEBUG -Wall -Werror -Wextra -Wno-unused …` (CMake release warning set, `cubridcs` include/define set) `-c` | `EXIT=0`, no diagnostics |
| Prior snapshot (still valid, same patch) | full `debug_gcc` build 1774/1774, `cubrid-static-check` 0 new findings, `test_oos_sql_log_cache` 4/4 | from [pr8761-review.md](pr8761-review.md) |

**Not run:** live two-node HA replication (sync/async), real OOM restart, `commit_on_shutdown=yes`. The author reports a two-host before/after matrix (debug+sync and release+async, eight cases, all matching master after the fix); the failed-item return and OOM restart paths were verified by the author only by reading the code. Concurrency was folded into the HA role: applylogdb applies on one thread; the SIGUSR1 monitor and heartbeat client threads do not touch the pool or the repl list (HA reviewer, level 2–3).

## Unverified risks and dropped candidates

- **Open (low):** `commit_on_shutdown=yes` combined with any restart error commits a partially applied transaction without its apply-info update, so a replay can apply it twice. This is pre-existing for flush errors, and OOM is now one more trigger. The cheapest check is one HA run with that parameter.
- **Dismissed:** `U1` (S5). The prior `U2` is split into F-02 (pre-existing) and F-04 (pre-existing). The update error path does not clear `pending_oos_flush`, which is the safer behavior and not a defect.
- **Dropped:** use-after-free or double free of extras, a reachable LIFO violation, `num_assigned` underflow, stale `extras` after `la_init()`, and aliasing of a pool buffer by the sql.log OOS cache (it copies, `4147`). All were disproven by source argument (both reviewers) and Probe 1 under Valgrind.

## Budget

Bounded default mode; no hard cap enforced. 2 reviewers (systems+storage on opus, about 7 minutes and 155k tokens; HA+recovery on sonnet, about 11 minutes and 289k tokens), each targeted at 25–35 minutes. Both stopped within target with `partial` coverage, meaning source-only. Coordinator: probe replay, base-vs-head attribution probe, release compile, adjudication. Per-agent token counts are from the harness; coordinator usage is unmeasured. No retries.
