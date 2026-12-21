# Code Review Coverage — CUBRID PR #9285 (`CBRD-29070`, Attempt 1)

- **Repository**: `CUBRID/cubrid`
- **Pull Request**: `https://github.com/CUBRID/cubrid/pull/9285` (`[CBRD-29070] Stop test-started cub_master in OOS concurrent insert test`)
- **Base SHA**: `5ec2446b1cd5f042a22b5f7e7607c6dfed1d9d5c` (`develop`)
- **Head SHA**: `d5c564d050066a029082b0ba2c3cb1a6d8b87221`
- **Merge-Base SHA**: `5ec2446b1cd5f042a22b5f7e7607c6dfed1d9d5c`
- **Linked TC PRs**:
  - `CUBRID/cubrid-testcases#5143` (`tc/pr-9285`, base `develop`, head `0731cf13a931b15757f4bf934aa05de75aec2133`, `changedFiles: 0`)
  - `CUBRID/cubrid-testcases-private-ex#5893` (`tc/pr-9285`, base `develop`, head `a4f9bbf44419075c6ca624902bbd20b60cb7a5ef`, `changedFiles: 0`)
- **Static Check**: `cubrid-static-check 5ec2446b1cd5f042a22b5f7e7607c6dfed1d9d5c d5c564d050066a029082b0ba2c3cb1a6d8b87221` — 0 changed C/C++ files under `src/`, nothing to check.

## Subsystem Coverage Matrix

