# Code Review Report — CUBRID/cubrid#9392 (CBRD-29180)

- **Repository:** `CUBRID/cubrid`
- **Pull Request:** [#9392 — `[CBRD-29180] Wait for a killed process that still holds a volume lock instead of failing the mount`](https://github.com/CUBRID/cubrid/pull/9392)
- **Author:** `beyondykk9` (Byungwook Kim)
- **JIRA Issue:** [CBRD-29180](https://jira.cubrid.org/browse/CBRD-29180) (context TC PR: `CUBRID/cubrid-testcases-private-ex#6031`, not reviewed here)
- **Reviewed Snapshot:**
  - Base ref / SHA: `develop` / `ba3f0138a94cc8d75cc92ae07b0870aaef0ae326`
  - Head ref / SHA: `CBRD-29180` / `a8c982e8778d2324f749b9cf9f4440ea2761ccec`
  - Merge-base SHA: `aa1a13a1f77d7a3a7b5740cd9060ff0ddcade8f2`
  - Changed file (1 file, +79/-0): [`src/storage/file_io.c`](https://github.com/CUBRID/cubrid/blob/a8c982e8778d2324f749b9cf9f4440ea2761ccec/src/storage/file_io.c)
- **Review Date:** 2026-12-22 (Asia/Seoul)
- **Reviewer:** `vimkim` (coordinator + 3 specialist subagents)

## Verdict and Follow-up

- **Verdict:** `changes-required`
- **Follow-up review required:** `yes` — Blocking concurrency and liveness defects (`F-01`, `F-02`, `F-03`) are confirmed against the compiled `csql -S` binary and require code fixes plus re-verification before merge.

While PR #9392's Linux `/proc/<pid>/status` check succeeds on the single-waiter zombie happy path and keeps live-holder rejection working, keeping waiters polling across a killed holder's exit/reap boundary newly exposes a **critical mutual-exclusion bypass (`F-01`, P1)** in `fileio_lock()` — allowing both concurrent double-mount and single-waiter lockless mount — alongside a **PR-introduced `ENOENT` TOCTOU (`F-02`, P2)** and a **lockby-file truncation race (`F-03`, P2)** that cause spurious `ER_IO_MOUNT_LOCKED` failures even after the lock is free or validly held.

---

## Confirmed Findings

### [F-01] `P1` — `fileio_lock()` `ESRCH` fallthrough allows concurrent double-mount and single-waiter lockless mount across exiting-holder teardown

*(Note: `hornetmj` previously identified the multi-waiter concurrent mount case in PR review comment. This review independently reproduced both the multi-waiter double-mount and a single-waiter lockless mount where `fileio_lock()` returns `FILEIO_LOCKF` with zero kernel `fcntl` locks held.)*

- **Location:** [`src/storage/file_io.c:996-1197`](https://github.com/CUBRID/cubrid/blob/a8c982e8778d2324f749b9cf9f4440ea2761ccec/src/storage/file_io.c#L996-L1197) (`fileio_lock`, specifically `retry = false` at line 1061, the `!(... && fileio_is_terminated_process (pid) != 0 && errno == ESRCH)` bypass at lines 1107-1166, and the exiting-holder wait loop at lines 1111-1122).
- **Preconditions and Actors:** Non-Windows (`!defined(WINDOWS)`), `PRM_ID_IO_LOCKF_ENABLE == true` (default), same user and host. Killed lock holder `P` (`kill -9`) still holds `fcntl(F_WRLCK)` on a volume (notably `<db>_lgat`, which is the sole lock barrier for `boot_restart_server()` in both `cub_server` and `csql -S`, since data volumes and DWB pass `lock_wait = false`), and 1 or more processes (`A`, `B`) call `fileio_lock()` while `P` is tearing down.
- **Violated Invariant:** Volume-mount mutual exclusion (`fileio_lock()` must never return `FILEIO_LOCKF` unless `fileio_lock_file_write()` most recently succeeded for the caller).
- **Mechanism & Attribution:**
  - Although the legacy `ESRCH` "runaway lock" fallthrough existed on the base commit (`aa1a13a1`), waiters on base (`dowait == false`) failed immediately on their first check whenever `P` was still in `State: Z` or exiting (`kill(pid, 0) == 0`). By polling every 100 ms across `P`'s exit and reap window (`file_io.c:1111-1122`), PR #9392 directly steers single and multiple waiters across `exit_files()` -> `exit_notify()` -> parent reap:
  1. **Multi-waiter double-mount (Schedule ME-2):** `P` finishes exiting and is reaped. Waiter `A` wakes from `usleep()`, acquires `fcntl(F_WRLCK)` at line 1044, and has not yet updated `<vol>__lock` (line 1170). Waiter `B` fails `fileio_lock_file_write()`, reads stale PID `P` from `<vol>__lock`, receives `kill(P, 0) == -1 (ESRCH)`, skips the `if (!( ... ))` block with `retry == false`, exits the `while` loop without holding `fcntl`, overwrites `<vol>__lock`, and returns `FILEIO_LOCKF` simultaneously with `A`.
  2. **Single-waiter lockless mount (Schedule ME-1):** Even with only a single waiter `A`, if `P` is killed and reaped *between* `A`'s failed `fileio_lock_file_write()` (line 1044) and `A`'s `fileio_is_terminated_process(P)` check (line 1109), `A` also exits the `while` loop with `retry == false` and returns `FILEIO_LOCKF` while holding **zero** kernel `fcntl` locks — allowing any subsequent `cub_server`, `csql -S`, or admin utility to mount the live database concurrently.
- **Coordinator Independent Replay (Level 5 — `debug_gcc` build of `a8c982e877`):**
  - **Probe 1A (Multi-waiter double-mount):** A multi-threaded `exiting_holder` (`State: Z`, worker thread holding `fcntl` on `probe_db_lgat` for 500 ms) exited and was reaped. Waiter A (`csql -S`, `PID 1065354`) was paused in `gdb` at `src/storage/file_io.c:1170` (`result=0` / `FILEIO_LOCKF`) while `/proc/locks` confirmed `POSIX ADVISORY WRITE 1065354` and `probe_db_lgat__lock` still contained the predecessor PID `1018477`. Concurrent Waiter B (`csql -S -u dba probe_db -c "select 'WAITER_B_MOUNTED'"`) **mounted and succeeded (`exit 0`)**, and Waiter B's `fileio_unlock()` unlinked `probe_db_lgat__lock`, after which Waiter A resumed and also executed `'WAITER_A_MOUNTED'` (`exit 0`).
  - **Probe 1C (Single-waiter lockless mount):** Waiter A (`csql -S`, `PID 1079037`) paused at `file_io.c:1106` (`retry=0`, `pid_read=1078920`) after failing `fcntl` while `exiting_holder` (`1078920`) held the lock. After `1078920` finished exiting and was reaped (`/proc/locks` empty), Waiter A resumed to `file_io.c:1197` (`return result`), where GDB printed `result=0 (FILEIO_LOCKF=0, FILEIO_NOT_LOCKF=2)`, `/proc/locks` confirmed zero kernel `fcntl` locks held, and `csql -S` mounted the database and executed `'LOCKLESS_MOUNT_OK'` (`exit 0`).
- **Impact:** Simultaneous mounts of `_lgat`, data volumes, and DWB (`dwb_load_and_recover_pages()`, `log_recovery()`) cause silent WAL and database corruption (and also affect `copylogdb` via `fileio_lock()`).
- **Suggested Fix Direction:** Remove the lockless `ESRCH` fallthrough. When `fileio_lock_file_write()` fails and `kill(pid, 0) == -1 && errno == ESRCH`, do **not** fall out of the loop returning `FILEIO_LOCKF`; retry `fileio_lock_file_write()` via `retry = true; goto again;` (after a short bounded sleep if contended by a writer that has not yet written `__lock`), returning `FILEIO_NOT_LOCKF` if `fcntl` still cannot be acquired within the bounded retry budget.

---

### [F-02] `P2` — TOCTOU between `kill(pid, 0)` and `/proc/<pid>/status` in `fileio_is_exiting_process()` causes spurious `ER_IO_MOUNT_LOCKED`

- **Location:** [`src/storage/file_io.c:932-937`](https://github.com/CUBRID/cubrid/blob/a8c982e8778d2324f749b9cf9f4440ea2761ccec/src/storage/file_io.c#L932-L937) (`fileio_is_exiting_process`) and [`src/storage/file_io.c:1109-1122`](https://github.com/CUBRID/cubrid/blob/a8c982e8778d2324f749b9cf9f4440ea2761ccec/src/storage/file_io.c#L1109-L1122) (`fileio_lock`).
- **Preconditions and Actors:** Linux (`defined(LINUX)`), `dowait == false`, exiting holder `P` finishes teardown and is reaped *after* `fileio_is_terminated_process(P)` succeeds (`kill(P, 0) == 0`) and *before* `fileio_is_exiting_process(P)` reads `/proc/<P>/status`.
- **Violated Invariant:** Liveness — a mount must not spuriously fail with `ER_IO_MOUNT_LOCKED` when the killed holder has finished exiting and freed the lock.
- **Mechanism & Attribution:** Directly introduced by PR #9392. When `fopen("/proc/%d/status", "r")` fails with `ENOENT` (or `fgets()` hits `ESRCH` / EOF on a dying `/proc` entry), `fileio_is_exiting_process()` returns `false`. Because `dowait == false`, `fileio_lock()` immediately reports `ER_IO_MOUNT_LOCKED` and returns `FILEIO_NOT_LOCKF` even though no process holds the lock anymore.
- **Coordinator Independent Replay (Level 5 — `debug_gcc` build of `a8c982e877`):**
  - **Probe 2:** `exiting_holder` (`PID 1087878`, `State: Z`) held `probe_db_lgat`. `csql -S` (`PID 1088032`) passed `fileio_is_terminated_process(1087878)` while `1087878` was alive and hit breakpoint `file_io.c:933` (`fileio_is_exiting_process(pid=1087878)`). After `1087878` exited and was reaped (`/proc/locks` empty), `finish` showed `fileio_is_exiting_process` returned `false`, and `continue` caused `csql -S` to fail with exit code `1`:
    `ERROR: Unable to restart/initialize the database server. Unable to mount disk volume ".../probe_db_lgat". ... in use by user vimkim on process 1087878 of host dev2 ...`
- **Suggested Fix Direction:** Distinguish process disappearance (`fopen == NULL && errno == ENOENT`, or `ferror(fp) && errno == ESRCH`) from a live non-exiting process (e.g., return an enum `ALIVE`/`EXITING`/`GONE`, or treat `ENOENT`/`ESRCH` as retryable within the exiting-wait budget so `fileio_lock()` loops back to `again:` and retries `fileio_lock_file_write()`).

---

### [F-03] `P2` — `fopen(name_info_lock, "w")` truncation + stdio buffering window causes spurious `ER_IO_MOUNT_LOCKED` (`user ??? on process 0 of host ???`)

- **Location:** [`src/storage/file_io.c:1056-1099`](https://github.com/CUBRID/cubrid/blob/a8c982e8778d2324f749b9cf9f4440ea2761ccec/src/storage/file_io.c#L1056-L1099) and [`src/storage/file_io.c:1170-1185`](https://github.com/CUBRID/cubrid/blob/a8c982e8778d2324f749b9cf9f4440ea2761ccec/src/storage/file_io.c#L1170-L1185) (`fileio_lock`).
- **Preconditions and Actors:** Waiter `A` acquires `fcntl(F_WRLCK)` and calls `fopen(name_info_lock, "w")` (line 1170), truncating the file to 0 bytes while calling `GETHOSTNAME()`, `getuserid()`, and buffering `fprintf()` until `fclose()` (line 1184). Concurrent waiter `B` fails `fcntl` and opens `name_info_lock` (line 1056) during this window.
- **Violated Invariant:** Atomic metadata publication — concurrent waiters must not observe a 0-byte `name_info_lock` that suppresses exiting-holder detection and produces `"???" 0 "???"` errors.
- **Mechanism & Attribution:** Pre-existing `lockby` protocol newly exposed when multiple waiters converge on `P`'s teardown in PR #9392. Because `fp != NULL` (the truncated 0-byte file exists), `B` skips the `fp == NULL` 3 s retry, fails `fscanf(...) != 4`, sets `user="???"`, `host="???"`, `pid=0`, skips exiting/same-user checks, and immediately fails with `ER_IO_MOUNT_LOCKED` (and if `A` is `kill -9`'d inside lines 1170–1183, `name_info_lock` remains 0 bytes for subsequent starters).
- **Coordinator Independent Replay (Level 5 — `debug_gcc` build of `a8c982e877`):**
  - **Probe 2B:** Waiter A (`PID 1072345`) was paused at `file_io.c:1171` right after `fopen(name_info_lock, "w")` (0-byte `probe_db_lgat__lock`). Concurrent Waiter B (`csql -S`) exited with `exit 1` and printed:
    `ERROR: ... in use by user ??? on process 0 of host ??? since Thu Jan  1 09:00:00 1970.`
- **Suggested Fix Direction:** Pre-format the lockby string into a stack buffer and write it atomically via a temporary file in the same directory + `rename()` while holding the `fcntl` lock (cleaning up the temp file on failure).

---

### [F-04] `P3` (Minor / Non-blocking) — `fileio_is_exiting_process()` misses thread-directed `SIGKILL` (`tgkill` / `SigPnd`) and lacks `strtoull` overflow guard

- **Location:** [`src/storage/file_io.c:939-962`](https://github.com/CUBRID/cubrid/blob/a8c982e8778d2324f749b9cf9f4440ea2761ccec/src/storage/file_io.c#L939-L962) (`fileio_is_exiting_process`).
- **Observed Kernel Behavior (Probe 3 — Level 4 on Linux `5.14.0-570.30.1.el9_6.x86_64`):**
  - **Standard `kill(pid, SIGKILL)` (`PIDTYPE_TGID`, 1.5 GB dirty anon mmap):** **CLEARED.** Across 100 samples (99 ms `exit_mm()` teardown while `locked=1`, `State=R`), `ShdPnd` remained `0000000000000100` (`0x100`) until `State=Z`, so `fileio_is_exiting_process()` returned `true` throughout.
  - **Thread-directed `tgkill(pid, pid, SIGKILL)` (`PIDTYPE_PID`, 1.5 GB dirty anon mmap):** **CONFIRMED KERNEL GAP.** Across 105 samples (105 ms while `locked=1`, `State=R`), both `SigPnd` and `ShdPnd` were `0000000000000000` (`0x0`), so `fileio_is_exiting_process()`'s predicate returned `false`.
  - **128-signal `strtoull` overflow:** `strtoull(line + 7, NULL, 16)` ignores `errno` / `endptr`; on 128-signal Linux architectures (`_NSIG == 128`, 32 hex digits), `strtoull` overflows to `ULLONG_MAX` (`ERANGE`), which sets bit `SIGKILL - 1` for every live process.
- **Suggested Fix Direction:** Check `SigPnd:` alongside `ShdPnd:` and validate `strtoull` (`errno = 0`, `endptr != p && errno == 0`, or parse the trailing 16 hex chars). Note that while a `tgkill`-killed process is inside `exit_mm()`, neither `SigPnd` nor `ShdPnd` retains `SIGKILL`, so full coverage of non-`ShdPnd` teardowns would require checking `PF_EXITING` (`0x4` in `/proc/<pid>/stat` flags) if desired.

---

## Safety Facts and Effects Outside the Diff

- **Sole Recovery/Boot Lock Barrier (`src/transaction/boot_sr.c:2529`, `src/transaction/log_page_buffer.c:1612`):** Both `cub_server` (`src/communication/network_sr.c:1342`) and `csql -S` acquire `fileio_lock(..., dowait = false)` first on `<db>_lgat` via `logpb_fetch_header_from_active_log()`. Subsequent data volume mounts (`boot_sr.c:1277, 2589, 2650`), DWB recovery (`src/storage/double_write_buffer.cpp:3228`), and server archive log mounts pass `lock_wait = false` and rely entirely on `<db>_lgat` having guaranteed mutual exclusion.
- **HA Utilities (`src/transaction/log_writer.c`, `src/transaction/log_applier.c`):** `copylogdb` calls `fileio_lock()` for copied `_lgat` and archive logs (`log_writer.c:311, 548, 1362, 1564`), inheriting `F-01`/`F-02`/`F-03`. `applylogdb` never calls `fileio_lock()`, using `fileio_lock_la_log_path()` (`file_io.c:1210`) and `fileio_lock_la_dbname()` (`file_io.c:1363`) instead; neither has the `ESRCH` fallthrough.
- **Cleared Effects:**
  - On-disk log/page formats, replication wire protocol, and HA heartbeat protocol are untouched.
  - Happy-path exiting zombie holder (`Probe 4A`: `exiting_holder` `State: Z` for 400 ms -> `csql -S` succeeded, `exit 0`, 2645 ms) and live non-exiting holder (`Probe 4B`: `exiting_holder` `State: S` -> `csql -S` failed immediately with `ER_IO_MOUNT_LOCKED` in 28 ms, `exit 1`) work as intended.
  - GNU `indent` (`2.2.11`) check: exit `0`, zero diff.
  - `cubrid-static-check` (`aa1a13a1f7..a8c982e877` with `debug_gcc` `compile_commands.json`): exit `0`, 0 new `cppcheck`, `clang-tidy`, `PMD CPD`, or `lizard` complexity warnings (`fileio_lock` CCN `34->38`, `fileio_is_exiting_process` CCN `10`).

---

## Unverified Risks, Minor Items, and Dropped Candidates

### Unverified Risks (Source-only, Level 2–3 — No Execution Replay)
1. **`U-01` (Medium — HA `cub_master` `CONFIRM_START` 60 s demotion budget):** `boot_restart_server()` executes `fileio_lock()` *before* `css_init()` registers `cub_server` with `cub_master` (`src/communication/network_sr.c:1342-1351`). `FILEIO_MAX_WAIT_EXITING_HOLDER_MSECS` (60 s) matches the entire default `ha_max_process_start_confirm * ha_process_start_confirm_interval_in_msecs` budget (`20 * 3000 ms = 60 s`, `src/executables/master_heartbeat.c:3903-3934`), leaving zero margin for `dwb_load_and_recover_pages()` / `log_recovery()` before triggering automatic HA master demotion (`HB_RJOB_DEMOTE_START_SHUTDOWN`). *Owner:* `reviewer-recovery-ha` / author; *Next check:* HA failover timing test or cap wait budget below `CONFIRM_START`.
2. **`U-02` (Medium — `applylogdb` `fileio_lock_la_log_path()` asymmetry):** `fileio_lock_la_log_path()` (`src/storage/file_io.c:1210`) lacks PR #9392's exiting-holder wait, so `applylogdb` restarted immediately after `kill -9` can still fail with `ER_IO_MOUNT_LOCKED` (`src/executables/util_cs.c:4520`). *Owner:* `reviewer-recovery-ha`.
3. **`U-03` (Low — `EINTR` / `dowait` / edge-case hygiene):**
   - `usleep()` returning `EINTR` unconditionally adds 100 ms to `exiting_wait_msecs`, allowing frequent signals to burn the 60 s wait budget early (`file_io.c:1118-1119`; `clock_gettime(CLOCK_MONOTONIC)` + `nanosleep()` avoids this).
   - `dowait == true` (`databases.txt`) compounds `exiting_wait_msecs` (60 s) + `max_num_loops` (300 s) = 360 s, and a holder killed mid-`dowait` still sleeps in 3 s steps for up to 60 s (`file_io.c:1134-1153`).
   - `cuserid(login_name)` (`file_io.c:1103`) leaves `login_name` unchecked/empty on unmapped container UIDs (while `getuserid()` at line 1178 writes `"???"`), `pid <= 0` is passed to `kill(pid, 0)` (`file_io.c:1109`), `GETHOSTNAME` return value coupling at lines 1108/1111, and `!defined(LINUX) && !defined(WINDOWS)` leaves parameter `pid` unused in `fileio_is_exiting_process()`.

### Pre-existing Unrelated Defects (Separate from PR #9392)
- `fileio_unlock()` calls `remove(name_info_lock)` before `fileio_unlock_file()` (`file_io.c:1665-1666`), and `fileio_lock()` does not reset `num_loops` when `fp == NULL` retries for `dowait == false` (`file_io.c:1057-1074`).

### Dropped / Disproven Candidates
- **Single-threaded `kill(pid, SIGKILL)` missing `ShdPnd` during `exit_mm()` (`reviewer-systems` hypothesis):** **Disproven** by Probe 3 (`ShdPnd=0x100` persisted across all 100 samples during `exit_mm()`).
- **Uninitialized `host2` on `GETHOSTNAME` failure:** **Cleared** (`*host2 = '\0'` at `file_io.c:1102` precedes `GETHOSTNAME`).
- **Permanent zombie / PID reuse unbounded polling / `line[256]` truncation / `FILE *` leaks:** **Cleared** by source inspection.

---

## Coverage and Verification Summary

See [pr-9392-coverage.md](pr-9392-coverage.md) for the complete per-hunk coverage table and [pr-9392-handoff.md](pr-9392-handoff.md) for follow-up delta instructions.

### Checks Executed

| Check | Revision / Build | Command | Exit | Outcome |
|---|---|---|---|---|
| Build & install | `a8c982e877` (`debug_gcc`) | CMake `debug_gcc` configure, build, and isolated install | 0 | Passed (2m21s) |
| Static analysis | `aa1a13a1f7..a8c982e877` | `cubrid-static-check` (`cppcheck`, `clang-tidy`, `PMD CPD`, `lizard`) | 0 | Passed; 0 new findings |
| Formatting | `a8c982e877` | `indent -l120 -lc120 -st < src/storage/file_io.c \| diff -u ...` | 0 | Passed; 0 diff (`GNU indent 2.2.11`) |
| Probe 1A (GDB) | `a8c982e877` (`debug_gcc`, `stored_procedure=no`) | Waiter A paused at `file_io.c:1170` holding `fcntl`; concurrent Waiter B | 0 | **Reproduced `F-01`:** Waiter A held `/proc/locks` `WRITE`; Waiter B returned `exit 0` (`'WAITER_B_MOUNTED'`) & deleted `__lock` |
| Probe 1C (GDB) | `a8c982e877` (`debug_gcc`, `stored_procedure=no`) | Waiter A paused at `file_io.c:1106`, holder reaped | 0 | **Reproduced `F-01` (ME-1):** `fileio_lock()` returned `0 (FILEIO_LOCKF)` with **0** `/proc/locks` entries; `csql -S` exited `0` |
| Probe 1B (race) | `a8c982e877` (`debug_gcc`, `stored_procedure=no`) | 25 rounds x 8 concurrent `csql -S` (`select count(*) from db_class`) | 0 | 24 rounds `ok=1/err=7`, 1 round `ok=5/err=3` (fast query completed sequentially within round; deterministic 1A/1C proves defect) |
| Probe 2 (GDB) | `a8c982e877` (`debug_gcc`, `stored_procedure=no`) | Paused at `file_io.c:933` (`fileio_is_exiting_process`), holder reaped | 0 | **Reproduced `F-02`:** `fileio_is_exiting_process()` returned `false`; `csql -S` failed `exit 1` with `ER_IO_MOUNT_LOCKED` on free lock |
| Probe 2B (GDB) | `a8c982e877` (`debug_gcc`, `stored_procedure=no`) | Waiter A paused at `file_io.c:1171` with 0-byte `__lock`; concurrent Waiter B | 0 | **Reproduced `F-03`:** Waiter B failed `exit 1` (`user ??? on process 0 of host ??? since Thu Jan 1 09:00:00 1970`) |
| Probe 3 (kernel) | Linux `5.14.0-570.30.1.el9_6.x86_64` | 1.5 GB anon mmap child, `kill` vs `tgkill` `/proc/<pid>/status` poll | 0 | `kill -9` kept `ShdPnd=0x100` (cleared); `tgkill` had `State=R, ShdPnd=0x0` for 105 ms (`F-04`) |
| Probe 4 (sanity) | `a8c982e877` (`debug_gcc`) | `exiting_holder` (`400ms zombie` / `2000ms live`) + `csql -S` | 0 / 1 | Zombie holder waited & mounted (`exit 0`, 2645 ms); live holder rejected (`exit 1`, 28 ms) |

### Coverage Limits & Budget Accounting

- **Budget mode:** `bounded` (default; no hard cap enforced by harness).
- **Agents:** 3 read-only `research` subagents (`reviewer-systems` on `Gemini Neon (High)`, `reviewer-concurrency-storage` on `Gemini Hydrogen (High)`, `reviewer-recovery-ha` on `Gemini Hydrogen (High)`) + coordinator build/static-check/probes. Cross-vendor Claude models were unavailable via `invoke_subagent`. Per-agent token usage is `unknown` (account telemetry unavailable).
- **Untested scopes:** Non-Linux (`WINDOWS`, macOS/BSD/AIX) compile and runtime paths were inspected by source only; HA `cub_master` `CONFIRM_START` (`U-01`) and `applylogdb` (`U-02`) were not executed in an HA cluster; base commit `aa1a13a1` was not separately compiled (attribution of PR #9392's polling exposure is established from source diff and PR #9392's own reproduction table).
