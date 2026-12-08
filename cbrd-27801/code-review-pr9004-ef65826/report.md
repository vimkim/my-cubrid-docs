# Code review: CUBRID/cubrid#9004 [CBRD-27801] (+ CUBRID/cubrid-testcases#4789)

**Goal:** first review of [CUBRID/cubrid#9004](https://github.com/CUBRID/cubrid/pull/9004), "Fix HA replication stopping at an UPDATE of a row with OOS values under a composite primary key" (author H2SU), together with its testcase PR [CUBRID/cubrid-testcases#4789](https://github.com/CUBRID/cubrid-testcases/pull/4789).

**Most consequential result:** the fix works as described. At the reviewed head, every OOS replication item (`RVREPL_OOS_INSERT`, `RVREPL_OOS_REUSE`, `RVREPL_DUMMY_OOS_RECORD`) written for an UPDATE of a composite-PK row carries a non-empty, correctly typed RK key:

- HA reviewer probe: 37 of 37 items non-empty at head; 13 of 27 items empty at base.
- Coordinator replay: 19 of 19 items non-empty at head.

The reviewers found no defect in the change.

## Verdict and follow-up

- **Verdict:** `no-confirmed-findings`.
- **Follow-up review required:** `no`.
  - Every assigned path and invariant has evidence.
  - The one remaining runtime gap is that no reviewer ran a real master→slave apply. It is not material:
    - the key the master now writes is byte-identical to the key of the following `RVREPL_DATA_UPDATE` item, which slaves already apply;
    - the slave consumer skips the key lookup for OOS items (source, level 3);
    - the PR's own 2-node `sync:sync` table covers that run.
- **Merge readiness:** not assessed here. It depends on CI, the TC Merge Gate, and the PR approval gate.

### Snapshot

| Item | Value |
|---|---|
| Base (PR `baseRefOid`) = merge base | `1232b013953eefdba0fafe2610ded23443a572a2` |
| Head | `ef6582603305cd5facdb5b1e08057b2b3ad92e8d` |
| Comparison | `git diff 1232b013953eefdba0fafe2610ded23443a572a2 ef6582603305cd5facdb5b1e08057b2b3ad92e8d` |
| Patch sha256 | `aefcff7ff0127fc2cc4a43143f213459355e25117ab4cd25da50f3be49ec321c` |
| Changed paths | `src/transaction/locator_sr.c` (+13/−9), one hunk in `locator_update_index ()` |
| TC PR head | `0d7fd88601e7b036bce6d332db4e77b7c8d70465` (`sql/_36_guava/cbrd_27801/{cases/cbrd_27801.sql, answers/cbrd_27801.answer}`, +307) |
| Recheck before finalizing | Both PRs unchanged at the SHAs above (2026-12-08). |

## What changed

[`locator_update_index ()` OOS block](https://github.com/CUBRID/cubrid/blob/ef6582603305cd5facdb5b1e08057b2b3ad92e8d/src/transaction/locator_sr.c#L11472-L11511):

| | Before | After |
|---|---|---|
| When the RK key is rebuilt | Only when the index loop left `new_key == NULL` | Always |
| How it is rebuilt | `heap_attrvalue_get_key (..., NULL)`, with no domain | `heap_attrvalue_get_key (rk_btid_index, ..., &key_domain)` |
| MIDXKEY domain | None, so `or_pack_mem_value` packs no key and the slave's `repl_key_unpack_log` rejects the length-0 key with -1040 | `key_domain` attached to the MIDXKEY |

## Confirmed findings

None.

## Non-blocking notes on the engine PR

1. **N1, PR description:** the test table counts "an UPDATE that moves a row to another partition" as NOK→OK. A cross-partition UPDATE goes through `locator_update_force` → `locator_move_record` (`locator_sr.c:7275-7340`), which is an INSERT into the new partition plus a delete from the old one. It never reaches the patched block.
   - At base, INSERT-path OOS items already had non-empty keys (HA probe: all 13 empty items on base are UPDATE-path items).
   - So the before-fix NOK in that scenario comes from the in-partition UPDATE run in the same scenario.
   - Suggest correcting the row's wording. This does not affect the code.
2. **N2, pre-existing, outside the diff:** at the `error:` label, `pr_free_ext_value (repl_old_key)` ([locator_sr.c:11571-11574](https://github.com/CUBRID/cubrid/blob/ef6582603305cd5facdb5b1e08057b2b3ad92e8d/src/transaction/locator_sr.c#L11571-L11574)) also runs when the post-loop rebuild at 11437-11466 set `repl_old_key` to `&old_dbvalue` (stack) or into `old_attrinfo`.
   - Effect: in debug, an `area_free` assertion abort; in release, `ER_AREA_ILLEGAL_POINTER` replaces the real error.
   - Preconditions: the loop skipped the RK index, and a later `goto error` happens.
     - The loop skips the RK index only for an MVCC-disabled class (att_id filter at 11073) or for a filtered unique RK, which needs `ha_enable_replication_option`.
     - A later `goto error` means an OOM or OOS-read failure in the key rebuild, or a `repl_log_insert` failure.
     - A plain PK on an MVCC class is never skipped.
   - The patch makes the rebuild error branch (11482-11486) reachable on every OOS UPDATE instead of only when `new_key == NULL`. Exposure widens slightly; the defect itself is older than the patch.
   - Source-only (level 3); not reproduced. Suggest a separate issue: free `repl_old_key` the way the success path at 11518-11526 does.
3. **N3, optional:** the RK key is now built twice per OOS UPDATE, once in the loop and once in the block. For an OOS-valued key column this repeats an OOS read of pages the transaction just wrote. This cost is source-based and not measured, and not material next to the heap, B-tree and log work. Reusing the loop's RK key would avoid it.

## Safety facts and effects outside the diff

| Fact | Owner | Evidence | Level |
|---|---|---|---|
| `new_dbvalue` is NULL when the new `db_make_null` overwrites it, so no midxkey buffer leaks. | Systems + HA (Q1) | Every loop iteration clears `&new_dbvalue` at 11419-11423, every `continue` precedes the key build, and `heap_attrvalue_get_key` asserts `DB_IS_NULL` on entry (`heap_file.c:17229`). | 3 |
| The rebuilt key is owned correctly and does not dangle. | Systems + HA (Q1) | `repl_log_insert_internal` packs the key synchronously into its own buffer (`replication.c:~530-555`). The block clears `&new_dbvalue` at 11506-11510. A single-column key points into `new_attrinfo`. `key_domain` is cached by `tp_domain_cache`. | 3 |
| The OOS item key is encoded like the row item key. | Systems, HA | Same producer (`heap_midxkey_key_get`: attribute domains + `asc_desc`) as `repl_old_key` for `RVREPL_DATA_UPDATE` (11437-11466). Runtime: OOS and row keys are byte-identical except in key-changing UPDATEs, where the OOS item holds the new key. | 5 |
| No path still emits an empty OOS key. | HA | Producers are only INSERT (`locator_add_or_remove_index_internal`) and this UPDATE block. MERGE, multi-row and FK-action child updates go through `locator_update_index`; partition move goes through INSERT. Runtime: 0 empty keys at head over normal, multi-row, MERGE, FK-action, in-partition and cross-partition, multi-chunk, OOS key column, and DESC + varchar keys. | 5 |
| The slave applies a valid key. | HA | `repl_key_unpack_log` rejects only `key_length <= 0` (`replication_key.c:320`). `xlocator_repl_force` checks the RK digest, and OOS items skip the key lookup. No slave was run by the reviewers. | 3 |
| Log and wire format do not change; an unfixed slave accepts the fixed master's log. | HA | Only the key field goes from 0 bytes to a packed key that DATA items already carry. Logs written before the fix stay unappliable, as the PR's Remarks say. | 3 + 5 |
| The stale-key claim is correct (secondary fix). | Systems, HA | At base, `t_x1` (single-column PK + secondary index) logged the secondary-index value `0x4e` as the OOS key. At head it logs the PK `0x3e8`. | 5 |
| No WAL, undo/redo, lock or latch change. | Systems | `repl_log_insert` only appends to the transaction-private `tdes->repl_records`. The rebuild takes no lock, and its OOS read uses the same latch pattern as the loop. Replication is off in SA_MODE. | 2 |

## Coverage and verification

Full table: [coverage.md](coverage.md).

Checks run:

| Check | Revision / config | Result | Artifacts |
|---|---|---|---|
| Debug build `debug_gcc`, non-unit-test targets plus install | head `ef65826` (`11.5.0.3290-ef65826`) and base `1232b01` (disposable worktree, deleted) | Passed for engine targets. The full build fails in `unit_tests/oos` on both base and head (pre-existing, O1). | `evidence/ha/build-identity.txt` (local) |
| `cubrid-static-check 1232b01395..ef65826033` | `compile_commands.json` from `build_preset_debug_gcc` | 0 new cppcheck, 0 new clang-tidy bugprone, 0 new CPD; `locator_update_index` length 705→709 | [evidence/static-check.out](evidence/static-check.out) |
| Single-node HA (`ha_mode=on`, heartbeat) replication-log key probe, `csql -C -i tc.sql` + `extra*.sql`, log scanned with `replscan.py` | head and base | Head: 37/37 OOS items non-empty. Base: 13/27 empty, all on the UPDATE path. csql output identical on head and base. | [head](evidence/head-replscan.txt), [base](evidence/base-replscan.txt), [FK](evidence/head-replscan-fk.txt), [multi-chunk](evidence/head-replscan-big.txt), [probes](evidence/probe/) |
| Coordinator replay of the head probe: fresh DB `rp27801`, `tc.sql` (TC #4789 cases 1-11) | head `ef65826` debug | 19 OOS items, 0 empty. First `RVREPL_OOS_REUSE` key `0002011d…0100000001000000` equals the reviewer's. | [evidence/coordinator-replay-replscan.txt](evidence/coordinator-replay-replscan.txt) |
| TC rules check `cubrid-tc-rules-check` on a scratch reconstruction of #4789 | testcases `origin/develop` `5ccd48f0` + diff | PASS, 0 errors, 0 warnings | reviewer-tc report |

Not run:
- A 2-node master→slave apply. The PR's table claims it.
- Release-build probe.
- Error injection for N2.

## Testcase PR #4789

Verdict: acceptable, no blocking findings. Reviewer: TC seat. The coordinator confirmed the items marked † by reading the diff.

- Placement (`sql/_36_guava/cbrd_27801/`), header and Coverage labels, cleanup, determinism (ORDER BY on unique keys, `has_oos` masks bit 0x08), and 59 statements against 59 answer blocks all conform. All six md5 values were recomputed independently.
- The inline target of 4060 B at 16 KB pages holds (`unit_tests/oos/sql/test_oos_sql_boundary.cpp:405`). The 5000 B and 5107 B values go out of row at every supported page size.
- Detection depends on QA ha_repl. On a single-node sql run the output is the same before and after the fix. ha_repl drops these SELECTs and compares all tables that have a PK after each DML (CTP `SQLFileReader` / `Test.getCheckSQLForDML`). Acceptable, and the PR says so.

Non-blocking suggestions:

| ID | Location | Suggestion |
|---|---|---|
| T1† | `cases/cbrd_27801.sql:11-13` | The header says the printed rows are compared with the slave. ha_repl in fact compares its own dump of PK tables. Reword, and note that the comparison depends on each table keeping its PK. |
| T2† | `cases/cbrd_27801.sql:86` | The cross-partition UPDATE (`set p = 20`) goes through `locator_move_record` (INSERT path), not the fixed block. Add a comment. |
| T3† | `cases/cbrd_27801.sql:8` | "Every UPDATE path" over-claims: `INSERT … ON DUPLICATE KEY UPDATE` is not covered. Soften the wording or add a case. |
| T4† | `answers/cbrd_27801.answer` | Created with `new file mode 100755`; the sibling answers are 644. |
| T5 | PR metadata | The title is still the bot default "Draft: TC changes for PR …", and the JIRA link comes after the engine PR. `sql/AGENTS.md` asks for the title to be replaced before merge. |
| T6 | Cases 3–11 | Before-fix NOK is shown only by the engine PR's separate runs, because the slave stops at Case 2. Optional: map each case to the engine scenario table. |
| T7 | Controls | The negative controls in the engine PR's table (single-column PK, composite PK without OOS, composite PK + trailing secondary index) are not in the TC. Optional. |

## Unverified risks and dropped candidates

- **No material unverified risk.**
- **Systems seat:** 4 pre-existing items (P1–P4).
  - P1 is kept as N2.
  - P2 (OOM-only leaks in `heap_attrvalue_get_key`) and P3 (`ER_FAILED` masks the callee's error) were dropped as pre-existing and negligible.
  - P4 (INSERT-path OOS key domain set only through `btree_insert`) was dropped: it is a hypothesis outside the diff, and the HA probe showed non-empty INSERT-path keys at base and head.
  - 5 rejected hypotheses, with evidence in its report.
- **HA seat:** 0 candidates. It reported 4 pre-existing observations, A–D:
  - D duplicates N2.
  - A and C are below (O1, O2).
  - B, the stale `log_repl_data_dump` layout that makes `diagdb -d 8` print wrong keys, is an observation only.
- **TC seat:** 0 P1. P2-1, P2-2 and P3-1…9 were folded into T1–T7. P3-6 (Case 10 label wording), P3-8 (no `run_cci` evidence) and P3-9 (partition-name style) were dropped as cosmetic.

### Pre-existing observations outside this PR

| ID | Observation | Status | Evidence |
|---|---|---|---|
| O1 | The debug unit-test build breaks on develop: `unit_tests/oos/test_oos_vacuum_server.cpp:1243` (and `test_oos_real_vacuum_server.cpp`) call `heap_alloc_new_pages` with 5 arguments, while `heap_file.h:886-887` declares 6 since `f4c1a82107` (CBRD-27761). | Still present on `origin/develop` (checked 2026-12-08). Base and head both fail. | Coordinator `git show origin/develop:…` check |
| O2 | One vacuum-worker debug assertion during a DROP-after-FK-update probe: `btree_vacuum_object` → `btree_fix_root_for_delete` → `pgbuf_fix_debug` → `disk_is_sector_reserved` `__assert_fail` (`disk_manager.c:4394`). The server then crash-looped in recovery. | Not reproduced in 7 head reruns or 7 base reruns. The stack has no replication frame and the hunk touches no B-tree, vacuum or disk code. Unattributed. Worth a separate look. | [evidence/crash-o2-stack.txt](evidence/crash-o2-stack.txt) |

## Budget accounting

- **Mode:** bounded. No explicit limit was given and no hard cap was enforced. Targets were prompt-level only.
- **Agents:** 3 reviewer seats, all in-process subagents on account slot ai3. No retries and no nested agents.

| Seat | Model | Target | Wall time | Tool calls | Subagent tokens | Status |
|---|---|---|---|---|---|---|
| Systems | opus | ~45 min | ~4.5 min | 35 | ~114k | complete |
| HA | sonnet | ~90 min | ~34 min wall (its own report says Part B ran about 75 min against a 50 min target) | 219 | ~136k | complete |
| TC | sonnet | ~30 min | ~11 min | 89 | ~287k | complete |

- **Coordinator:** about 1 hour, including one runtime replay. Usage was not measured.
- **Measurement:** token totals come from harness notifications. Account-wide attribution is unavailable.

## Artifacts

- [manifest.md](manifest.md) and [coverage.md](coverage.md).
- Reviewer reports: [systems](reviewer-systems/report.md), [ha](reviewer-ha/report.md), [tc](reviewer-tc/report.md). The coordinator saved each reviewer's returned text.
- Local run directory, with raw logs and the build/run evidence that was not published: `/home/vimkim/.local/state/cubrid-review-flow/runs/cubrid-cubrid-pr-9004-ef6582603305/`.
