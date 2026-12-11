# Engine-boundary review of CUBRID/cubrid#8974

The change is correct, and I found no defect it introduces. Every decoder that can see a catalog instance row handles 1-, 2- and 4-byte offsets. The other 4-byte-only asserts sit on paths that read only class records.

## Pinned identity

- `git -C /home/vimkim/gh/cb/CBRD-28600 rev-parse HEAD` returned `8a56c8717501a89358cbd1e5dbd9b7a58d2a1818`.
- The merge-base of `8af5558c64ae…` and `8a56c871…` is `8af5558c64ae102e2148f75e33bfb8a44797ff01`.
- The worktree status is clean before and after my work.
- The diff is one file, `src/storage/catalog_class.c` (+4/−2). It replaces `/* header */` and the assert at line 3371 with a comment at lines 3370–3373.
- PR commits are `f10c2192ed` (widens the assert to include 1-byte) and `8a56c87175` (deletes it).
- Evidence directory: `/home/vimkim/.local/state/cubrid-code-review/runs/pr-8974-8a56c871/reviewer-engine-boundary/evidence/`.
- I read the brief at `/home/vimkim/.local/state/cubrid-review-flow/drafts/cubrid-cubrid-pr-8974-8a56c871…/brief.md` first. It was truncated partway through the CI section, so I did not see the rest.

## Verdicts

- **Q1 (every reader handles 1-, 2- and 4-byte offsets):** yes. The only hand-written decoder of catalog instance rows is `catcls_get_or_value_from_buffer`, and it already reads the variable table with the row's own offset size. No other site that a catalog instance row can reach asserts or assumes 4-byte.
- **Class records:** the author's claim holds. compactdb pass 1 never rewrites them, and the generic writer is never applied to them.
- **Concurrency:** the change touches no locking, latching or visibility.
- **HA:** not applicable. Catalog row changes are not replicated as rows, and compactdb `-S` runs offline.
- **Precedent:** CBRD-24505 (`1787a1139`) touched only this same reader, so there is nothing further to mirror.

## 1. Consumer impact: the other 4-byte-only asserts

### Whether compactdb or the generic writer can touch a class record

Evidence level 3 (complete source path argument).

- **Class list.** compactdb pass 1 builds its list with `locator_get_all_mops (sm_Root_class_mop, …)` (`src/executables/compactdb.c:217`). That list includes system classes such as `_db_*`.
- **Root class skipped.** The loop skips the root class (`compactdb.c:249`).
- **Instances only.** `process_class` fetches instances of each listed class from that class's own heap. Class records are instances of the root class, so none is ever fetched.
- **Only caller.** The generic writer `desc_obj_to_disk` has exactly two callers, both in `disk_update_instance` (`compactdb.c:701` and `:718`).
- **Offset size choice.** `object_disk_size` (`src/loaddb/load_object.c:222-285`) starts at 1 byte, steps up to 2 when the row exceeds 127 bytes, and to 4 above 32767.
- **Class writers.** Class records are written by `tf_class_to_disk`, which forces 4-byte offsets (`src/object/transform_cl.c:4599`). Client instance writes go through `tf_mem_to_disk` (`locator_cl.c:4386` and `:4462`), and class flushes go through `tf_class_to_disk` (`locator_cl.c:4262` and `:4349`).
- **Catalog writer.** The catalog writer `catcls_put_or_value_into_buffer` also forces 4-byte offsets (`catalog_class.c:3246`).

### Inventory of the 4-byte-only sites

