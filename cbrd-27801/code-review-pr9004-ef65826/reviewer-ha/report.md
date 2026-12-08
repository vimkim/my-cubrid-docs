# HA reviewer report — CUBRID/cubrid#9004 [CBRD-27801]

Reviewer: in-process subagent (sonnet), also the build/runtime owner. Saved by the coordinator (HTML entities unescaped; content otherwise as returned). `E` = `/home/vimkim/.local/state/cubrid-review-flow/runs/cubrid-cubrid-pr-9004-ef6582603305/evidence/ha/`.

Coverage: **complete** for Part A and Part B, with one gap: no real master→slave apply run (slave side is level 3, source). The patch produces the intended replication keys at runtime (level 4/5). No defect found in the patch.

## 1. Pinned identity
- HEAD `ef6582603305cd5facdb5b1e08057b2b3ad92e8d`; `git status --short` empty at start and end; base = merge base `1232b013953eefdba0fafe2610ded23443a572a2`.
- Head binary: `CUBRID 11.5.0 (11.5.0.3290-ef65826) (64bit debug build for Linux)`, preset `debug_gcc`. Base binary: `11.5.0.3288-1232b01` in a disposable worktree (deleted).

## 2. Inspected paths (head, read-only)
- `src/transaction/locator_sr.c`: `locator_update_index` (patched 11472-11510, loop 11100-11413, post-loop RK block, `error:` to ~11585), `locator_add_or_remove_index_internal`, `xlocator_repl_force`, `locator_oos_repl_rcvindex`, `locator_check_primary_key_update`, `locator_move_record`.
- `src/transaction/replication.c`: `repl_log_insert_internal` (408-681, packing ~555), `repl_log_insert`, `repl_is_oos_item`.
- `src/object/object_representation.c`: `or_pack_mem_value` (NULL-domain early return ~5120). `src/object/object_domain.c`: `tp_domain_resolve_value`.
- `src/base/replication_key.c`: `repl_key_unpack_log` (301-390; rejects `*key_length <= 0` at 320).
- `src/transaction/log_applier.c`: `la_make_repl_item`, `la_repl_add_object`, `la_apply_oos_insert_log`, dispatch 7296-7312.
- `src/storage/heap_file.c`: `heap_midxkey_key_get`, `heap_attrvalue_get_key` (17218, asserts `DB_IS_NULL(db_value)`).
- `src/storage/btree.c` 33111, 36705 (domain attach); `src/storage/heap_oos.cpp`; `src/transaction/log_manager.c` `log_repl_data_dump` (6468).

## 3. Invariants
- I1: every `RVREPL_OOS_*` item of a composite-RK UPDATE carries a non-empty packed key.
- I2: that key is the new RK value with the index key domain, so it unpacks on the slave.
- I3: only the INSERT path and this UPDATE path produce OOS repl items.
- I4: no leaked or dangling key buffer after the patched block, on success or error.
- I5: no wire/log format change; only the key field changes, from 0 bytes to a valid packed key.
- I6: the claimed secondary fix holds: the OOS item no longer carries a stale secondary-index key.

