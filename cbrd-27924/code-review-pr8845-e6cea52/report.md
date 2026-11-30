# Code review: CUBRID PR #8845 (CBRD-27924) at e6cea5272c

**Goal:** a self-review of [PR #8845](https://github.com/CUBRID/cubrid/pull/8845), "[CBRD-27924] Apply OOS placement to rows that compactdb -S rewrites". The review is part of the `cubrid-pr-flow` gate (attempt 1). It looks for defects that the change introduces or exposes.

**Main result:** the PR routes each row that `compactdb -S` rewrites through `locator_attribute_info_force` with `not_check_fk = false`. That runs a foreign-key check the old SA path never ran. A row whose foreign-key value has no parent row now fails. `loaddb -S` loads such rows without any check. When one fails, `compactdb -S` exits with status 1 and keeps the old representations of that class and of every class processed after it. The failure was reproduced on the pinned head and replayed by the coordinator. The intended OOS placement, the REC_BIGONE rejection, and the new debug asserts held up under review.

## Verdict

| Field | Value |
|---|---|
| Verdict | `changes-required` |
| Confirmed findings | P0 0, P1 0, P2 1, P3 4 |
| Blocking | 1 (F1) |
| Follow-up review required | **no** for this snapshot. No unresolved material risk is attributable to this change. A fix makes a new head, and `cubrid-pr-flow` reviews that head in its own run. The pre-existing risks PE-1 and PE-2 belong to separate tickets. They are not merge preconditions for this PR. |

## Pinned scope

| Item | Value |
|---|---|
| Repository | `CUBRID/cubrid`; the head is in `vimkim/cubrid`, branch `CBRD-27924`, into `develop` |
| Base | `7bfcaf7c8c817e663b0e110f45d3857b0c3bf0f5` |
| Merge base | `7bfcaf7c8c817e663b0e110f45d3857b0c3bf0f5` |
| Head | `e6cea5272c7e6d8d93b0dbd68c46bd37056f2537` |
| Comparison | `git diff 7bfcaf7c8c817e663b0e110f45d3857b0c3bf0f5 e6cea5272c7e6d8d93b0dbd68c46bd37056f2537` |
| Patch sha256 | `c9facd57907e7146e948d762385695d976de61d3ab1ae7fa0b633bc4ffc891de` |
| Changed paths | `src/executables/compactdb.c` (+14/−146), `src/storage/compactdb_sr.c` (+109), `src/storage/heap_file.c` (+26), `src/transaction/boot_sr.h` (+3) |
| PR state at review end | OPEN, draft. Base and head were rechecked and had not moved. |

## Confirmed findings

### F1 [P2] `compactdb -S` now fails rows whose foreign-key value has no parent row (introduced)

- **Location:** [`src/storage/compactdb_sr.c:589-593`](https://github.com/CUBRID/cubrid/blob/e6cea5272c7e6d8d93b0dbd68c46bd37056f2537/src/storage/compactdb_sr.c#L589-L593), `boot_compact_rewrite_instance`. It calls `locator_attribute_info_force (..., not_check_fk = false, ...)`.
- **Mechanism:**
  1. `locator_update_force` checks foreign keys whenever `!not_check_fk && !locator_Dont_check_foreign_key` ([`locator_sr.c:8046-8049`](https://github.com/CUBRID/cubrid/blob/e6cea5272c7e6d8d93b0dbd68c46bd37056f2537/src/transaction/locator_sr.c#L8046-L8049)).
  2. A row rewritten only because its representation changed has `n_atts_id == 0`. `locator_index_has_attr` treats that as "every attribute" (`locator_sr.c:4186-4189`), so every foreign key of the row is checked.
  3. The old SA path never called `locator_check_foreign_key`. It used `heap_update_logical` plus `locator_update_index` (base `compactdb.c:706`, `798`). The parent-key branch of `locator_update_index` needs `!same_key` (`locator_sr.c:11166`), and compaction never changes a key.
- **Precondition:** the class has a row whose foreign-key value has no parent row. The row also needs a rewrite: an old representation after `ALTER ... ADD COLUMN`, or a reference to a deleted object. `loaddb -S` sets `locator_Dont_check_foreign_key = true` without condition ([`load_sa_loader.cpp:6766`](https://github.com/CUBRID/cubrid/blob/e6cea5272c7e6d8d93b0dbd68c46bd37056f2537/src/loaddb/load_sa_loader.cpp#L6766)), so such rows exist after an ordinary SA load. `checkdb` accepts them.
- **Impact:**
  - `compactdb -S` reports the row as failed and exits with status 1.
  - `failed_objects` is a file-level global that is never reset (F2). So `catalog_drop_old_representations` is skipped for this class and for every class processed after it.
  - The heap row and its index entries were already rewritten before the check failed (`locator_sr.c:7977`, `8000`), and the run commits at the end. Data stays consistent; the failure count and the exit status are wrong.
  - Each rewritten row also pays one parent B-tree lookup per foreign key.
- **Reproduction:** script [`evidence/replay-r1.sh`](evidence/replay-r1.sh), output [`evidence/replay-r1.txt`](evidence/replay-r1.txt). The coordinator ran it on the pinned head's debug_gcc install (`~/.cub/install/CBRD-27924/debug_gcc`, built from worktree `~/gh/cb/CBRD-27924` at `e6cea5272c`).
  - Steps: `create table p (id int primary key)`, insert 1. `create table ch (id int, pid int, foreign key (pid) references p(id))`. `loaddb -S` of the rows `(1,1) (2,99) (3,1)`. `alter table ch add column x int default 7`. `cubrid compactdb -S -v db dba.ch`.
  - Expected (base behaviour): all 3 rows are rewritten, exit status 0.
  - Actual: `Couldn't update object` / `oid: 0|4865|2, The constraint of the foreign key 'fk_ch_pid' is invalid, due to value '99'.` / `Only 2 out of 3 objects processed successfully.`, and `compactdb exit=1`. `checkdb` exits 0.
  - Reviewer 1 had obtained the same result independently ([`evidence/reviewer1/probe-run1-fk.txt`](evidence/reviewer1/probe-run1-fk.txt)).
  - Base attribution comes from source (level 3); no base binary was run.
- **Fix:** pass `not_check_fk = true` in `boot_compact_rewrite_instance`. Compaction does not change key values. A reference that the rewrite sets to NULL cannot violate a foreign key. Optional: the client-server path (`process_object`, `compactdb_sr.c:263-266`) passes the same flag and has the same behaviour. Changing it too would keep `-S` and `-C` the same.

### F2 [P3] One failed row now blocks old-representation cleanup for every later class (exposed)

- `failed_objects` is file-static (`compactdb.c:58`) and is never reset per class. `process_class` drops old representations only when `failed_objects == 0` (`compactdb.c:463`).
- The PR counts rewrite failures (`compactdb.c:517-521`). That fixes a real hazard: before the PR, a failed rewrite was not counted, so the old representation could be dropped while a row still used it. Rejection with `ER_HEAP_OOS_OVERPASS_MAXOBJ_SIZE` is now a designed outcome, though, so one rejected row anywhere stops cleanup for all later classes.
- This is safe: only catalog space and the compaction benefit are lost. Fix: keep a per-class failure count, as `class_objects` is kept. Evidence: source, level 2.

### F3 [P3] `ref_class_oid` is read uninitialized in the server `process_value` that SA compactdb now calls

- `compactdb_sr.c:96` declares `OID ref_class_oid;` and passes it to `heap_get_visible_version` (line 110). `heap_prepare_get_context` fills it only if it is already NULL (`heap_file.c:7524`). Otherwise the indeterminate value reaches `mvcc_is_mvcc_disabled_class`, the SA handling of deleted records, and `is_class`.
- The code is pre-existing. Only the client-server path used it before; this PR makes SA compactdb call it for every reference of every rewritten row. Fix: `OID_SET_NULL (&ref_class_oid);`. Evidence: source, level 2.

### F4 [P3] A failed row rewrite is not rolled back, so a failure after the OOS insert commits orphan chains

- `locator_update_force` inserts the new row's OOS chains first (`locator_finalize_oos_record`, `locator_sr.c:7966`). It then updates the heap (7977), then the indexes (8000), then checks foreign keys (8046).
- `boot_compact_rewrite_instance` runs no per-row system operation or savepoint. `compactdb_start` commits after all classes, even when some rows failed (`compactdb.c:248`).
- So an error after the OOS insert (an interrupt, a full volume, F1's foreign-key check) leaves new chains or partial index changes in a committed transaction. The old SA path wrote no OOS chains, so orphan chains are new.
- A rejected row is clean: `ER_HEAP_OOS_OVERPASS_MAXOBJ_SIZE` is raised before the first OOS write (`heap_file.c:15606` < `15628`).
- Fix: wrap each row in `log_sysop_start` and abort it on failure, as `xlocator_force` does with `xtran_server_start_topop` (`locator_sr.c:9261`). The same change also contains PE-2. Evidence: source, level 3. No fault injection was run.

### F5 [P3] Per-row setup and a duplicated reference probe (performance, model only)

- Each rewritten row repeats `heap_scancache_start_modify`, `heap_attrinfo_start`, an allocation, and a full `heap_attrinfo_read_dbvalues`. The CS path does that setup once per class.
- The client `process_value` and the server `process_value` both probe every reference.
- In SA, `reuse_oos_stubs` is always false (`HEAP_UPDATE_IS_MVCC_OP` is `false` outside SERVER_MODE). Every OOS column of a rewritten row is copied to a new chain. Old chains are reclaimed only at the single commit at the end, so OOS space can peak near twice its size during a large run.
- Rewrites are still limited to rows that need one, so the cost grows with the rewritten rows and has no asymptotic regression. Nothing was measured.

## Pre-existing defects and risks (not attributed to this PR)

| ID | Summary | Evidence | Status |
|---|---|---|---|
| PE-1 | A reference to a deleted object makes the rest of the fetch batch fail. The client probe leaves `ER_HEAP_UNKNOWN_OBJECT` set on success. `desc_disk_to_obj` then returns that stale error for the next row (`load_object.c:979`), and the row is counted as failed. | Reproduced on the pinned head: 1 of 4 rows processed, exit 1 ([`evidence/replay-r2.txt`](evidence/replay-r2.txt)). The control without the delete processes 4 of 4. It is pre-existing because the error comes from the client probe, which this PR does not change, and base `compactdb.c` has no `er_clear`. Level 5 on head; base attribution level 3. | Separate ticket, or a cheap `er_clear ()` after the probe or before `desc_disk_to_obj`. |
| PE-2 | `heap_update_relocation` logs the non-MVCC OOS reclaim postpone for the old `REC_NEWHOME` record (`heap_file.c:26157-26167`) before `heap_insert_newhome` (`26210`). A caller that keeps going after an error and then commits would reclaim chains the unchanged row still references. Before the PR, SA compactdb reached the same code through `heap_update_logical`. | Source, level 3. Fault injection was not run. | Separate ticket. F4's per-row system operation also contains it for compactdb. |
| PE-3 | HA apply (`xlocator_repl_force`) trusts the master's record image. An oversized user-class image would trip the new debug assert. That needs a master with pre-rule data or a page-size mismatch. Release builds are unaffected. | Source, level 2. | Note only. |

## Safety facts and effects outside the diff

| Effect | Safety fact | Evidence |
|---|---|---|
| New debug `assert (heap_may_write_bigone (context))` in 4 heap branches | No reachable writer stores a user-class row as REC_BIGONE. Rows built by the attribute layer hit the rejection at `heap_file.c:15602-15609` first. Workspace and copy-area flushes pass through `locator_finalize_oos_record`. loaddb uses `heap_attrinfo_prepare_record`. Catalog, serial, root, and TDE heaps are system classes or have no class. Both reviewers reached this independently (shared challenge). The only exception is HA apply with a pre-rule image (PE-3). | Level 3, from both reviewers. |
| OOS chains of the old row in an in-place rewrite | REC_HOME: reclaimed after the physical update (`heap_file.c:26651-26662`). REC_NEWHOME: reclaimed through a postpone (ordering caveat: PE-2). REC_BIGONE: cannot carry OOS stubs (`heap_file.c:15602-15609`, the assert at 23967). New and old chain heads never collide. Abort undoes `RVOOS_INSERT`. Restart reruns `RVOOS_RECLAIM_POSTPONE`. | Level 3, reviewer 2. |
| Rejected row | Nothing is written before `ER_HEAP_OOS_OVERPASS_MAXOBJ_SIZE`. The row keeps its representation and is counted as failed, so old representations stay. | Level 3. The PR's own TC (`cbrd_27924`, FORCE_INLINE case) covers it; this review did not rerun it. |
| Index maintenance | In SA, `att_id` is non-NULL, so only indexes on changed (NULLed OID) attributes or with filter predicates are processed. Keys do not change on a representation change, because defaults come from `default_value`. | Level 3, reviewers 1 and 2. |
| Scan-cache area aliasing | `copy_recdes` lives in the `upd_scancache` area and is passed as `rec_descriptor`, so it is not read again. Nothing on the SA non-MVCC path reuses that area before `locator_update_index` reads it. The CS path uses the same pattern. | Level 3. |
| Replication and CDC | `log_does_allow_replication ()` is false in SA (`log_comm.c:272-275`), so no replication log is written. Supplemental logging is decided inside `heap_update_logical`, as in the old path. HA: not applicable. | Level 3, reviewer 1. |
| Error handling and cleanup | Every outcome of `heap_get_last_version` that is not S_SUCCESS has an error set, so `ASSERT_ERROR_AND_SET` holds. `heap_attrinfo_end`, `db_private_free_and_init` and `heap_scancache_end_modify` run on every path. A zero-attribute class is handled by `MAX (num_values, 1)`. | Level 3. |

## Coverage and verification

See [coverage.md](coverage.md). Every changed path has an owner. The shared challenge (can a user-class row reach a REC_BIGONE write branch?) went to both reviewers on different models (opus and sonnet). Both answered "no reachable path except HA apply of a pre-rule image".

Checks run:

| Check | Revision and configuration | Result | Artifact |
|---|---|---|---|
| F1 replay (coordinator) | head `e6cea5272c`, debug_gcc SA, 16 KB page default | Reproduced: exit 1, the FK error, checkdb 0 | `evidence/replay-r1.sh`, `evidence/replay-r1.txt` |
| PE-1 replay (coordinator) | same | Reproduced: 1 of 4 rows processed | `evidence/replay-r2.txt` |
| Reviewer 1 probes (FK case, deleted-reference case, control) | same | As above | [`evidence/reviewer1/`](evidence/reviewer1/) |

Not run:
- Base `7bfcaf7c8c` binaries; base attribution for F1 and PE-1 rests on source.
- SR-1/PE-2 fault injection.
- The author's `cbrd_27924` shell TC and `unit_tests/oos` ctest. The PR body reports 16/16 and 74/74.
- Full CI (`/run all`), which `cubrid-pr-flow` triggers separately.
- Large-table measurements for F5.

Disagreements settled by execution:
- Reviewer 2 stated that foreign-key checks are skipped when `n_att_id == 0`. The F1 replay disproves this: the check runs.
- Reviewer 2 called the stale `ER_HEAP_UNKNOWN_OBJECT` harmless in SA. The PE-1 replay disproves this.

## Dropped and merged candidates

- Reviewer 1: R1 → F1, R2 → PE-1, R3 → F2, R4 → F4 (merged with SR-2), R5 → F3, R6 → F5 (merged with SR-5). None dropped.
- Reviewer 2:
  - SR-1 → PE-2. It is pre-existing heap ordering, so it was moved out of the PR's findings.
  - SR-2 → F4. SR-3 → F2. SR-4 and SR-5 → F5.
  - SR-6 → the safety-fact table.
  - Rejected: an extra rewrite of system-class rows. CS already does it, and a row is rewritten only when it needs a rewrite. Not pursued.

## Budget

| Item | Value |
|---|---|
| Mode | Bounded. No user budget was given, and no hard cap was enforced. |
| Agents | 2 reviewers (combined roles, since the PR is small) plus the coordinator. No retries. |
| Reviewer 1 (systems, concurrency, HA; opus) | about 255k subagent tokens, 117 tool calls, 14.7 min |
| Reviewer 2 (storage and recovery; sonnet) | about 399k subagent tokens, 106 tool calls, 18.1 min |
| Coordinator usage | Unknown; the harness gives no telemetry for it. |
| Target per reviewer (about 40 min) | Met. Envelope not exceeded. |

## Artifacts

The run directory `~/.local/state/cubrid-code-review/runs/pr-8845-e6cea5272c/` holds `manifest.md`, `coverage.md`, `handoff.md`, `patch.diff`, `reviewer-*/report.md`, `coordinator/` and `evidence/`.
