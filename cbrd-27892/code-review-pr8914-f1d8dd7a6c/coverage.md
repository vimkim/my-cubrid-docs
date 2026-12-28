# Coverage Matrix: CUBRID/cubrid#8914 (CBRD-27892) at `f1d8dd7a6ccd`

- **Comparison:** `60f8fbe6a6638e51792b55a6ad44fd1ddc51afe7..f1d8dd7a6ccd7a5ce5d8298dbe6ba87d680fb7d1` (20 files, +1076 / -88)
- **Overall source coverage:** Complete across all 20 changed files.
- **Overall execution coverage:** Partial (`debug_gcc` head built & installed; U1, delta mixed `CFILE`+`CLOB`, N3 archive/savepoint, `PROMOTE PARTITION`, and `F1` CS_MODE crash + control executed; `CF-2` temp-OID failure before OID assignment and `REC-1` `EACCES` / `S1` cloning probe remain source-level).

## Per-path and per-invariant coverage

| Path(s) | Primary Reviewer | Key Invariants Checked | Evidence & Result | Remaining Action |
|---|---|---|---|---|
| `src/object/object_template.c` | Concurrency (Q1), Systems (Q1) | U1 re-fetch condition (`mobj != NULL && object->object != mobj`), ABA pointer reuse, class updates, nested templates, `is_same_lob` | Level 3 source + Level 5 SA/GDB/Valgrind (`probe-u1-sa.out`, `probe-u1-gdb.out`, `probe-u1-valgrind-check.txt`): U1 fixed; `CF-3` (P3) ABA hardening noted | None for U1; optional P3 hardening (`!WS_ISDIRTY(object)`) |
| `src/transaction/locator_cl.c` | Concurrency (Q1), Systems (Q1) | `decache_lob` on `LC_FLUSH_INSERT` / `LC_FLUSH_UPDATE_PRUNE`, `ws_set_lock(..., NULL_LOCK)`, `locator_internal_flush_instance` retry | Level 5 CS_MODE crash (`probe-cf1-cs.out`, `probe-cf1-coredump-excerpt.txt`): **F1 (P1) confirmed**; `CF-2` inconclusive in `probe-cf2-cs-gdb.out` | **Required:** Fix `F1` (and `CF-2` via `locator_mflush_force`) and re-verify |
| `src/object/elo.c`, `src/object/elo.h`, `src/compat/db_elo.c` | Recovery (Q2), Systems | `reuse_deleted`, `elo_file_is_missing`, OOM `er_errid()`, `es_delete_file` on `lob_locator_add` failure, `db_private_alloc` before move | Level 3 source + Level 4 SA `probe-delta-sa.out`: N3 resolved; `REC-1` P3 non-`ENOENT` note | None blocking |
| `src/storage/heap_file.c`, `src/storage/heap_file.h` | Storage (Q2), Recovery (Q2) | `heap_lob_owner_class`, `heap_lob_copy_to_column_dir`, `heap_relocate_workspace_lob*`, `heap_prepare_record_keep_header`, `heap_object_relocate_lobs`, `heap_attrinfo_set_uninitialized` | Level 3 source + Level 4 SA (`probe-delta-sa.out`, `probe-promote-sa.out`): older-version `ces_NNN`, `PROMOTE`, `DROP` pass; `S1` (P3) & `REC-3` (P3) noted | None blocking (`heap_file.c` base cppcheck timed out at 180s) |
| `src/transaction/locator_sr.c` | Storage (Q2), Concurrency | `locator_finalize_oos_record`, `locator_resolve_internal_lob_dml_slots` (5 callers), `xlocator_relocate_lobs`, `locator_fetch_object` | Level 3 source + Level 4 SA `t_mix` + Level 5 `F1` crash at `:2929`; `S1` (P3), `N5` (P3) | None blocking (crash originates from `locator_cl.c`) |
| `src/transaction/transaction_transient.{cpp,hpp}` | Recovery (Q2) | `xtx_has_lob_locator`, `CBRD-28725` interaction, `tx_lob_locator_clear` rollback behavior | Level 3 source + Level 4 SA savepoint rollback (`probe-delta-sa.out`); `REC-2` / N2 (P3) | None blocking |
| `src/storage/es_posix.{c,h}` | Systems, Recovery | `es_os_move_file_noreplace_abs` (`link`/`unlink`, `ENOSYS` fallback, `EEXIST` retry, `errno`), `ES_POSIX_DIR_PREFIX` | Level 3 source + `debug_gcc` build & runtime moves: clean; `N9` (P3) | None |
| `src/query/execute_schema.c` | Systems | `do_promote_partition_list`: `has_lob` before `do_promote_partition`, `sm_flush_and_decache_objects`, log-applier exclusion | Level 3 source + Level 4 SA `probe-promote-sa.out`: pass | None |
| `src/base/xserver_interface.h`, `src/communication/network*` | Systems | `NET_SERVER_LC_RELOCATE_LOBS` wire ordinal after `NET_SERVER_INTERNAL_LOB_READ`, `CHECK_DB_MODIFICATION \| IN_TRANSACTION`, CS/SA branches | Level 4 (`debug_gcc` build + CS_MODE RPC): clean | None |

## Shared adversarial challenges

| Challenge | Question | Seat 1 | Seat 2 | Agreement & Coordinator Adjudication |
|---|---|---|---|---|
| **Q1** | Is the U1 fix (`object_template.c:2646-2648`, `locator_cl.c:4931-4945, 5254`) airtight against ABA, lock/dirty drift, class updates, nested templates, and retry? | Concurrency (`Gemini Neon (XHigh)`) | Systems (`Gemini Neon (High)`) | Both cleared original U1 UAF, class update, nested templates, and retry, and independently flagged `CF-2`/`SYS-2` (failed `LC_FLUSH_INSERT` lock reset). Concurrency additionally found **CF-1 (`F1`, confirmed P1 crash)** and `CF-3` (P3 ABA `dirty==0`), while Systems proposed `SYS-1` (disproved at `locator_cl.c:3749`). |
| **Q2** | Is the `lob_locator` + relocation state machine sound for older-version `ces_NNN`, savepoint + archive, missing files, mixed `BLOB`+`BFILE`, and partial flush failures? | Recovery (`Gemini Neon (XHigh)`) | Storage (`Gemini Neon (High)`) | Both cleared Q2.1 (`ces_NNN` `SET b = b`), Q2.2 (savepoint + archive), and `0422005b2f` (mixed `BLOB`+`BFILE`). Storage raised `S1` (P3, already accepted in PR Remarks); Recovery raised `REC-1` (P3 non-`ENOENT` stat error, already disclosed in PR Remarks) and retained `REC-2` (N2) / `REC-3`. |

## Static analysis coverage limit

- `cubrid-static-check` (`evidence/static-check.md`, exit 1): `cppcheck` timed out after 180s on base `src/storage/heap_file.c`, leaving 18 head-side cppcheck findings in `src/storage/heap_file.c` uncompared against base. `clang-tidy` (`bugprone-*`) and `PMD CPD` completed with 0 new findings.
