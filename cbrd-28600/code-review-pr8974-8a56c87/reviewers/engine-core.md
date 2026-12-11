# PR #8974 engine-core review (Systems, Storage, Recovery): no defects found

Removing the assert is correct and safe. Every server path that can receive a catalog instance row decodes 1-, 2- and 4-byte variable-offset rows correctly. The assert could no longer fail, so removing it drops no corruption detection, and release code is unchanged. Coverage is complete for the assigned scope, with one exception: the end-to-end runtime check (level 5) depends on your TC run.

## Pinned identity
- `git -C /home/vimkim/gh/cb/CBRD-28600 rev-parse HEAD` returned `8a56c8717501a89358cbd1e5dbd9b7a58d2a1818`, which matches.
- The merge-base is `8af5558c64ae102e2148f75e33bfb8a44797ff01`, which matches.
- The diff is one file, `src/storage/catalog_class.c` (+4/−2). It removes `assert (offset_size == BIG_VAR_OFFSET_SIZE || offset_size == SHORT_VAR_OFFSET_SIZE)` in `catcls_get_or_value_from_buffer` and adds a comment.
- The branch has two commits: f10c2192ed widens the assert and 8a56c87175 drops it.
- The worktree was left clean (`git status --short` is empty). Nothing was built in it.

## Commands run and results
All files are in `/home/vimkim/.local/state/cubrid-code-review/runs/pr-8974-8a56c871/reviewer-engine-core/evidence/`.

1. **Compiled production code into the scratch dir.** `src/object/object_representation.c` was compiled with the worktree's own debug flags (`cflags.txt`, taken from `compile_commands.json`) to `object_representation.o`. Exit 0 (`compile_objrep.log`).
2. **Ran a probe against that production code.** `probe_offset_size.cpp` was linked against that object file. Output is in `probe_offset_size.out`, exit 0, `failures=0`.
   - **Offset-size flag values:**
     - With all 4 offset-size flag values × 4 extra-bit patterns, `OR_GET_OFFSET_SIZE` returned only 4, 1, 2, 4 (for 0x0, 0x2…, 0x4…, 0x6…).
     - Flag value 00 maps to 4.
   - **Same logical row written with each offset size,** using `load_object.c put_varinfo` arithmetic: fixed area 36 B, bound bits 4 B, three variables of lengths 4, NULL, 8.
     - `offset_size=1`: VOT (variable offset table) advance 4 (expected 4); vars (44,4),(48,0),(48,8); sequential start 60, equal to header + offset[0].
     - `offset_size=2`: advance 8 (expected 8); vars (48,4),(52,0),(52,8); start 64, equal.
     - `offset_size=4`: advance 16 (expected 16); vars (56,4),(60,0),(60,8); start 72, equal.
   - This ran with debug asserts enabled, so the bounds assert in `or_get_var_table_internal` also passed.
3. **Preprocessed base and head `catalog_class.c`** under release (`-DNDEBUG`) and debug, then diffed `catcls_get_or_value_from_buffer`. Results are in `pp_fn_diff.txt` and `fn.{base,head}.{release,debug}.ii`; all four preprocess runs exited 0 (`pp_exit.txt`).
   - Release: the base assert expands to `(static_cast<void> (0));`. Its removal and `__FILE__`/`__LINE__` changes (later `er_set` lines move by +2) are the only differences.
   - Debug: the base side has `__assert_fail ("offset_size == BIG_VAR_OFFSET_SIZE || offset_size == SHORT_VAR_OFFSET_SIZE", …, 3371, …)`. This matches the reported `catalog_class.c:3371` crash.

## 1. Systems: decode path in `catcls_get_or_value_from_buffer` (catalog_class.c:3343)
- **`OR_GET_OFFSET_SIZE` returns only 1, 2 or 4** (object_representation.h:616–620; flag constants at object_representation_constants.h:153–156). The widened f10c2192e assert was therefore always true, and the original assert rejected only valid 1-byte rows. No corruption detection is lost. **L4** (probe).
- **The offset table is read with the record's own size.**
  - `or_get_var_table_internal (buf_p, n_variable, …, offset_size)` (catalog_class.c:3413; object_representation.c:1132) advances by `DB_ALIGN (offset_size*(n+1), 4)`.
  - That is the same as `OR_VAR_TABLE_SIZE_INTERNAL`, which both generic writers use (load_object.c:234/304; transform_cl.c).
  - Entries are read with `OR_GET_OFFSET_INTERNAL` (object_representation.h:492), which masks the two low flag bits.
  - **L4** (probe).
