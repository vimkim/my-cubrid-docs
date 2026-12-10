# Code review: CUBRID/cubrid#8984 (CBRD-28335) — fail server start and createdb when the DWB volume cannot be created

Review goal: check that PR #8984 makes server start, SA-mode restart, restoredb, and createdb fail when the double write buffer (DWB) volume cannot be created, instead of silently running without torn-page protection. Also check that the new failure adds no defect in error handling, recovery, restore, createdb cleanup, concurrency, or HA.

**Result: no confirmed defect. Follow-up review is not required.**

- **Verdict:** `no-confirmed-findings`. 0 confirmed findings (P0 0, P1 0, P2 0, P3 0). Two non-blocking notes (N1, N2).
- **Follow-up review required:** no. Every planned assignment completed, and the coordinator ran the key failure paths against the built head. No material unverified risk remains.
- **PR:** [CUBRID/cubrid#8984](https://github.com/CUBRID/cubrid/pull/8984), author `hornetmj`, `CBRD-28335-dwb-create-error` → `develop`. Linked TC PRs [cubrid-testcases#4764](https://github.com/CUBRID/cubrid-testcases/pull/4764) and [cubrid-testcases-private-ex#5494](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/5494) are empty drafts and were not reviewed.
- **Snapshot (2026-12-10 KST):**
  - base `7ccb5bc867707a637f8bd82ea8dbf30522b3466f` (equals the merge base)
  - head `368c7e6a42858e99bebb077165cb55eb62b5a987`
  - comparison: `git diff 7ccb5bc867707a637f8bd82ea8dbf30522b3466f 368c7e6a42858e99bebb077165cb55eb62b5a987`
  - patch sha256 `f52d76431b2447027694441f328b37128b8a24f96baaf29a7d209acabfe87e98`
  - 3 files, +6/-1: `src/storage/double_write_buffer.cpp`, `src/storage/file_io.c`, `src/transaction/boot_sr.c`. No renames, deletions, submodules, or binaries.
  - The remote base and head were rechecked before publication and had not moved.
- **Coverage table:** [coverage.md](coverage.md)

## 1. What changed

| Hunk | Change | Effect |
|---|---|---|
| [`dwb_create_internal`](https://github.com/CUBRID/cubrid/blob/368c7e6a42858e99bebb077165cb55eb62b5a987/src/storage/double_write_buffer.cpp#L1193-L1200) | After `fileio_format()` returns `NULL_VOLDES`, `ASSERT_ERROR_AND_SET (error_code)` before `goto exit_on_error` | `dwb_create()` now returns the format error instead of `NO_ERROR`. The callers' existing `goto error` paths become reachable for this failure. |
| [`fileio_synchronize_directory`](https://github.com/CUBRID/cubrid/blob/368c7e6a42858e99bebb077165cb55eb62b5a987/src/storage/file_io.c#L4215-L4220) | `er_set_with_oserror (..., ER_IO_MOUNT_FAIL, 1, path)` when the directory `open` fails | Closes the only `fileio_format()` failure exit that returned with no error set. Its only caller is `fileio_format()`. |
| [`boot_create_all_volumes`](https://github.com/CUBRID/cubrid/blob/368c7e6a42858e99bebb077165cb55eb62b5a987/src/transaction/boot_sr.c#L5169-L5177) | Store the `dwb_create()` result in `error_code`, then `ASSERT_ERROR ()` | No control-flow change. It matches the function's other failure handling. |

`dwb_create()` has two callers: `dwb_load_and_recover_pages()` (restart path: `cub_server`, SA restarts such as `csql -S`, restoredb/restoreslave, and copy/rename overwrite) and `boot_create_all_volumes()` (createdb). `dwb_recreate()` has no callers. With `double_write_buffer_size=0`, `dwb_create_internal()` returns `NO_ERROR` before `fileio_format()`, so that setting is unaffected.

## 2. Safety facts

| # | Fact the change relies on | Evidence | Level |
|---|---|---|---|
| S1 | Every `NULL_VOLDES` exit of `fileio_format()` sets an error on Linux, so `ASSERT_ERROR_AND_SET` never hits its debug assert and never falls back to a bare `ER_FAILED`. There are 7 exits: bad npages, the out-of-space pre-check (including the `max_npages < 0` callee path), malloc, the directory sync (open now fixed; fsync sets `ER_IO_SYNC`), the first write, the last or initialize write, and `fileio_create` failure (`ER_BO_CANNOT_CREATE_VOL`). | Both reviewers enumerated the exits independently ([systems F2](#appendix-a), [recovery item 5](#appendix-a)). Coordinator probes A and B ran the out-of-space pre-check exit and the directory-open exit on a debug build with no assert. | 3 for all exits, 5 for two |
| S2 | A failed `dwb_create()` leaves `dwb_Global` not created and the structure-modification flag cleared, and leaves no partial `_dwb` file. | `dwb_create_internal()` fails before the CAS, with `vdes`, blocks, and the hashmap untouched. `dwb_ends_structure_modification()` clears the modifying bit. `fileio_format()` unformats on every failure after `fileio_create()`. Probes A and B listed the log directory after the failure: no `_dwb`. | 3, plus 5 for the no-file part |
| S3 | A restart that fails at the DWB step does not change durable state that the next restart reads. DWB page repair is fsynced before the old `_dwb` is unformatted, and the DWB step runs before `log_initialize()`. | Source order in `dwb_load_and_recover_pages()` (repair and fsync, then unformat, then `dwb_create`) and in `boot_restart_server()` (DWB step at line 2462 before `log_initialize` at 2482). `log_final()` returns early before the append volume is mounted, so the header is not marked shut down. Probe A: the whole `_lgat` file is byte-identical after the failed SA restart (`cmp` exit 0), and the database restarts normally once space is available (probe C2). | 3, plus 5 |
| S4 | createdb that fails at `dwb_create()` leaves no half-created database. | `boot_create_all_volumes()` returns `NULL_TRAN_INDEX`. `xboot_initialize_server()` then runs `boot_remove_all_volumes (..., true, true)` → `logpb_delete()`, which removes the log files and any `_dwb`. `cfg_add_db()` is reached only on success. This is the same cleanup as a later `disk_format_first_volume()` failure. | 3; the author's T2 at level 5 |
| S5 | restoredb that fails at the DWB step stays recoverable. | `logpb_restore()` marks the active log `is_restore_incomplete` before it overwrites volumes. Only log recovery clears the mark, and recovery runs after the DWB step. The next normal start refuses with `ER_LOG_RESTORE_INCOMPLETE`, and rerunning restoredb succeeds. | 3; the author's T8 at level 5 |
| S6 | No concurrency exposure. | Both callers run single-threaded at boot or createdb. In SERVER_MODE the DWB daemons start at `boot_sr.c:2473-2474`, after the DWB step. The error path destroys daemons that were never started, and `destroy_daemon` is NULL-safe. | 3 |
| S7 | No HA or log-format effect. | The DWB writes no log records. A node that fails at this step never reaches `css_init`, so it simply does not start, like any other boot failure. Log shipping and apply are untouched. | 2–3 |
| S8 | `ER_IO_MOUNT_FAIL` takes one argument, and `errno` from the failed `open` survives to `er_set_with_oserror`. | `msg/en_US.utf8/cubrid.msg` set 5, entry 10: `Unable to mount disk volume "%1$s".` `fileio_open()` only retries on `EINTR` and calls nothing that changes `errno` after the final failure. Probe B printed `Permission denied` as the OS error. | 2, plus 5 |
| S9 | No performance or resource effect. | All new code is on error branches. The success path adds one local `int` assignment. | 3 |

Unchanged consumers that now see the new failure:

| Entry point | Before | Now | Assessment |
|---|---|---|---|
| `cub_server` start, including HA nodes | started without DWB | fails | intended fail-fast |
| SA restarts (`csql -S`, checkdb, backupdb, compactdb, loaddb/unloaddb, spacedb, and others) | ran without DWB | fail | intended; SA restart can run crash recovery, which writes data pages |
| restoredb / restoreslave | succeeded without DWB | fail after the volumes are restored, leaving the restore-incomplete mark | recoverable (S5); see N1 |
| copydb | used the DWB briefly before `logpb_copy_database()` destroys it | fails | strict but harmless; see N2 |
| createdb | continued without DWB | fails with full cleanup | intended (S4) |
| deletedb, patchdb | — | unaffected | they never reach `boot_restart_server()` or the DWB |

## 3. Verification run

Build: `just configure-build-and-install` in the review worktree at head `368c7e6a42858e99bebb077165cb55eb62b5a987`, preset `debug_gcc`, exit 0, install `~/.cub/install/CBRD-28335/debug_gcc` (CUBRID 11.5.0.3244 debug).

Static check: `cubrid-static-check 7ccb5bc867707a637f8bd82ea8dbf30522b3466f 368c7e6a42858e99bebb077165cb55eb62b5a987`, exit 0. It found 0 new cppcheck, 0 new clang-tidy (bugprone), and 0 new clone findings. Complexity grew by at most 2 lines per changed function. The first attempt, before the build, exited 2 because there was no compile database; the rerun after the build is the result above.

Runtime probes (coordinator, SA mode, debug head build). Database `dwbdb` was created with `--db-volume-size=20M --log-volume-size=20M`, holding table `t` with 3 rows. Each probe ran `csql -S -u dba dwbdb -c "select count(*) from t;"`:

| Probe | Setup | Result |
|---|---|---|
| C1 control | normal log directory | rc 0, `count(*) = 3` |
| A out of space | user-namespace tmpfs mounted over the log directory, sized to the log files + 500 KB (516 KB free) | rc 1: `Unable to restart/initialize the database server. Unable to format disk volume ".../log/dwbdb_dwb" with 64 pages (1008 Kbytes) due to insufficient space. Current space available is 32 pages (512 Kbytes).` No `_dwb` left. No debug assert. `cmp` of the active log `dwbdb_lgat` before and after: identical. |
| C2 control after A | normal log directory again | rc 0, `count(*) = 3` |
| B directory open fails | log directory mode 0300 | rc 1: `Unable to restart/initialize the database server. Unable to mount disk volume ".../log".... Permission denied`. No `_dwb` left. No debug assert. |
| C3 control after B | mode restored to 0755 | rc 0, `count(*) = 3` |

Probe A exercises the `ASSERT_ERROR_AND_SET` hunk on the out-of-space path. Probe B exercises the new `er_set_with_oserror` in `fileio_synchronize_directory()` through the same hunk. In the base build both cases set no error and the restart succeeded without DWB. The coordinator did not rebuild base. Base behavior is attributed from source: `error_code` stayed `NO_ERROR` at `double_write_buffer.cpp:1195`. The author's base runs T1, T6, and T7 in the PR description show the same thing.

Not run by the coordinator: createdb, restoredb, release build, and the server-mode `cubrid server start`. The author's T1–T8 cover those, and the reviewers checked each path in source (S4, S5).

## 4. Non-blocking notes

- **N1 (restoredb fails late).** restoredb now fails at the DWB step after `logpb_restore()` has overwritten the volumes, when the log path has room for the restored log but not for the DWB. The restore-incomplete mark makes this safe and recoverable: free space, then rerun restoredb. The comment at `boot_sr.c:2337-2338` advises against new failure points after `logpb_restore()`, so it is worth a sentence in the PR or the manual. An optional improvement is a DWB free-space pre-check before `logpb_restore()`, or documenting `double_write_buffer_size=0` as the workaround.
- **N2 (error text).** The new failure message names the `_dwb` volume and the shortage but not the `double_write_buffer_size` parameter. Operators of copydb and other SA utilities that need the DWB only briefly may want that hint. This is wording only.

Informational, not findings:
- If `fsync` or `close` fails during `fileio_format()` cleanup after a write failure, the returned error can be the secondary one (`ER_IO_SYNC`) instead of `ER_IO_FORMAT_OUT_OF_SPACE`. The boot still fails, so only the message changes.
- On Windows, `free_space()` returns -1 without an `er_set`. A debug Windows build could therefore assert in this path. Windows is not a documented build target here.
- The PR adds no automated test. The failure needs a small filesystem or a permission change, which the author scripted and attached to JIRA.

## 5. Reviewers, shared challenge, and dropped candidates

| Reviewer | Model | Scope | Coverage | Candidates | Disposition |
|---|---|---|---|---|---|
| Systems + Storage | Sonnet | all 3 hunks, the `fileio_format` error contract, errno, message catalog, cleanup, performance | complete (source level 2–3) | C-1 secondary error masks the primary message; C-2 Windows `free_space` | both informational, not defects (section 4) |
| Recovery + HA + Concurrency | Opus | restart ordering, boot error path, all entry points, createdb cleanup, restore, concurrency, HA | complete (source level 2–3) | C1 restoredb late failure; C2 copydb and short-lived DWB users | both P3 design notes → N1, N2 (non-blocking) |

Shared challenge question, assigned to both reviewers independently: "Does any boot or utility path that previously succeeded now fail in a way that leaves durable state worse than failing fast, and does any `fileio_format` `NULL_VOLDES` path still return without an error set?" Both answered **no** with independent source traces. The coordinator's probes A and B add execution evidence for two exits and for the unchanged active log.

Rejected hypotheses (disproven in source, and for H1, H2, and H4 also by probe): (H1) lost DWB recovery data; (H2) a failed restart marks the log as cleanly shut down; (H3) a stuck structure-modification flag; (H4) a partial `_dwb` replayed later; (H5) a half-created database after createdb; (H6) deletedb or patchdb broken by a full log path; (H7) errno clobbered or a message argument mismatch; (H8) a never-exercised boot error path (it was already reachable in base); (H9) an HA effect.

Pre-existing items outside this PR: `boot_create_all_volumes()` never assigns `db_volid`, so its `logpb_delete` branch is dead. `fileio_format()` reads an uninitialized `struct stat` when `lstat` fails right after `fileio_is_volume_exist()` succeeded. With `suppress_fsync`, DWB-repaired pages may not be fsynced before the unformat (a test knob). None affects this review.

## 6. Budget

Bounded mode: no absolute budget was given and no hard cap was enforced. There were 2 reviewer agents (about 25 and 35 minutes; subagent token totals as reported by the harness: about 200k for Sonnet and 141k for Opus) plus the coordinator (build, static check, probes, adjudication, publication). Per-agent cost attribution beyond those harness totals is unavailable. No retries or continuation agents ran, and both targets were met.

<a id="appendix-a"></a>
## Appendix A: Evidence locations

The reviewer reports, probe scripts, and raw outputs are kept in the coordinator's local run directory, `~/.local/state/cubrid-code-review/runs/pr-8984-368c7e6a4285/` (`reviewer-*/report.md`, `evidence/probe/`, `evidence/static-check.md`, `evidence/build.log`). The decisive outputs are quoted in section 3.
