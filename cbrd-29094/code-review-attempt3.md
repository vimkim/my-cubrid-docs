# Code review: CUBRID/cubrid#9305 (CBRD-29094), attempt 3 (head `b88ecd4737`)

This review covers [CUBRID/cubrid#9305](https://github.com/CUBRID/cubrid/pull/9305) at the rebased head `b88ecd4737`. `cubrid-pr-flow` requested it as attempt 1 for this head. Earlier rounds reviewed `bace2190b6` ([code-review.md](code-review.md)) and `dbb0e0042f` ([code-review-attempt2.md](code-review-attempt2.md)). This round reviews the full PR again, from the merge base to the head, with fresh reviewers. The coordinator also replayed both fault-injection scenarios on a debug server.

**Result.** No `P0`/`P1`/`P2` defect is attributable to the change. One `P3` diagnostics defect was found (F1), plus three non-blocking notes. Three older defects on the same out-of-memory paths are already tracked in follow-up issues. One of them, `cleanfiledb -c` deleting files after a failed class-record read, needs an explicit note in CBRD-29116.

## Verdict and follow-up

| Field | Value |
|---|---|
| Verdict | `no-confirmed-findings` (no blocking defect) |
| Confirmed findings | P0 0, P1 0, P2 0, P3 1 (F1) |
| `blocking_count` | 0 |
| Follow-up review required | **no**. Every assigned invariant has source evidence. Both new error paths were replayed at runtime. The remaining gap is the restoredb map-insert failure, which has no fault-injection hook; source argument at level 3, not material. |
| Linked TC PRs | [cubrid-testcases#5170](https://github.com/CUBRID/cubrid-testcases/pull/5170) and [cubrid-testcases-private-ex#5916](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/5916) both have 0 changed files. `cubrid-tc-rules-check` passes (see [TC review](#linked-testcase-prs)). |
| Formal GitHub review | Not submitted. The PR author (`vimkim`) is the authenticated account, and GitHub does not allow `APPROVE`/`REQUEST_CHANGES` on one's own PR. |

## Pinned scope

| Item | Value |
|---|---|
| Head | `b88ecd4737945afbd3b23f0eeaced6abb90e851a` |
| Base (`origin/develop` at snapshot) | `0e338fecd84320ce2b059b8afc1cfa4d88a9fdcc` |
| Merge base (PR `baseRefOid`) | `3d41155f12ea968a2e2ff547ff21ad1d1be7dd56` |
| Comparison | `git diff 3d41155f12ea968a2e2ff547ff21ad1d1be7dd56 b88ecd4737945afbd3b23f0eeaced6abb90e851a`: 16 files, +688/-29, patch sha256 `04220f2693ac32652f993341fca47b927f5d48132405fe8e61b4e735501c208d` |
| Relation to the previous head | `git range-diff`: commit 2 (`dbb0e0042f` = `b88ecd4737`) is identical. Commit 1 differs only in the `unit_tests/AGENTS.md` table row, which now includes `histogram/` from develop. That is the conflict resolution the attempt-2 report asked for. |
| Develop drift | `3d41155f12..0e338fecd8` has 2 commits and touches none of the PR's files. `git merge-tree` against `0e338fecd8` is clean. |
| Snapshot | 2026-12-17 ~18:40–19:00 KST. Base and head were rechecked before publication and had not moved. |

Changed paths: `src/base/alloc_error.hpp` (new), `src/base/fault_injection.{c,h}`, `src/storage/file_manager.c`, `src/storage/file_io_backup.c`, `src/communication/network_interface_sr.cpp`, `src/executables/util_cs.c`, `src/AGENTS.md`, `unit_tests/AGENTS.md`, `unit_tests/CMakeLists.txt`, `unit_tests/alloc_error/{CMakeLists.txt,test_alloc_error.cpp,test_main.cpp}`, and `{cs,sa,cubrid}/CMakeLists.txt`. There are no binaries, submodules, renames or deletions.

## Confirmed findings

### F1 — P3: `new_nothrow` logs the header's file and line, not the caller's

- **Location:** `src/base/alloc_error.hpp`, `cubmem::new_nothrow`: `set_out_of_memory_error (sizeof (T), ARG_FILE_LINE);`
- **Failure:** `catch_alloc_error` reports the caller's location through `__builtin_FILE ()`/`__builtin_LINE ()` default arguments. `new_nothrow` uses `ARG_FILE_LINE`, so every failure is logged as `src/base/alloc_error.hpp:<line>`. When a real allocation fails in `fileio_start_backup_thread`, the error log therefore does not show the backup code.
- **Evidence (level 4):** the preprocessed server-mode `file_io_backup.c` contains `set_out_of_memory_error (sizeof (T), ".../src/base/alloc_error.hpp", ...)`. The coordinator rechecked this (`reviewer-systems/preproc_server_backup.txt`, line 19). The fault-injection path does not show it, because it calls `er_set (ARG_FILE_LINE)` in `file_io_backup.c` itself (server log line 2094).
- **Introduced by the change:** yes. The helper is new, and the Epic's later PRs are meant to reuse it.
- **Impact:** diagnostics only. Behavior and error codes are correct.
- **Suggested fix:** give `new_nothrow` caller-location parameters, for example through a `CUBMEM_NEW_NOTHROW (T, ...)` macro or a small tag struct that carries `__builtin_FILE ()`/`__builtin_LINE ()` defaults. A variadic template cannot take trailing default arguments directly.

## Non-blocking notes

- **N1 (client/server version skew; source only).** `cleanfiledb` now acts on `file_dump_file_list`'s return value. A new client talking to an older server gets the old 4-byte reply, so `or_unpack_errcode` reads an uninitialized `reply` buffer (`network_interface_cl.c:13125-13142`, `network_cl.c:3555-3563`). The listing could then fail at random. Only a mixed-patch install is affected, and the release-compatibility rules (`check_client_capabilities`) decide whether that pairing is supported. A defensive fix is to zero-initialize `reply`.
- **N2 (SA_MODE wording).** In SA_MODE, `outfp` is the real output, so the part of the list written before an error stays printed. The error message and `EXIT_FAILURE` still follow. The PR body says the list is no longer cut short; that holds only in client/server mode.
- **N3 (complexity).** `cubrid-static-check` flags `fileio_start_backup_thread`: CCN 4 → 12, length 37 → 85. Moving task creation (including the fault-injection branch and the rollback loop) into a small static helper would keep the start function readable.

## Older defects on the same paths (not attributable to this PR)

| ID | Defect | Status |
|---|---|---|
| PRE-1 | `file_is_valid_heap_file` (`file_manager.c:11693-11712`) treats any `heap_get_class_record` result other than `S_SUCCESS` as "invalid class". That includes `S_ERROR` from I/O, page-fix or allocation failures. `cleanfiledb -c` would then put that class's heap, overflow, OOS and B-tree files in `invalid_files` and delete them (`file_delete_invalid_file`). Two reviewers raised this independently. It is a source argument at level 2 and was not executed. | Follow-up [CBRD-29116](https://jira.cubrid.org/browse/CBRD-29116) covers allocation inside `heap_get_class_record` during the walk. **Recommendation:** state in CBRD-29116 that the fix must abort the walk on `S_ERROR` rather than classify the class as invalid. Otherwise any transient read failure can delete live files. |
| PRE-2 | `logpb_backup` ignores every `fileio_backup_volume` error for the TDE keys volume (`log_page_buffer.c:8893-8899`). When the volume header has already been written (`file_io_backup.c:2278`), the stream keeps an orphan `FILE_START`. The 100103 replay showed the keys-volume error being ignored before the next volume aborted the backup. | Tracked in [CBRD-29131](https://jira.cubrid.org/browse/CBRD-29131), which the PR body links. |
| PRE-3 | `push_task` returns `void`. A stopped pool retires the task without running it, so the writer waits forever. A `std::deque` allocation failure inside the pool throws through C frames. | Tracked in [CBRD-29121](https://jira.cubrid.org/browse/CBRD-29121). The PR comment at `file_io_backup.c:2072-2074` acknowledges it. |

## Safety facts and effects outside the diff

| # | Safety fact | Owner | Evidence (level) |
|---|---|---|---|
| S1 | Every new error return in the tracker walk releases each page fix exactly once. `file_tracker_map` stops at the first item error and unfixes `page_track_other` (if any) and `page_track_head` at `exit` (`file_manager.c:10738-10807`). Each callback unfixes `page_fhead` once before returning (`:11849-11853`, `:12031-12035`, `:12050-12054`). The exception is caught inside the lambda and never unwinds through C frames. | Systems (opus) and Concurrency (sonnet), independently | Both reviewers at level 3. **Coordinator replay at level 5:** with `fault_injection_ids=200005`, `cleanfiledb` (default) and `cleanfiledb -c` both exit 1 with `Out of virtual memory: unable to allocate 8 memory bytes.` The same `cub_server` pid (2675047) keeps running, so the debug `pgbuf_unfix_all` assert in `net_server_request` did not fire. A following `CREATE TABLE`/`CREATE INDEX`/`INSERT` succeeds. No core file. |
| S2 | No file is deleted from a partial set. `xfile_tracker_clean_invalid_file` returns before `file_delete_invalid_file` when the walk fails (`file_manager.c:12184-12189`). The collect phase writes no log record and opens no system operation. | Concurrency, Systems | 3, plus the replay above (`-c` exits 1 and reports no deletions) |
| S3 | The new 8-byte `[file_size][errcode]` reply matches the client, which has always read `replybuf_size + OR_INT_SIZE` (`network_cl.c:3485`, `network_interface_cl.c:13129-13142`). On error the server sends `file_size = 0`, so neither side runs the piece loop, and the error packet reaches `db_error_string (3)` through `css_test_for_server_errors`. | Concurrency | 3, plus the replay (the error text reaches the utility's stderr) |
| S4 | A task-creation failure in `fileio_start_backup_thread` starts no reader and leaves nothing to wait for. Nothing is pushed before every task exists. Created tasks are deleted and the array is freed. The caller's `error:` path and `fileio_abort_backup` → `fileio_finalize_backup_thread` do not wait on `rcv`/`wcv`. | Backup (opus) | Level 3 (actor schedule in the reviewer report). **Coordinator replay at level 5:** with `fault_injection_ids=100103`, `cubrid backupdb -C -t 3` exits 1 after 0 s with `Out of virtual memory: unable to allocate 72 memory bytes.`; the same server pid (2688252) keeps running, and the partial backup volume is destroyed (server log). |
| S5 | Allocator pairing holds. `alloc_error.hpp` is included before `memory_wrapper.hpp`, so `new (std::nothrow)` is the standard form. The preprocessor output confirms it. `memory_wrapper.cpp` replaces the nothrow `operator new` together with `operator delete`, so `delete read_tasks[i]` and `retire ()` → `delete this` both pair with it. | Systems, Backup | 3–4 (preprocessor output) |
| S6 | The lambda `[session_p]` has the same lifetime as the old `std::bind`. The writer returns only after `end_r_threads >= act_r_threads`, and the lambda is 8 bytes and trivially copyable, so `std::function` stores it inline. | Backup | 2 |
| S7 | The restoredb map insert is all-or-nothing under C++17 sequencing (right side first, then `operator[]`, then a nothrow move-assign). `goto error` releases the same resources as the other errors in that loop. | Systems, Backup | 3 (no fault-injection hook; not executed) |
| S8 | HA is not affected. Backup and restore write no log record or replication item. The tracker walks are read-only until the existing delete phase. The protocol change affects only the `NET_SERVER_CLEANFILEDB_DUMP_FILE_LIST` reply, which no HA component consumes. | Backup | 2 |
| S9 | The fault-injection points compile out of release builds (`FI_TEST` → `NO_ERROR`, `fault_injection.h:39-44`). The test-only `throw` is reachable only inside `catch_alloc_error` lambdas. | Systems, Backup | 2 |

## Coverage and verification

Full per-path table: [code-review-coverage-attempt3.md](code-review-coverage-attempt3.md).

**Shared challenge question:** "Do the new tracker-walk error returns release every page fix exactly once?" Systems (opus) and Concurrency (sonnet) answered independently. Both said yes, with matching line citations. The coordinator's runtime replay (S1) confirms it.

### Checks run

| Check | Command / location | Result |
|---|---|---|
| Debug build of the pinned head | `just configure-build` (preset `debug_gcc`) in the review worktree | pass, 1748/1748 |
| Syntax check of changed TUs, server and SA, debug and `-DNDEBUG -O2` | systems reviewer `syntax_check.py` with `-fsyntax-only -Werror` | pass. CS_MODE has no compile entry for these files and was not checked. |
| `test_alloc_error` (Catch2) | built by hand against the pinned header, debug and release flags | pass, 12 cases, 41 assertions |
| GNU indent / astyle (CI options) | `.github/workflows/codestyle.sh` options | 0 diff lines |
| `cubrid-static-check 3d41155f12 b88ecd4737` | `--compile-db build_preset_debug_gcc/compile_commands.json` | cppcheck 0, clang-tidy 0, clones 0; complexity flag N3 |
| FI 200005 replay | `cleanfiledb` default, `-c`, `-l` on testdb | default and `-c` exit 1 with the OOM message. `-l` exits 0, because `-l` does not reach the inserts (`invalid_only=false`). Server alive, DDL afterwards OK. |
| FI 100103 replay | `cubrid backupdb -C -t 3` | exit 1 in 0 s, OOM message, server alive, partial volume destroyed |
| Without FI | `cleanfiledb` default and `-l`, `backupdb -C -t 3`, `restoredb`, row count | all pass; 501 rows after restore with log replay |
| Linked TC PR rules | `cubrid-tc-rules-check --repo ~/gh/cubrid-testcases/develop --pr 9305 --base origin/develop --fetch` | `PASS: 0 error(s), 0 warning(s), 0 waived, 0 TC file(s) checked, 0 skipped`, exit 0 |

The runtime replays ran on an isolated workenv for the review worktree (`cub-workenv`, install `~/.cub/install/CBRD-29094-pr-9305/debug_gcc`). The fault-injection setting was added to the workenv `cubrid.conf` and removed after the runs. The server was stopped when the checks finished.

### Limits

- The restoredb `catch_alloc_error` path has no fault-injection hook and was not executed (S7 at level 3).
- The CS_MODE compile of the changed client files was not checked separately; the full debug build includes the CS library.
- PRE-1 is a source argument only.
- N1's version-skew behavior was not executed.

## Linked testcase PRs

| PR | Base | Changed files | Rules check |
|---|---|---|---|
| [CUBRID/cubrid-testcases#5170](https://github.com/CUBRID/cubrid-testcases/pull/5170) (`tc/pr-9305`, `097607a06c`) | develop | 0 | PASS (output below) |
| [CUBRID/cubrid-testcases-private-ex#5916](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/5916) (`tc/pr-9305`, `f802dea492`) | develop | 0 | nothing to check |

```
cubrid-tc-rules-check origin/tc/pr-9305 (097607a06c) vs origin/develop (merge-base fdb2eccda0)
PASS: 0 error(s), 0 warning(s), 0 waived, 0 TC file(s) checked, 0 skipped
Format only: label truth, the bug path, placement, and known wrong results need a reviewer.
exit=0
```

Neither TC PR has a label, Coverage line, answer file, placement or premise to judge. The PR's bug paths can only be reached through debug-only fault injection, which SQL and shell regression TCs do not enable. Its verification therefore lives in the Catch2 module and the PR's fault-injection procedure ([fi-runtime-check.sh](fi-runtime-check.sh)). This review does not require any TC changes. Keep both TC PRs open until the final merge handoff.

## Dropped candidates

| Reviewer | Candidate | Disposition |
|---|---|---|
| Systems | Unused structured-binding variables under `-Werror` with NDEBUG | Disproved: root `-Wno-unused`, and the release-flag syntax check passes |
| Systems | Size argument does not match the `%zu` message format | Disproved: every argument is `size_t` (`cubrid.msg:75`) |
| Concurrency | Double `db_shutdown` in `cleanfiledb` `error_exit` | Disproved: `error_exit` does not call it |
| Concurrency | `ER_OUT_OF_VIRTUAL_MEMORY` aborts the transaction | Disproved: `need_to_abort_tran` does not match it |
| Backup | Cleanup hangs waiting for readers after an early return | Disproved by source (S4) and by the 100103 replay |
| Backup | `goto error` jumps over an initialization | Disproved: both TUs compile |
| Backup | Lambda capture outlives the session | Disproved (S6) |

## Budget accounting

- Mode: bounded. No absolute budget was given and no hard cap was enforced, so overshoot was possible.
- Agents: 3 reviewers (Systems/opus, Concurrency+Recovery+protocol/sonnet, Backup+HA/opus), each with a target of about 40 tool calls. Reported use was about 37–46 tool calls and about 113k–155k subagent tokens each. There were no retries or continuations.
- Coordinator: the debug build, install and workenv init, static check, both fault-injection replays, the backup/restore check, adjudication and publication.
- Per-agent cost against an account allowance cannot be attributed because other sessions share the account. Unknown.

## Artifacts

- Run directory (local): `~/.local/state/cubrid-code-review/pr-9305-b88ecd4737/` holds `manifest.md`, `patch.diff`, `reviewer-*/report.md`, `evidence/replay-fi200005.txt`, `evidence/replay-fi100103.txt`, `evidence/fi100103-server-err.txt`, `evidence/replay-noFI-backup-restore.txt`, `evidence/static-check.md` and `evidence/tc-rules-check.txt`.
- The essential evidence is quoted in this report.