- **Nothing later depends on offset size.**
  - The fixed area uses `repr_p->fixed_length`, and the `pad > fixed_length` check (3434–3443) does not depend on offset size.
  - Variables are read in sequence (3463–3472). `vars[i].length` matters only as zero (NULL) versus nonzero. String readval (object_primitive.c:10876ff) and set readval (object_primitive.c:7171ff) consume their own self-describing, 4-byte-padded encoding.
  - There is no `OR_VAR_TABLE_SIZE(` (the 4-byte form), `BIG_VAR_OFFSET_SIZE`, or `OR_INT_SIZE`-as-offset-size anywhere in the reader. Those appear only in the writer (3246, 3256, 3310) and in `catcls_guess_record_length` (573), which consistently write 4-byte.
  - **L2–3.**
- **Masking the flag bits loses no length information** for generic-writer rows. Offsets start 4-aligned (`fixed_size` uses `DB_ATT_ALIGN`, class_object.c:7515; bound bits are ×4; the VOT size is aligned). Every variable disk size is a multiple of 4:
  - varchar: `or_varchar_length_internal` uses `INT_ALIGNMENT` (object_representation.h:2416–2445);
  - sets: padded to a word boundary (object_representation.c:4180ff);
  - numeric: 4–20 bytes (numeric_opfunc.h:317).
  - **L3.**
- **Debug vs release.** Release compiles with `-DNDEBUG` (CMakeLists.txt:244/246) and standard `<assert.h>`. Release code is identical apart from line numbers. **L4** (preprocessed diff).

## 2. Storage and Recovery
- **The author's write-path claim is confirmed.**
  - Pass 1 of `compactdb -S` covers every class except the root class (compactdb.c:247–252), so system catalog classes are included.
  - It rewrites a row when a reference was set to NULL or the row's representation is old (compactdb.c:532; load_object.c:891).
  - The rewrite goes through `desc_obj_to_disk` (compactdb.c:701/718) and `object_disk_size`. That function starts at 1-byte and widens only when size exceeds `OR_MAX_BYTE` (127) or `OR_MAX_SHORT` (load_object.c:228–282). It then writes `OR_SET_VAR_OFFSET_SIZE` (load_object.c:525) and calls `heap_update_logical`.
  - `process_class` then calls `sm_destroy_representations` (`au_fetch_class_force` with `AU_FETCH_UPDATE`, schema_manager.c:3640), which marks the class dirty. At commit this flushes it and reaches `catcls_update_catalog_classes` (locator_sr.c:7478), then `catcls_update_instance`, then `catcls_get_or_value_from_record`.
  - **L2–3.** The base debug crash at :3371 shows a 1-byte row reaches this reader.
- **Rows are re-encoded as 4-byte only when the row's values change.** `catcls_update_instance` sets `uflag` from `tp_value_compare` (4221) and only then writes `if (uflag == true)` (4228), through `catcls_put_or_value_into_record` (4249) and the 4-byte writer (3246). An unchanged 1-byte row stays as it is. That is harmless now that the reader accepts it. **L2.**
- **Undo and redo treat the record as opaque bytes.**
  - `RVHF_UPDATE` and `RVHF_UPDATE_NOTIFY_VACUUM` both go to `heap_rv_undoredo_update` (heap_file.c:24294), which calls `heap_update_physical` with the raw record and does no decoding.
  - MVCC header rebuilds keep the offset size (heap_file.c:29494, 29962).
  - **L2.**
- **No restart-time reader decodes catalog instance rows with a 4-byte assumption.**
  - Boot paths read class records or use generic `heap_attrinfo`:
    - `catcls_find_and_set_cached_class_oid` (boot_sr.c:2522) and `catcls_compile_catalog_classes` (boot_sr.c:2675) read class records;
    - `catcls_get_server_compat_info` (catalog_class.c:4862), `catcls_get_db_collation` (5292) and `catcls_get_apply_info_log_record_time` (5478) use generic `heap_attrinfo`.
  - Recovery code (log_recovery.c, recovery.c) does not call any `catcls_` function.
  - HA is not applicable: compactdb is a per-node standalone utility, and log_applier.c:4581 is generic.
  - **L2.**

## 3. Shared question Q1: catalog-row readers and their offset handling