| Site | Input | Verdict |
|---|---|---|
| `catalog_class.c:3571` `catcls_get_or_value_from_class_record` | class record. Callers: `catcls_insert_catalog_classes` (4311) and `catcls_update_catalog_classes` (4475), fed from `locator_sr.c:7085`, `:7478`, `:7653` | class-only |
| `object_representation_sr.c:737, 761, 781, 792, 823, 1171, 2431, 2976, 3170, 3376, 3412, 3863, 4113` (`or_class_*`, `or_get_unique_hierarchy`, `or_get_*representation`, `or_get_classrep*`, `or_find_diskattr`, `or_get_attrid`) | class record, obtained through `heap_get_class_record` | class-only |
| `transform_cl.c:4490` `tf_disk_to_class` | class record | class-only |
| `catalog_class.c:836, 1011, 1288, 1631, 1696, 1840, 1922, 2002, 2069, 2139, 2214, 5587` (`or_get_var_table`, 4-byte default) | sub-objects of a class record, reached only from `catcls_get_or_value_from_class` and its subset callbacks | class-only |
| `locator_sr.c:7055, 7508, 7619` (`OR_FIXED_ATTRIBUTES_OFFSET`, 4-byte macro) | `ORC_CLASS_VAR_ATT_COUNT`, so class recdes | class-only |
| `object_representation.c:4280, 4454, 4632` (`or_put_set`, `or_get_set`, `or_disk_set_size`) | set bodies | independent of the row's offset size |

Further points, with the same evidence level:

- Class-record heap rewrites preserve the record's offset-size flag (`object_representation_sr.c:4461`, `heap_file.c:23765-23799`). I did not find any path that shrinks a class record's offsets.
- Nothing else in the tree uses `SHORT_VAR_OFFSET_SIZE` (`grep` returns only its definition at `object_representation.h:606`). It is now a dead macro. That is a nit, not a defect.

## 2. Q1: server-side decoders of catalog instance rows

All entries below are evidence level 3.

| Reader (file:line) | Handles 1-, 2- and 4-byte? |
|---|---|
| `catcls_get_or_value_from_buffer` (`catalog_class.c:3343`) | Yes. `offset_size = OR_GET_OFFSET_SIZE` (3368). `or_get_var_table_internal (…, offset_size)` (3413) advances by `DB_ALIGN (offset_size*(n+1), 4)` (`object_representation.c:1132`). The header word is masked correctly: the mvcc flags use bits 24–26 and the offset flag uses bits 29–30 (`object_representation_constants.h:153-165`). |
| `catcls_get_or_value_from_record` (3594, call at 3627) | Yes. It is the only caller of the above, and it is called only from `catcls_delete_instance` (4017) and `catcls_update_instance` (4165). |
| `catcls_update_instance` after decoding (4256) → `locator_update_index` | Yes. It uses `heap_attrinfo_read_dbvalues`, whose layout takes `OR_GET_OFFSET_SIZE` from the record (`heap_file.c:12040`). |
| `catcls_delete_instance` → `locator_add_or_remove_index` (4038) | Yes, same generic reader. |
| `catcls_get_db_collation`, `catcls_get_server_lang_charset`, `catcls_get_apply_info_log_record_time` | Yes. They use `heap_attrinfo_read_dbvalues` (4857-4862, 5286-5292, 5473-5478). |
| `catcls_expand_or_value_by_subset` (3139) | Not a row decoder. It reads set elements only. |
| `heap_file.c` readers (12040, 12255, 12268, 12295, 29494, 29962, 35569; `heap_recdes_read_var_offsets` at 12191 explicitly validates 1/2/4) and `locator_sr.c:17279` | Yes. |
| Client and unload side: `desc_disk_to_obj` (`load_object.c:946`), `transform_cl.c:1347-1439` | Yes. |
| HA applier `la_disk_to_obj` (`log_applier.c:4581`, `la_get_current` at 4315) | Yes. It takes the offset size from the record. |

I found no remaining site that asserts or assumes 4-byte on a path a catalog instance row can reach.

### What the removed assert could ever catch

- I checked the production macro `OR_GET_OFFSET_SIZE` over all 2^32 header words.
- Output (`probe/offsize_probe_out.txt`): `size1=1073741824 size2=1073741824 size4=2147483648 other=0`.
- So the intermediate commit's three-way assert was a tautology. The base assert failed exactly when the answer was 1. It could never catch a corrupt flag, because a flag value of 0 or 3 reads as 4.

### Decode of a 1-byte table