## 4. Safety facts
| # | Fact | Level |
|---|---|---|
| S1 | Root cause: `heap_attrvalue_get_key(..., NULL)` returns a MIDXKEY with domain NULL; `or_pack_mem_value` packs key length 0. | 3 + 5 (base log) |
| S2 | At head, every `RVREPL_OOS_INSERT` / `RVREPL_OOS_REUSE` / `RVREPL_DUMMY_OOS_RECORD` item in a composite-PK UPDATE has a non-empty key (37/37). | 5 |
| S3 | The OOS item carries the new RK key. It equals the row item's key, except in key-changing UPDATEs, where the row item carries the old key. | 5 |
| S4 | Domain from `heap_midxkey_key_get` (attribute domains + `asc_desc`), the same producer as the `RVREPL_DATA_UPDATE` old key (11437-11466). INSERT gets its domain from `btree_fix_root_for_insert`. DESC and varchar keys unpacked to the correct length. | 3 + 5 |
| S5 | Producers: only INSERT and this UPDATE path. MERGE, ODKU, multi-row and FK-action child go through `locator_update_force` → `locator_update_index`. Partition move = INSERT into the new partition + delete from the old. The FK-action swap of `thread_p->oos_oids` is restored before the block. `RVREPL_DATA_DELETE` writes no OOS item. | 3; 5 for MERGE, FK, partition |
| S6 | Slave consumer: `repl_key_unpack_log` rejects length 0 with -1040 (the PR's symptom). `xlocator_repl_force` only unpacks the key and checks the RK digest. OOS items (`LC_FLUSH_INSERT_OOS`) skip the key lookup. A non-empty valid key is enough. | 3 (no slave run) |
| S7 | Leak/dangling (Q1): `db_value` must be NULL on entry, and the loop clears `new_dbvalue` per iteration (11419-11422). The new `db_make_null` therefore leaks nothing. The key is packed synchronously. Afterwards `&new_dbvalue` is cleared, or the key points into attrinfo and is not owned. On failure the callee cleans up (CBRD-26769 note). | 3 |
| S8 | Compatibility: logs a pre-fix master already wrote (key length 0) stay unappliable on any slave (PR Remarks correct; such records seen in the base log). No format change. An unfixed slave accepts the fixed master's output, because DATA items already carry the same packed key. | 3 + 5 |
| S9 | Secondary fix: base wrote the secondary-index value (tag 78 = `0x4e`) as the OOS item key of `t_x1` (PK 1000 = `0x3e8`). Head writes the PK. | 5 |

## 5. Runtime probe
- Environment: one node on host `dev2`, `ha_mode=on`, `cubrid heartbeat start` → `registered_and_active`, `stored_procedure=no`.
  - DBs: head `ha27801`/`ha27801b`, base `hab27801`.
  - Every daemon and csql run went through `probe/launch.py`: stdin from `/dev/null`, output to regular files, a deadline, no `pkill`.
- Method:
  - Run each SQL probe through csql (`csql -C -u dba -i <probe>.sql <db>@localhost`, from the worktree, under `direnv exec .`).
  - Copy the active log (`*_lgat`) after the commits.
  - Scan the `LOG_REPLICATION_DATA` payloads with `probe/replscan.py`, which decodes `[int key_len][int name_len][name][pad8][key]` after `LOG_REC_REPLICATION`.
  - `diagdb -d 8` is unusable here because of a stale dump layout (pre-existing, see 8B).
- Probes (`E/probe/`):
  - `tc.sql`: TC #4789 cases 1-11.
  - `extra.sql`: single-column PK + secondary index `t_x1`; composite PK + FK on the same columns.
  - `extra2.sql`, `extra3.sql`: DDL error checks and update/delete.
  - `extra4.sql`: FK-action UPDATE with OOS values, then drops.
  - `extra5.sql`: multi-chunk OOS value; DESC + varchar key.
- All runs returned launcher exit 0. After stripping timings, the csql output of `tc`, `extra` and `extra5` is identical between head and base, so functional behavior did not change. The only errors are the two expected DDL rejections, identical on both builds.

| Build | OOS items | Empty key | Non-empty key |
|---|---|---|---|
| Head | 37 | 0 | 37 |
| Base | 27 | 13 | 14 |

- The 13 empty-key items on base are all UPDATE-path items: `OOS_INSERT` 8, `OOS_REUSE` 4, `DUMMY_OOS_RECORD` 1. The INSERT-path OOS items on base are non-empty.

Raw excerpt (`UPDATE t_cpk SET tag='b' WHERE id=1`):
```
base: off=3038600 RVREPL_OOS_REUSE  class=dba.t_cpk payload_len=40 packed_key_len=0 key_hex=
base: off=3038688 RVREPL_DATA_UPDATE class=dba.t_cpk payload_len=64 packed_key_len=28 key_hex=0002011d0000008100000001000000000304080c0100000001000000
head: off=3033392 RVREPL_OOS_REUSE  class=dba.t_cpk payload_len=64 packed_key_len=28 key_hex=0002011d0000008100000001000000000304080c0100000001000000
head: off=3033504 RVREPL_DATA_UPDATE class=dba.t_cpk payload_len=64 packed_key_len=28 key_hex=0002011d0000008100000001000000000304080c0100000001000000
```
- Multi-chunk: base `RVREPL_DUMMY_OOS_RECORD class=dba.t_big ... packed_key_len=0`; head `packed_key_len=28`.

Secondary fix (`t_x1`, `UPDATE tag=78 WHERE id=1000`):
```
base: RVREPL_OOS_REUSE  key_hex=00020100000000000000004e   (0x4e = 78, the tag value)
base: RVREPL_DATA_UPDATE key_hex=0002010000000000000003e8  (0x3e8 = 1000)
head: RVREPL_OOS_REUSE  key_hex=0002010000000000000003e8
```
- Key-changing UPDATEs at head carry the new key in the OOS item and the old key in the row item:
  - `t_cpk`, k 1→9: OOS `...0300000009000000`, row `...0300000001000000`.
  - `t_fp`, FK-action parent, k 1→5 (seen twice): OOS `...0100000005000000`, row `...0100000001000000`.
  - `t_cpk_key`, OOS key column, key payload 5136 B: OOS `d4d4...`, row `a1a1...`.
- The other 33 head OOS items have a key identical to the following row item.
- Every scenario writes non-empty keys at head: normal, multi-row, MERGE, FK-action child (`t_fc`, single-column PK, key length 12), in-partition and cross-partition (`t_cpk_part__p__p0`/`p1`), multi-chunk (`t_big`, including the boundary item), OOS key column (`t_cpk_key`), DESC + varchar (`t_desc`).
- Static check (`E/static-check.out`, exit 0) for `1232b01395..ef65826033`: cppcheck 0 new, clang-tidy bugprone 0 new, PMD CPD 0 new. Lizard flags nothing (`locator_update_index` CCN 124, length 705 → 709).

## 6. Cleared risks
- An empty key still emitted on a path the patch missed: cleared (level 3 + 5).
- A `new_dbvalue` leak: cleared (S7).
- A wrong key or domain for DESC, varchar, multi-chunk, or OOS key columns: cleared (level 5).
- A format break for an unfixed slave: cleared (level 3); limit: no slave was run.

## 7. Candidate findings
None, reproduced or source-only. Observation: the RK key is now built twice per OOS UPDATE (in the loop and in the block). For an OOS key column that may re-read OOS chunks. The old code already did this when `new_key` was NULL. Not measured.

## 8. Pre-existing issues (not caused by the PR)
- **A.** Debug unit-test build break on develop:
  - `unit_tests/oos/test_oos_vacuum_server.cpp` and `test_oos_real_vacuum_server.cpp` call `heap_alloc_new_pages` with 5 args, but `src/storage/heap_file.h:886` declares 6 (commit `f4c1a82107`).
  - The full configure-build-install fails on both base and head (`E/build.err`, `E/base-build-targets.err`).
  - Non-unit-test targets were built via `cubrid-build-coordinator target <t>` and installed. `just install` exits 1 at the unit_tests `cmake_install` (`E/install.err`).
- **B.** `log_repl_data_dump` (`log_manager.c:6468`) uses a stale layout, so `cubrid diagdb -d 8` prints garbage keys (`E/head-diagdb.err`).
- **C.** One unattributed vacuum debug-assert crash:
  - Stack: `btree_vacuum_object` → `btree_delete_internal` → `btree_fix_root_for_delete` → `pgbuf_fix_debug` → `pgbuf_is_valid_page` → `disk_is_sector_reserved` `__assert_fail` (disk_manager.c:4394).
  - It hit during `extra4.sql` (FK-action updates, then DROP TABLE). The server then crash-looped on restart, because recovery reruns vacuum.
  - Evidence: `E/cub_server_20261208161634.474.coredump`, `E/head-crash-loop/`, `E/head-extra4-csql.err`.
  - Not reproduced afterwards: on head, `extra4` ×4 and the `extra2`/`extra3`/`extra4` sequence ×3 on a fresh DB; on base, `extra4` ×4 and the same sequence ×3.
  - The stack has no replication frame, and the hunk touches no btree, vacuum or disk code. Judged a debug-only DROP/vacuum race, not proven.
- **D.** The `error:` label calls `pr_free_ext_value (repl_old_key)` when `repl_old_key` may be `&old_dbvalue` (on the stack). Requires a later `goto error`. Source-only. The patch neither adds nor removes this exposure.

## 9. Unresolved
| Question | Cheapest check |
|---|---|
| Does a real slave `applylogdb` apply these items and keep running? (S6 is source-only.) | 2-node HA: run `tc.sql`, then check that a marker row committed afterwards reaches the slave and that there is no -1040. The PR's own table claims this on 2-node sync:sync. |
| Is crash C pre-existing? | Replay `tc`, `extra` … `extra4` many times on base. |
| Does a failed OOS read in the patched block fail cleanly? | Error injection (reaches 8D). |

## 10. Budget
- Part A about 40 min; Part B about 75 min (over the 50 min target, because of the base comparison and the crash-C repeats).
- No agents spawned; nothing posted or pushed.

## 11. Cleanup
- Every master and server started was stopped (`cubrid heartbeat stop` + `cubrid service stop`) and confirmed gone with `ps -p`.
- DBs `ha27801`, `ha27801b` and `hab27801` deleted via `just db::delete`.
- `.cub-workenv/conf/cubrid.conf` and the install `cubrid_ha.conf` restored byte-for-byte (`cmp` OK).
- Base worktree `/home/vimkim/gh/cb/CBRD-27801-review-base`, its install, and its branch deleted (the tip `1232b01395` is an ancestor of origin/develop).
- `/home/vimkim/gh/cb/CBRD-27801` is clean at `ef6582603305`.