| Reader (file:line) | Can a 1-byte catalog instance row reach it? | Verdict |
|---|---|---|
| `catcls_get_or_value_from_buffer` catalog_class.c:3343 (3368, 3413) | yes | OK after this PR (L4 macros/var table, L3 path) |
| `catcls_get_or_value_from_record` :3594 → 3627 | yes | OK, no assert of its own |
| `catcls_delete_instance` :3985 → 4017; `locator_add_or_remove_index` :4038 | yes | OK; index keys use generic `heap_attrinfo` (heap_file.c:12040 `OR_GET_OFFSET_SIZE`; 12196 accepts 1/2/4) |
| `catcls_update_instance` :4144 → 4165; `locator_update_index (…, &old_record …)` :4256 | yes | OK (same generic path); rewrite is 4-byte |
| `catcls_update_subset` :4963 (5064 update, 5098 delete, 5112 insert) | yes | OK through the rows above |
| `catcls_expand_or_value_by_subset` :3139 | n/a | reads only an OID and calls `heap_get_class_oid`; no row decode |
| `catcls_get_or_value_from_class_record` :3560, assert 4-byte at :3571 | no | class records only (callers 4311, 4475 receive the class object from locator_sr.c 7085/7478/7653). Class records are written only by `tf_class_to_disk` with 4-byte (transform_cl.c:4599); compactdb skips root-class instances (compactdb.c:249) |
| `or_get_var_table` (4-byte) at :836, 1011, 1288, 1631, 1696, 1840, 1922, 2002, 2069, 2139, 2214, 5587 | no | all parse the class record or its nested sub-objects |
| object_representation_sr.c 4-byte asserts at 737, 761, 781, 792, 823, 1171, 2431, 2976, 3170, 3376, 3412, 3863, 4113, plus macros at 56–62 | no | class-record readers (`or_class_*`, `or_get_*representation`, `or_get_classrep`, `or_find_diskattr`, `or_get_attrid`) |
| locator_sr.c 7055/7508/7619 (`OR_FIXED_ATTRIBUTES_OFFSET`), 8193 | no | class records |
| locator_sr.c 17279; heap_file.c 12040/12255/12295/35569; serial.c 2771/2820; heap_oos.cpp 82/667; oos_util.cpp 93; vacuum_oos.cpp 144; log_applier.c 4581 | yes (generic) | OK, all use `OR_GET_OFFSET_SIZE` |
| transform_cl.c:4490 `tf_disk_to_class` | no | client-side, class records only |

No remaining site was found that asserts or assumes 4-byte offsets on a path a 1- or 2-byte catalog instance row can reach.

## Candidate findings
None. Two non-blocking wording nits for the PR author (not defects):
- **PR description, Remarks section.** It says the rows "are rewritten as 4-byte at the next catalog update of that class". In fact they are rewritten only if that row's values change (catalog_class.c:4221/4228); otherwise they stay 1- or 2-byte. That is harmless.
- **New code comment.** It names only "nulls a reference"; compactdb also rewrites rows with an old representation (`updated_flag`, compactdb.c:532). This is optional to fix.

## Cleared risks
- Low-bit masking of offsets corrupting lengths in generic-writer rows: cleared, because all relevant sizes are multiples of 4 (L3).
- Offset size affecting log records: cleared, records are opaque bytes (L2).
- Other generic writers that choose 1/2/4 also exist (server-side `heap_attrinfo_transform_header_to_disk`, heap_file.c:15590; client-side `tf_mem_to_disk`, transform_cl.c:858). They make tolerance on the read side the more robust fix (L2).

## Rejected hypotheses
- **Removing the assert drops detection of a corrupt offset-size field.** Rejected: the macro can only yield 1, 2 or 4 (L4).
- **Removing the assert changes release behavior.** Rejected: under `NDEBUG` only a no-op statement disappears (L4).
- **A class-record reader that asserts 4-byte can receive a compactdb-rewritten row.** Rejected: compactdb skips root-class instances, and `tf_class_to_disk` always writes 4-byte (L2).

## Open questions and suggested runtime checks (for you)
- **Main check (L5):** run TC `shell/_06_issues/_26_2h/cbrd_28600` on the head debug build, and on base debug as a control. Expect base to fail with the `catalog_class.c:3371` assert and head to return rc=0 with checkdb 0.
- **Optional, for the rewrite path:**
  - After the TC's compactdb, run an `ALTER TABLE b MODIFY` on column `o` that changes its domain, then run checkdb. This makes `catcls_update_instance` decode the 1-byte `_db_domain` row and rewrite it as 4-byte (the `uflag` path at 4228).
  - Optionally, run `cubrid compactdb -S` under `gdb -batch` with a breakpoint at catalog_class.c:3413 conditioned on `offset_size == 1`. A hit confirms the 1-byte path runs on head.

## Status
- **Coverage:** complete for assignments 1–4. Runtime L5 evidence for the full path depends on your TC run.
- **Budget:** within the ~40 minute target. No agents were spawned, and nothing was built, installed or started in the worktree.
- **Pre-existing defects:** none found in scope.
