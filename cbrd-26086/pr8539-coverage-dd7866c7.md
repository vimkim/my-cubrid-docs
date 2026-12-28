# Coverage Matrix: CUBRID/cubrid#8539 ([CBRD-26086]) at `dd7866c743`

- **Base / Merge Base SHA:** `6a31cab206a2fc33b36c22c1681801bff8e3308e`
- **Head SHA:** `dd7866c74321808af1b3e78b033bf75f4b0ca98b`
- **Review Date (`Asia/Seoul`):** `2026-12-28`

## Changed Paths Coverage

| Changed Path / Component | Owner | Invariants / Scope | Evidence | Status | Remaining Action |
|---|---|---|---|---|---|
| `src/storage/file_io.c` (+104/-0), `src/storage/file_io.h` (+3/-0) | Systems/Storage (`Gemini Hydrogen (High)`), Coordinator | `fileio_get_volume_temp_id_from_name`, `fileio_find_volume_temp_ids` (`"" -> "/"`, `ENOENT`, `chmod 0300`, `errno` reset, round-trip filter, `cubridcs`/`cubridsa`/`cubrid` build) | `name_filter_probe.cpp`, `debug_gcc` build, `TEST 8` | Complete | None |
| `src/storage/disk_manager.c` (+150/-0), `src/storage/disk_manager.h` (+2/-0) | Systems/Storage (`Gemini Hydrogen (High)`), Coordinator | `disk_read_volume_file_type` (`lstat`, `stat`+`fstat` perm vol match before `S_ISLNK \|\| st_nlink != 1`, `O_NOFOLLOW`, `fstat` TOCTOU, `F_GETLK` & `ENOLCK` fallthrough, alignment, `fileio_read`, header check) | `fcntl_probe.c`, `link_probe.c`, `TEST 2`–`5`, `TEST 7` | Complete | None |
| `src/transaction/boot_sr.c` (+173/-162) & callers (`2881`, `3453`, `5839`) | Storage/Recovery (`Gemini Neon (High)`), Coordinator | Shutdown loop (`BO_IS_SERVER_RESTARTED()`, `VOLID` overflow, lowest-to-highest order, cloned DB preservation), startup/`deletedb` (`disk_Cache`, `log_get_db_start_parameters`, `boot_get_temp_volid_left_by_crash`, `ER_BO_UNKNOWN_VOLUME`, fallback loop, `boot_db_parm_update_heap`) | `volid_overflow_probe.cpp`, `adversarial_links_probe.cpp`, `TEST 1`–`9` | Complete | Optional `P4` (`SS-R1`/`F-SR-1`: `lstat` in `boot_get_temp_volid_left_by_crash`) |
| Static analysis leads (`static-check.md`) | Systems/Storage (`Gemini Hydrogen (High)`) | 3 `clang-tidy` (`bugprone-*`) leads + `disk_read_volume_file_type` CCN 28 | `static-check.md` + source proofs | Complete | None (all 3 false positives) |
| HA / Replication / WAL | Storage/Recovery (`Gemini Neon (High)`) | Temp volume WAL emission, `boot_Db_parm` heap/replication | `disk_manager.c`, `boot_sr.c`, `src/replication/` grep | Not applicable | None |

## Shared Adversarial Challenge

- **Question:** Can any link (symlink, dangling symlink, symlink to directory, hard link to `_lgat`, hard link to mounted/unmounted permanent volume, `cp -al` snapshot hard links) inside or outside `crash_left_volid..32766` cause (a) lock release on `_lgat` or another locked file, (b) deletion of a permanent volume or another DB's file being formatted, or (c) failure of subsequent `addvoldb -t temp`?
- **Independent Reviewers:**
  - `Systems Storage Reviewer` (`Gemini Hydrogen (High)`): **(a)** No; **(b)** No for links; **(c)** Yes in 3 edge cases (`SS-R1` dangling symlink at `32766`, `cp -al` hard link below a gap, link to mounted permanent vol at `32766`).
  - `Storage Recovery Reviewer` (`Gemini Neon (High)`): **(a)** No for stationary links; **(b)** Yes for unmounted `cp -al`/symlink permanent volume of another DB inside `crash_left_volid..32766` (`F-SR-2`, same as base) and formatting files inside `crash_left_volid..32766` (documented); **(c)** Yes in the same 3 edge cases (`F-SR-1`, `F-SR-3`, mounted perm link).
- **Adjudication:** Both reviewers converged independently on the exact lock-safety proof and the `SS-R1`/`F-SR-1` dangling symlink `stat()` bug, which the coordinator confirmed on live `t9dang` (`TEST 9`). No blocking disagreement remains.
