# TC re-review 3: CUBRID/cubrid-testcases-private-ex#4921 (CBRD-26232) at head 23ee073f79c2

**Goal:** Re-review [CUBRID/cubrid-testcases-private-ex#4921](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/4921) after substantial updates since `vimkim`'s prior approval at head `985eb3859c7a` (2026-12-11): replacement of `cachestat` with `temp_dirty_max.c` (`/proc/self/smaps`), addition of standalone (`csql -S`) measurement, debug-build full-workload coverage, pre-measurement `check_sampler` self-check, `csql.access` cleanup, and re-alignment of `cbrd_26111` answers after merging `develop` (`8ff187c297cd`) alongside paired engine PR [CUBRID/cubrid#8547](https://github.com/CUBRID/cubrid/pull/8547) (`d9c40f896e62`, already approved).

**Readers:** The TC PR author (`hornetmj`) and `CBRD-26232` reviewers.

**Main result:** Zero confirmed blocking defects (`blocking_count: 0`, `Follow-up review required: no`, GitHub event: `APPROVE`). All items raised by `ssihil` and `beyondykk9` since `985eb3859c7a` are addressed, `temp_dirty_max.c` behaves cleanly under a live XFS page-cache probe, and all 6 modified `.answer` files match `prm_Def` at engine PR `#8547` head `d9c40f896e62` and pass `gha-ci: test_shell` run `52335390573`. Two non-blocking `P3` minor improvements are noted below.

## Verdict and follow-up

- **Verdict:** `no-confirmed-findings`
- **Blocking findings:** `0` (`P0`: 0, `P1`: 0, `P2`: 0; `P3` minor notes: 2)
- **GitHub formal review event:** `APPROVE`
- **Follow-up review required:** `no`

## Snapshot (2026-12-29 21:32 KST)

| Item | Value |
|---|---|
| TC PR | [CUBRID/cubrid-testcases-private-ex#4921](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/4921), `develop` <- `tc/pr-8547`, `OPEN`, not draft, `MERGEABLE` |
| Base (`develop`) | `8ff187c297cd516dd1461b729ab441bbfea8cdec` |
| Merge-base | `8ff187c297cd516dd1461b729ab441bbfea8cdec` |
| Head | `23ee073f79c2ce221497a4a645ca16954c071649` |
| Prior reviewed head (`vimkim`) | `985eb3859c7a0fc562e9d82ed14eaa7ba4b48532` (2026-12-11, `APPROVED`) |
| Paired engine PR | [CUBRID/cubrid#8547](https://github.com/CUBRID/cubrid/pull/8547), base `77be509f66e728587631aeeab40022233e85a04c`, head `d9c40f896e62808a7dd96188e267070701aa8959` (`APPROVED`) |
| Comparison | `git diff 8ff187c297cd516dd1461b729ab441bbfea8cdec 23ee073f79c2ce221497a4a645ca16954c071649`: 8 files changed, `+351 / -0` (staged `diff.patch` SHA-256 `f7b51dfc155fa5bda9f9933f2fdb4e694973105dd54a5ea3a1a368408a434122`) |

## Delta since prior review (`985eb3859c7a`)

Four commits since `985eb3859c7a` changed the PR's own files (plus intermediate `develop` merges):

1. **`50b1fb4c9` — RHEL 8 compatibility, SA mode, debug coverage, and rulebook cleanup:**
   - Replaced the inline Linux 6.5 `cachestat` (syscall 451) helper — which returned `ENOSYS` on RHEL 8 `4.18` kernels and previously fell back to `write_ok "temp_dirty_not_measured"` — with separate source file `shell_perf/_40_guava/cbrd_26232/cases/temp_dirty_max.c`.
   - `temp_dirty_max.c` maps each matching `<db>_t*` temporary volume file read-only (`MAP_SHARED`), checks resident pages via `mincore()`, calls `madvise(..., MADV_RANDOM)`, touches resident pages so page-table entries exist, and sums `Rss`, `Shared_Dirty`, and `Private_Dirty` for that mapping from `/proc/self/smaps`. Failure to sample now aborts with NOK rather than passing without measurement.
   - Added standalone (`csql -S`) measurement (`sa_index_build_wrote_temporary_volumes` and `sa_temporary_dirty_bounded`) after verifying `csql -S -c "select 1;"` cleaned up the server's temporary volumes.
   - Removed the early exit on debug builds (`IGNORE_TEST_PERFORMANCE = TRUE`): debug builds now execute the full `1,000,000`-row CS and SA index builds, positive-control `wrote_temporary_volumes` checks, `checkdb`, and `no_new_core`, skipping only the two dirty-ratio verdicts.
   - Bounded `temp_dirty_max` with `max_seconds=1800`, switched to `xkill_pid` in `do_cleanup()`, `exit 1` in `abort_test()`, `write_nok checkdb.log`, and updated the PR title, first-line JIRA link, `<!-- squash-message -->` block, verification table, and JIRA A/C 2–3 exclusions.
2. **`672326b7d` — Description accuracy:** Documented in `cbrd_26232.sh` that a busy storage device or memory limit evicting temporary page cache can also fail the verdicts even with the engine fix.
3. **`aeb7932a7` — `check_sampler` self-check and `csql.access` cleanup (addressing `beyondykk9`'s 3 non-blocking notes):**
   - Added `check_sampler()` before starting the server: writes an unsynced 8 MB file (`dd bs=1M count=8`, up to 3 attempts) and runs `./temp_dirty_max 100 0 sampler.stop $db_dir selfcheck`, aborting with NOK if `max_dirty_mb == 0` so a broken dirty reader can never pass the ratio checks by returning 0.
   - Added `csql.access` (left by `csql -S`) to `do_cleanup()`.
   - Softened the debug-mode comment to state that debug writes more slowly so on some machines the kernel may clean pages first.
4. **`23ee073f7` — `develop` merge (`8ff187c297cd`) and `cbrd_26111` parameter order:**
   - Brought in `CUBRID/cubrid#9330` (`runtime_memory_target`, `runtime_memory_limit`, `work_memory_policy`) in the 5 `cbrd_26111` answer files (6 hunks across both sections of `sc5_both.answer`), keeping `temp_writeback_size` at the end.

## Confirmed findings

None (`0` confirmed `P0`/`P1`/`P2` defects).

### Non-blocking minor improvements (`P3`)

1. **[P3] `cbrd_26232.sh:132` leftover database directory guard:** `mkdir -p $dbname` runs before `cubrid_createdb` without `rm -rf $dbname` first (per `shell/rules/writing-rules.md#cleanup`). If a prior interrupted run left `$dbname/`, `cubrid_createdb` could fail immediately on setup. Low practical impact on clean runs; easy one-line hardening (`rm -rf $dbname`).
2. **[P3] `cbrd_26232.sh:124` zero-cache arithmetic edge case:** If `cached` is `0` and `dirty` is `0`, `[ $((dirty * 2)) -le "${cached:-0}" ]` evaluates `0 <= 0` and writes `write_ok "${mode}_temporary_dirty_bounded"` right after `${mode}_index_build_wrote_temporary_volumes` already wrote `write_nok`. Overall TC verdict still fails via the NOK line, so this is cosmetic/diagnostic only; guarding `[ "${cached:-0}" -ge $min_temp_mb ]` (or `[ "${cached:-0}" -gt 0 ]`) would avoid a misleading `OK` line.

## Answer correctness and engine CI alignment

Checked `src/base/system_parameter.c` and `src/base/system_parameter.h` at engine PR `#8547` head `d9c40f896e62808a7dd96188e267070701aa8959`:

- `enum param_id` (`system_parameter.h:613-620`): `PRM_ID_RUNTIME_MEMORY_TARGET`, `PRM_ID_RUNTIME_MEMORY_LIMIT`, `PRM_ID_WORK_MEMORY_POLICY`, `PRM_ID_TEMP_WRITEBACK_SIZE` (`PRM_LAST_ID = PRM_ID_TEMP_WRITEBACK_SIZE`).
- `prm_Def` (`system_parameter.c:6026-6071`): `PRM_ID_TEMP_WRITEBACK_SIZE` (`PRM_FOR_SERVER | PRM_USER_CHANGE | PRM_SIZE_UNIT | PRM_DIFFER_UNIT | PRM_RELOADABLE`, default `256` pages = `4.0M`) is the final entry, immediately after `PRM_ID_WORK_MEMORY_POLICY`.
- All 5 `cbrd_26111` answers (`sc2_both_-C.answer`, `sc2_both_-S.answer`, `sc2_exclude_ha.answer`, `sc5.answer`, and both sections of `sc5_both.answer`) and `bug_bts_5423.answer` (`[S ] temp_writeback_size=4.0M (4.0M)`) match this exact order and default output.
- In engine PR `#8547` `gha-ci` run `52335390573` (head `d9c40f896e62`), `build (debug)`, `build (release)`, `test_medium`, `test_sql`, `test_sql_by_cci`, and `Check TC PRs` all succeeded. `test_shell` failed solely on `shell/_37_elderberry/cbrd_23842_cdc/ddl/view/view03/cases/view03.sh` (classified `flaky` by `cubrid-tc-health`), so `cbrd_26111` and `bug_bts_5423` passed against the paired engine head.
- Checked `origin/develop` (`bdddb46b8ad8`) ahead of merge-base `8ff187c297cd`: zero commits touch any of the 8 PR paths.

## Safety facts and effects outside the diff

- **No `SIGBUS` from temporary volume truncation in `temp_dirty_max.c`:** `temp_dirty_max.c` `mmap`s `<dbname>_t*` files of `st.st_size` bytes and reads `map[i * pg]`. A repo-wide search of `src/` shows `fileio_truncate` (`src/storage/file_io.c:2524`) has zero callers, and CUBRID removes temporary volumes via `disk_unformat` -> `fileio_unformat` (which unlinks after closing rather than shrinking active mapped files). `madvise(..., MADV_RANDOM)` also avoids unnecessary readahead faults.
- **`/proc/self/smaps` dirty accounting across RHEL 8 (4.18) and RHEL 9 (5.14):** `Shared_Dirty + Private_Dirty` counts page-cache pages marked `PageDirty` regardless of which process wrote them (`smaps_account` in Linux MM), excluding pages already under writeback. `check_sampler()` verifies this empirically before testing begins.
- **Process and file cleanup:** `measure_index_build()` touches `sampler.stop`, calls `wait $sampler_pid`, and clears `sampler_pid`. `do_cleanup()` terminates any remaining `$sampler_pid` via `xkill_pid`, stops/deletes `db26232`, and removes `load.sql`, `*.log`, `*.out`, `csql.err`, `csql.access`, `temp_dirty_max`, and `sampler.stop`.

## Verification

| Check | Scope / Target | Result |
|---|---|---|
| `temp_dirty_max` live XFS probe (coordinator, Linux `5.14.0-570.30.1.el9_6.x86_64`) | Unsynced 8 MB file -> `sync -f` -> background 0.35s + `stop_file` | Pre-sync: `max_dirty_mb=8 max_cached_mb=8 file_samples=1` (rc 0). Post-sync: `max_dirty_mb=0 max_cached_mb=8 file_samples=1` (rc 0). Background + `stop_file`: `max_dirty_mb=0 max_cached_mb=8 file_samples=5` (rc 0) |
| `gcc -Wall -Wextra -Wpedantic -O2 -fsyntax-only` | `temp_dirty_max.c` | Exit 0, 0 warnings |
| `bash -n` | `cbrd_26232.sh` | Exit 0 |
| `cubrid-tc-rules-check` | `HEAD` vs `origin/develop` | Exit 0 (`0 error(s), 3 warning(s)`); rulebook tool skips `shell_perf` so rules were audited manually against `shell/AGENTS.md`, `shell/rules/writing-rules.md`, and `shell/rules/test-perspectives.md` |
| Engine `prm_Def` & `gha-ci` | Engine PR `#8547` head `d9c40f896e62` | Exact parameter order match; `cbrd_26111` & `bug_bts_5423` pass in run `52335390573` |
| End-to-end `cbrd_26232` DB runs (author + `beyondykk9` on PR) | Release & debug on engine PR `#8547` vs pre-fix `develop` | Pre-fix release `aa1a13a1f77d`: 63/63 MB CS, 71/71 MB SA (NOK); fixed release `d9c40f896e62`: 11/63 MB CS, 3/71 MB SA (6/6 OK); fixed debug `d9c40f896e62`: 15/63 MB CS, 3/71 MB SA (4/4 OK, ratio checks skipped) |

## Unverified risks and coverage limits

- **RHEL 8 (`4.18`) / dedicated `shell_perf` host execution:** Neither the author nor this coordinator ran `cbrd_26232.sh` directly on the dedicated `4.18` `shell_perf` hardware. Mitigated by `beyondykk9`'s kernel `smaps_account` check on `4.18`, `check_sampler()` pre-flight verification (which fails with NOK if dirty pages ever read as 0), and coordinator XFS execution of `temp_dirty_max` on `5.14`.

## Budget accounting

- **Budget mode:** Bounded default (coordinator only; no subagent reviewers spawned, since scope is 1 shell_perf TC + 6 single-line `.answer` updates and engine PR `#8547` is already approved).
- **Hard cap:** None enforced.
- **Usage:** Unmeasured.