- I called the production `or_get_var_table_internal` from `libcubridsa.so` with synthetic tables.
- It returned the same offsets and lengths for all three sizes and advanced the buffer by 8, 12 and 24 bytes respectively, with the last-element flag masked (`probe/vot_probe_out.txt`, exit 0).
- This is evidence level 4 for the variable-table helper only. It does not run the full `catcls_get_or_value_from_buffer`.
- The author's TC `cbrd_28600` is the level-5 evidence for the whole flow. I did not re-run it.

## 3. Concurrency

- The change deletes a side-effect-free debug assert and adds a comment. No lock, latch or visibility code is touched.
- The function decodes a private copy of the record (`heap_get_visible_version … COPY`) with a private representation.
- I confirmed the preprocessed output is identical apart from the removed assert (`pp_probe.md`):
  - **Method.** I ran `g++ -E` on `src/storage/catalog_class.c` from base and from head, in release (`-DNDEBUG`) and debug variants, with the SA_MODE flags from the debug build's `compile_commands.json`. Then I normalized the file path and `__LINE__` constants and diffed.
  - **Release.** `diff_rel_norm.txt` shows one removed line, `(static_cast<void> (0));`, which is the no-op that `assert` expands to under `NDEBUG`.
  - **Debug.** `diff_dbg_norm.txt` shows only the removed assert statement.
  - **Line-number shift.** `__LINE__` constants after line 3367 shift by +2, so `er_set` and `ARG_FILE_LINE` line numbers in this translation unit change. This is a log-text change only.
- "Release code unchanged" is therefore true semantically. The object file is not byte-identical.
- The head debug objects built in `build_preset_debug_gcc` (`sa` and `cubrid` targets, built 19:37 on 2026-12-11) no longer contain the assert text (`head_obj_strings.txt`). Only the class-record assert string remains.
- Not applicable: ordering, atomics, deadlock, and snapshot or isolation effects, because the change adds no shared state and no new access.
- In SA mode there is a single process. In server mode `catcls_delete_instance` still takes its existing X_LOCK (4000-4004) and `catcls_update_instance` has no lock of its own (pre-existing).

## 4. HA

HA is not applicable to this change. The evidence is level 3.

- **compactdb -S is standalone.** It is registered as `SA_CS` (`util_admin.c:1065`), runs in the standalone library, and needs the database offline. No `applylogdb` or `copylogdb` runs against it.
- **Catalog row changes are not replicated as rows.**
  - `catcls_insert_instance` and `catcls_delete_instance` call `locator_add_or_remove_index (…, datayn=false, need_replication=false, …)` (`catalog_class.c:3945` and `:4038`).
  - `catcls_update_instance` calls `locator_update_index (…, repl_info = NULL)` (4256). A replication key is selected only when `repl_info != NULL` (`locator_sr.c:11045`), and `repl_log_insert` is only reached through that gating.
  - DDL replicates as a statement, and the peer re-executes it against its own catalog.
- **compactdb pass 1 does not emit replication records.** Its write is a direct `heap_update_logical` (`compactdb.c:742`), with no `repl_log_insert`.
- **The applier already honors 1/2/4 offsets.** `la_disk_to_obj` reads `OR_GET_OFFSET_SIZE`, and `log_applier.c` never calls `or_get_var_table`.
- **A replica running debug.** It uses the same fixed `catalog_class.c` reader. A release build never had the assert.
- **Recovery redo preserves the flag.** `heap_rv_mvcc_redo_insert` keeps the record's offset size (`heap_file.c:23765-23799`).

## 5. History and precedent

- `git log --oneline -5 -- src/storage/catalog_class.c` shows `8a56c87175`, `f10c2192ed`, `eb4b7a676a`, `5fd4f3a5a0`, `6576b556d5`.
- CBRD-24505 (`1787a1139`) changed exactly this function (the offset size taken from the record, `or_get_var_table_internal (…, offset_size)`) plus the new `SHORT_VAR_OFFSET_SIZE` macro. It touched no other reader.
- This PR follows the precedent and leaves nothing else to mirror.

## Candidate findings

None. There is no defect introduced by this change.

Two observations, neither a defect:

- **Scope of the trigger may be wider than `-S`** (informational, evidence level 2, unproven at runtime).
  - Online (CS) compactdb nulls dangling references with the same logic for every class, system classes included (`compactdb_sr.c` `process_value` and `process_object`).
  - It rewrites through `locator_attribute_info_force`, whose layout picks a 1-byte offset for small rows (`heap_file.c:14684-14704`).
  - So the same catalog-row shape, and the same debug assert on the base, is plausibly reachable without `-S`.
  - The reader-side fix covers both modes. The TC covers only `-S`.
  - I could not confirm whether CS-mode compactdb on base reproduces the abort.
  - `compactdb_sr.c:368` has an `OID_IS_ROOTOID (class_oid)` branch. I did not trace whether a root OID can reach it from the client list. Pass 1 of `-S` does not.
- **Dead macro and a missing test** (nits).
  - `SHORT_VAR_OFFSET_SIZE` at `object_representation.h:606` is now unused. It could be removed later.
  - The TC does not exercise 2-byte rows or CS mode.

## Cleared risks (with limits)

- **The "tautological assert" claim.** Cleared by the exhaustive macro probe above.
- **Another raw decoder choking on a 1-byte row.** Cleared at source level. Every decoder of the other class-bound readers is class-record-only. Limit: I could not run the full catalog decode here.
- **Misalignment of the variable table.** Header sizes are 8 + 8k bytes (16 for the generic writer), and the table is aligned to 4 for all sizes. Fixed-part alignment is the same as for an existing 4-byte row with an odd variable count.
- **Replication of the rewritten rows.** None, as shown in section 4.
- **Offset flags leaking into the mvcc flags.** They do not. The flags are masked separately.

## Rejected hypotheses

- A class record can be rewritten by compactdb pass 1: rejected (`compactdb.c:249`; instances only).
- `catcls_get_or_value_from_class_record` can receive a heap-resident or compacted record: rejected. Its callers receive the client-flushed class record through `locator_update_force` and `locator_insert_force`.
- The HA applier decodes catalog rows: rejected. It decodes only replicated user-class data, and catalog rows are never logged as replication records.
- `upgradedb` produces small-offset catalog rows: rejected. `upgradedb_rebuild_catalog` (`util_sa.c:5572`) flushes class records, which go through `catcls_insert_catalog_classes` and write 4-byte offsets.
- The intermediate widened assert protected against corruption: rejected, as explained above.

## Pre-existing items (not caused by this PR)

- `put_varinfo` in `load_object.c` does not align each variable length the way `tf_mem_to_disk` does (`transform_cl.c:643`). This is a pre-existing difference in the generic writer. It affects offset sizes equally, and the author's TC shows correct decoding.
- `catcls_get_or_value_from_buffer` treats `vars == NULL` as out-of-memory when `n_variable == 0`. This cannot occur for the catalog classes.

## Open questions and optional runtime checks (for the coordinator)

1. Does CS-mode compactdb hit the same assert on base?
   - Steps: on a debug build, follow the TC setup (create `p` and `b`, drop `p`). Start the server and run `cubrid compactdb <db>` without `-S`, on base and on head.
   - Expect on base: a possible `catalog_class.c:3371` assert in the server error log, and on head rc=0.
   - This would extend scope knowledge only. It does not change the verdict.
2. Confirm that the TC's debug and optdebug runs use binaries built from `8a56c871`. The object files I inspected suggest they are.

## Coverage and budget

- **Coverage: complete** for the five assignments. I did not review the TC repository changes or the CI failures.
- **Budget:** about 35 minutes. I spawned no agents, ran no builds, started no server and created no database. I wrote only to the evidence directory.

## Evidence files

All under `/home/vimkim/.local/state/cubrid-code-review/runs/pr-8974-8a56c871/reviewer-engine-boundary/evidence/`:

- `pp_probe.md`
- `diff_rel_norm.txt`
- `diff_dbg_norm.txt`
- `diff_rel.txt`
- `diff_dbg.txt`
- `head_obj_strings.txt`
- `commands_greps.txt`
- `probe/vot_probe.cpp`
- `probe/vot_probe_out.txt`
- `probe/offsize_probe.cpp`
- `probe/offsize_probe_out.txt`