| Path / Invariant | Primary Owner | Secondary / Cross-Domain | Evidence Level | Result | Remaining Action |
|---|---|---|---|---|---|
| [`unit_tests/oos/scripts/test_oos_concurrent_insert.py`](https://github.com/CUBRID/cubrid/blob/d5c564d050066a029082b0ba2c3cb1a6d8b87221/unit_tests/oos/scripts/test_oos_concurrent_insert.py) (`MASTER_NOT_RUNNING_RE`, `master_not_running`, `command` UTF-8 decoding) | Systems Reviewer (`Gemini Neon (XHigh)`) | Coordinator replay (`Probe D1`) | Level 5 | **Defect `REV-02` (P2)** (`ko_KR.euckr` mismatch leaks `cub_master`); `en_US.utf8` & `ko_KR.utf8` cleared | Re-verify after fix |
| [`unit_tests/oos/scripts/test_oos_concurrent_insert.py`](https://github.com/CUBRID/cubrid/blob/d5c564d050066a029082b0ba2c3cb1a6d8b87221/unit_tests/oos/scripts/test_oos_concurrent_insert.py) (`SERVER_ENTRY_RE`, `running_servers`, `server_pid`, `cub_commdb -A` guard) | Systems Reviewer (`Gemini Neon (XHigh)`) & Concurrency Reviewer (`Gemini Hydrogen (High)`) | Coordinator replay (`Probe D2`) | Level 5 | **Defect `REV-01` (P2)** (`HA-Server` killed; `cub_commdb -P` omits `HA-copylogdb`/`HA-applylogdb`); regular `Server` & pre-existing master cleared | Re-verify after fix |
| [`unit_tests/oos/scripts/test_oos_concurrent_insert.py`](https://github.com/CUBRID/cubrid/blob/d5c564d050066a029082b0ba2c3cb1a6d8b87221/unit_tests/oos/scripts/test_oos_concurrent_insert.py) (`finally` ordering, shared `cleanup_deadline`, `status-stopped` / `status-stopped-master` / `stop-master`) | Concurrency Reviewer (`Gemini Hydrogen (High)`) | Systems Reviewer & Coordinator (`Probe D3`) | Level 5 | **Defect `REV-03` (P2)** (`cleanup_deadline` starvation leaks `cub_master`); normal `server start` fail cleanup works (`Probe C`); `REV-05` (`P3`) residual boundaries | Re-verify after fix |
| [`unit_tests/oos/scripts/test_oos_concurrent_insert_driver.py`](https://github.com/CUBRID/cubrid/blob/d5c564d050066a029082b0ba2c3cb1a6d8b87221/unit_tests/oos/scripts/test_oos_concurrent_insert_driver.py) (5 new mock unit tests) | Systems Reviewer (`Gemini Neon (XHigh)`) | Coordinator (`driver-unittest`) | Level 5 | **Minor `REV-04` (P3)** (mock `stop` returns `rc=0` on `fail_start` vs real `rc=1`; untested fallback/error paths); 11/11 existing tests pass | Optional improvement |
| `src/executables/{util_service.c,commdb.c,master_request.c,master.c}` & `src/connection/connection_cl.cpp` (upstream status/shutdown contracts) | Systems Reviewer (`Gemini Neon (XHigh)`) & Concurrency Reviewer (`Gemini Hydrogen (High)`) | Coordinator (`Probes A–D`) | Level 5 (20x `cub_commdb -A`, normal/fail/HA/locale), Level 3 (`master.c` LIFO EOF reap) | Cleared for `cub_commdb -A` exit timing & debug stderr; `RISK-01` (`master.c` LIFO EOF reap lag) kept as unverified risk | Monitor / optional retry in `status-stopped` |
| [`unit_tests/oos/CMakeLists.txt`](https://github.com/CUBRID/cubrid/blob/d5c564d050066a029082b0ba2c3cb1a6d8b87221/unit_tests/oos/CMakeLists.txt) (`OOS_CONCURRENT_DB`, `RUN_SERIAL TRUE`, `TIMEOUT 60`) | Concurrency Reviewer (`Gemini Hydrogen (High)`) | Systems Reviewer | Level 3 | Single-`ctest` serialization cleared; `TIMEOUT 60` vs internal `deadline` noted in `REV-05` (`P3`); cross-process port `1523` TOCTOU noted in `RISK-02` | None for current snapshot |
| `CUBRID/cubrid-testcases#5143` & `CUBRID/cubrid-testcases-private-ex#5893` (`tc/pr-9285`) | Coordinator | — | Metadata verified (`changedFiles == 0`) | N/A — no testcase files modified (`cubrid-tc-rules-check` N/A) | None |

## Shared Challenge Question

> *"Under real CUBRID `cubrid server status`, `cubrid server start`, `cubrid server stop`, and `cub_commdb -A` behavior, can the new `cub_master` detection and cleanup logic in `test_oos_concurrent_insert.py`: (1) fail to stop a test-started `cub_master`, (2) spuriously report a cleanup failure on a healthy run, or (3) mistakenly stop a `cub_master` still needed by a pre-existing or concurrent server/process?"*

| Reviewer | Model | Independent Conclusion |
|---|---|---|
| Systems Reviewer | `Gemini Neon (XHigh)` | **(1) Yes** (`ko_KR.euckr` silent leak at Level 5; `cleanup_deadline` starvation & `master.c` LIFO EOF lag at Level 3; no `cub_commdb -A` exit race in 20/20 trials). **(2) No** on standard healthy runs (edge cases: `ko_KR.euckr` if reached, external master kill, pre-existing `my-error-db` name). **(3) Yes** (`HA-Server` kill reproduced at Level 5; `cub_commdb -P` omits HA utilities; single-`ctest` serialized by `RUN_SERIAL TRUE`). |
| Concurrency Reviewer | `Gemini Hydrogen (High)` | **(1) Yes** (`cleanup_deadline` exhaustion at Level 4; `server stop` failure leaving server alive at Level 4; `server start` timeout before port bind at Level 3; no `cub_commdb -A` exit race at Level 3). **(2) No** on single-tenant healthy runs. **(3) Yes** (concurrent `HA-Server` started after `status-before` at Level 4; pre-existing servers & single-`ctest` `RUN_SERIAL TRUE` cleared). |
| Coordinator Adjudication | — | Independent Level-5 replays (`Probes A, B, C, D1, D2, D3`) confirmed `REV-01` (`HA-Server` kill), `REV-02` (`ko_KR.euckr` leak), and `REV-03` (`cleanup_deadline` starvation), while confirming `cub_commdb -A` exits cleanly with no `status-master-stopped` race on healthy runs. |

## Non-Applicable Roles

| Role | Reason Not Applicable |
|---|---|
| Storage and performance | Diff touches only `unit_tests/oos/scripts/test_oos_concurrent_insert{,_driver}.py`; zero changes to storage, buffer pool, I/O, or query execution. |
| Recovery | Zero changes to WAL logging, undo/redo, crash recovery, checkpointing, or vacuum. |
| HA (standalone) | Zero changes to replication/failover engine code; `HA-Server` / `HA-copylogdb` / `HA-applylogdb` status-output contracts were evaluated directly under the shared challenge question. |

## Verification Checks Executed

| Check | Command | Revision / Environment | Exit | Outcome |
|---|---|---|---|---|
| Static check | `cubrid-static-check 5ec2446b1cd5f042a22b5f7e7607c6dfed1d9d5c d5c564d050066a029082b0ba2c3cb1a6d8b87221` | Pinned merge-base..head | `0` | 0 changed C/C++ files under `src/` |
| Driver unit tests | `python3 -B unit_tests/oos/scripts/test_oos_concurrent_insert_driver.py -v` | `d5c564d050` | `0` | 11/11 tests passed |
| Coordinator Probe A | `test_oos_concurrent_insert.py oosrevdb ... --sessions 2 --rows 50 --rounds 1` | Isolated `/tmp` copy of `d5c564d050` `debug_gcc_unit` (port `46100`) | `0` | `master_was_running: false`, `master_stopped: true`, 0 leftover daemons |
| Coordinator Probe B | Same as A with pre-started scratch `cub_master` (PID `1341463`) | Isolated `/tmp` sandbox | `0` | `master_was_running: true`, `'master_stopped' not in summary`, PID `1341463` preserved |
| Coordinator Probe C | `test_oos_concurrent_insert.py nonexistent_review_db ...` (`server start` fail) | Isolated `/tmp` sandbox | `1` | `cub_master` stopped (`master_stopped: true`, 0 leftover); real `cubrid server stop` exited `1` (`stop.out`) |
| Coordinator Probe D1 (`REV-02` replay) | `CUBRID_MSG_LANG=ko_KR.euckr` vs `ko_KR.utf8` + E2E run | Isolated `/tmp` sandbox | `0` | `ko_KR.utf8` matched; `ko_KR.euckr` failed match (`master_was_running: true`), leaked `cub_master` PID `1772328` |
| Coordinator Probe D2 (`REV-01` replay) | Live `HA-Server hadb` (`cubrid heartbeat start hadb`) during E2E run | Isolated `/tmp` sandbox (`ha_port=46259`) | `0` | `status-stopped.out` showed `HA-Server hadb`, driver ran `cub_commdb -A`, killed `cub_master` & HA procs |
| Coordinator Probe D3 (`REV-03` replay) | `PATH` shim delaying `cubrid server stop` 36s | Isolated `/tmp` sandbox | `1` | `status-stopped` & `status-stopped-master` timed out (`0.01s`), `stop-master` skipped, leaked `cub_master`/`cub_server`/`cub_pl` |
| TC PR verification | `gh pr view` on `CUBRID/cubrid-testcases#5143` & `CUBRID/cubrid-testcases-private-ex#5893` | Live GitHub | `0` | Both `changedFiles: 0`, `files: []` |
