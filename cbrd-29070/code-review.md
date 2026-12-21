# Code Review Report — CUBRID PR #9285 (`CBRD-29070`, Attempt 1)

- **Goal**: Review CUBRID PR [#9285](https://github.com/CUBRID/cubrid/pull/9285) (`[CBRD-29070] Stop test-started cub_master in OOS concurrent insert test`) at pinned head `d5c564d050066a029082b0ba2c3cb1a6d8b87221`, plus linked TC PRs `tc/pr-9285` (`CUBRID/cubrid-testcases#5143`, `CUBRID/cubrid-testcases-private-ex#5893`).
- **Verdict**: `changes-required`
- **Follow-up review required**: `yes` — 3 confirmed `P2` defects require code changes and delta re-verification on the updated PR head.
- **Snapshot**:
  - Repository: `CUBRID/cubrid`
  - Base SHA (`develop`): `5ec2446b1cd5f042a22b5f7e7607c6dfed1d9d5c`
  - Head SHA: `d5c564d050066a029082b0ba2c3cb1a6d8b87221`
  - Merge-base SHA: `5ec2446b1cd5f042a22b5f7e7607c6dfed1d9d5c`
  - Comparison command: `git diff 5ec2446b1cd5f042a22b5f7e7607c6dfed1d9d5c d5c564d050066a029082b0ba2c3cb1a6d8b87221`
  - Changed files (2 files, `+129/-7`):
    - [`unit_tests/oos/scripts/test_oos_concurrent_insert.py`](https://github.com/CUBRID/cubrid/blob/d5c564d050066a029082b0ba2c3cb1a6d8b87221/unit_tests/oos/scripts/test_oos_concurrent_insert.py) (`+45/-7`)
    - [`unit_tests/oos/scripts/test_oos_concurrent_insert_driver.py`](https://github.com/CUBRID/cubrid/blob/d5c564d050066a029082b0ba2c3cb1a6d8b87221/unit_tests/oos/scripts/test_oos_concurrent_insert_driver.py) (`+84/-0`)
  - Linked TC PRs: `CUBRID/cubrid-testcases#5143` (`changedFiles: 0`) and `CUBRID/cubrid-testcases-private-ex#5893` (`changedFiles: 0`) — no testcase files modified (`cubrid-tc-rules-check` N/A).
- **Principal Finding Summary**: The normal happy path, pre-existing `cub_master` preservation, and `cubrid server start` failure cleanup work cleanly on standard `en_US.utf8` / `ko_KR.utf8` non-HA runs without any `cub_commdb -A` shutdown race (`20/20` clean). However, live binary verification confirmed **3 blocking `P2` defects**: (1) `SERVER_ENTRY_RE` misses `HA-Server` entries (and `cubrid server status` / `cub_commdb -P` omits `HA-copylogdb`/`HA-applylogdb`), causing `cub_commdb -A` to kill a `cub_master` serving live HA processes; (2) `MASTER_NOT_RUNNING_RE` fails under `CUBRID_MSG_LANG=ko_KR.euckr`, silently leaking `cub_master` with exit `0`; and (3) reusing the single 35s `cleanup_deadline` across `cubrid server stop` and master cleanup starves `status-stopped`/`status-stopped-master`/`cub_commdb -A` to `0.01s` when `stop` stalls, leaking `cub_master`. Two non-blocking `P3` improvements were also identified.

---

## 1. Confirmed Findings (Blocking)

### REV-01 (`P2`): `SERVER_ENTRY_RE` / `running_servers()` ignores `HA-Server` (and `cub_commdb -P` omits HA log utilities), killing live HA processes via `cub_commdb -A`

- **Priority**: `P2` (Blocking)
- **Pinned Location**: [`unit_tests/oos/scripts/test_oos_concurrent_insert.py#L82-L97`](https://github.com/CUBRID/cubrid/blob/d5c564d050066a029082b0ba2c3cb1a6d8b87221/unit_tests/oos/scripts/test_oos_concurrent_insert.py#L82-L97), [`#L313-L314`](https://github.com/CUBRID/cubrid/blob/d5c564d050066a029082b0ba2c3cb1a6d8b87221/unit_tests/oos/scripts/test_oos_concurrent_insert.py#L313-L314) (`SERVER_ENTRY_RE`, `running_servers`, `server_pid`, `main`)
- **Upstream Contract**: [`src/executables/master_request.c#L72-L75`](https://github.com/CUBRID/cubrid/blob/d5c564d050066a029082b0ba2c3cb1a6d8b87221/src/executables/master_request.c#L72-L75), [`#L249-L250`](https://github.com/CUBRID/cubrid/blob/d5c564d050066a029082b0ba2c3cb1a6d8b87221/src/executables/master_request.c#L249-L250), [`#L307-L308`](https://github.com/CUBRID/cubrid/blob/d5c564d050066a029082b0ba2c3cb1a6d8b87221/src/executables/master_request.c#L307-L308), [`#L351-L360`](https://github.com/CUBRID/cubrid/blob/d5c564d050066a029082b0ba2c3cb1a6d8b87221/src/executables/master_request.c#L351-L360); [`src/executables/util_service.c#L1464-L1549`](https://github.com/CUBRID/cubrid/blob/d5c564d050066a029082b0ba2c3cb1a6d8b87221/src/executables/util_service.c#L1464-L1549)
- **Reachable Preconditions & Actors**: `cub_master` is initially stopped (`master_was_running = False` at `status-before`), and an HA database server (`HA-Server`) or HA log utility (`HA-copylogdb`, `HA-applylogdb`) registers on the same `cub_master` before `status-stopped` executes. Separately, at `status-before`, `server_pid()` fails to detect if `args.database` itself is already running as `HA-Server`.
- **Violated Invariant**: `cub_commdb -A` must never be executed when other CUBRID servers/processes are still using `cub_master` (CBRD-29070 expected result).
- **Source Argument**:
  - `css_process_server_list_info()` (`master_request.c:313-320, 351-360`) formats HA servers as `" HA-Server %s (rel %s, pid %d)\n"` (`HA_SERVER_FORMAT_STRING`) and omits `HA-copylogdb`/`HA-applylogdb` from `GET_SERVER_LIST` (`cub_commdb -P` / `cubrid server status`); only `GET_ALL_LIST` (`cub_commdb -O`) includes them.
  - `SERVER_ENTRY_RE = re.compile(r'^\s*Server\s+(\S+)\s+\(rel\s+[^\n]*?,\s*pid\s+(\d+)\)', re.M)` requires the line to begin with `Server`, so `HA-Server <db> ...` never matches `running_servers(stopped_output)`.
- **Independent Coordinator Replay (Level 5)**:
  - In an isolated `/tmp` sandbox copied from `d5c564d050` `debug_gcc_unit` (`port=46100`, `ha_port=46259`, `ha_mode=on` with `[@oosrevdb] ha_mode=off`), `test_oos_concurrent_insert.py oosrevdb ... --sessions 2 --rows 600 --rounds 2` started while `cub_master` was down, and a concurrent thread ran `cubrid heartbeat start hadb` (`rc=0`).
  - **Expected**: `running_servers(stopped_output)` detects `hadb`, skips `cub_commdb -A`, and keeps `cub_master` and `hadb` running.
  - **Observed** (`Probe D2`, matching Systems Reviewer `probeC_live_ha_server`):
    - `status-stopped.out`: `@ cubrid server status\n HA-Server hadb (rel 11.5.0, pid 1776524)\n`
    - `stop_master_ran: true` (`cub_commdb -A` executed), `master_stopped: true`
    - Driver exited `0` (`"status": "passed"`, `failures: []`) while killing `cub_master`, `HA-Server hadb`, `rkcheck`, `copylogdb`, and `applylogdb` (`daemons_after: []`).
- **Fix Direction**: Update `SERVER_ENTRY_RE` to match `(?:HA-)?Server`, and check `cub_commdb -O` (or check both `cubrid server status` and `cub_commdb -O` for `Server` / `HA-Server` / `HA-copylogdb` / `HA-applylogdb` / `DRIVER`) before invoking `cub_commdb -A`. Add unit tests covering `HA-Server` and HA process entries.

### REV-02 (`P2`): `MASTER_NOT_RUNNING_RE` fails under `CUBRID_MSG_LANG=ko_KR.euckr`, misdetecting `cub_master` as already running and leaking it

- **Priority**: `P2` (Blocking)
- **Pinned Location**: [`unit_tests/oos/scripts/test_oos_concurrent_insert.py#L60`](https://github.com/CUBRID/cubrid/blob/d5c564d050066a029082b0ba2c3cb1a6d8b87221/unit_tests/oos/scripts/test_oos_concurrent_insert.py#L60), [`#L78-L85`](https://github.com/CUBRID/cubrid/blob/d5c564d050066a029082b0ba2c3cb1a6d8b87221/unit_tests/oos/scripts/test_oos_concurrent_insert.py#L78-L85), [`#L215`](https://github.com/CUBRID/cubrid/blob/d5c564d050066a029082b0ba2c3cb1a6d8b87221/unit_tests/oos/scripts/test_oos_concurrent_insert.py#L215), [`#L318`](https://github.com/CUBRID/cubrid/blob/d5c564d050066a029082b0ba2c3cb1a6d8b87221/unit_tests/oos/scripts/test_oos_concurrent_insert.py#L318) (`command`, `MASTER_NOT_RUNNING_RE`, `master_not_running`, `main`)
- **Upstream Contract**: [`msg/CMakeLists.txt#L21-L25`](https://github.com/CUBRID/cubrid/blob/d5c564d050066a029082b0ba2c3cb1a6d8b87221/msg/CMakeLists.txt#L21-L25), [`src/base/language_support.c#L1158-L1187`](https://github.com/CUBRID/cubrid/blob/d5c564d050066a029082b0ba2c3cb1a6d8b87221/src/base/language_support.c#L1158-L1187), [`src/executables/util_service.c#L1866-L1877`](https://github.com/CUBRID/cubrid/blob/d5c564d050066a029082b0ba2c3cb1a6d8b87221/src/executables/util_service.c#L1866-L1877)
- **Reachable Preconditions & Actors**: Test runs in an environment with `CUBRID_MSG_LANG=ko_KR.euckr` (one of the four message catalogs installed by `msg/CMakeLists.txt`) while `cub_master` is initially stopped.
- **Violated Invariant**: A test-started `cub_master` must be stopped in `finally:` when `cub_master` was not running before the test (CBRD-29070 expected result).
- **Source Argument**:
  - `command()` (`line 60`) decodes command output with `out_path.read_text(errors='replace')` (UTF-8), replacing EUC-KR bytes of `(이)가 수행되고 있지 않습니다.` with U+FFFD (`()` etc.).
  - `MASTER_NOT_RUNNING_RE` requires exact UTF-8 `is not running.` or `(이)가 수행되고 있지 않습니다.`, so `master_not_running(before_output)` returns `False` and sets `master_was_running = True` (`line 215`), skipping `cub_commdb -A` (`line 309`). (Similarly, `line 318` would falsely report `'master absent'` under `ko_KR.euckr` if `cub_commdb -A` ran.)
- **Independent Coordinator Replay (Level 5)**:
  - Ran `cubrid server status` and `test_oos_concurrent_insert.py oosrevdb ... --sessions 1 --rows 10 --rounds 1` with `CUBRID_MSG_LANG=ko_KR.euckr` in the isolated `/tmp` sandbox (`Probe D1`, matching Systems Reviewer `probe6_e2e_ko_KR_euckr`).
  - **Expected**: `master_not_running()` returns `True`, `master_was_running: false`, and `cub_master` is stopped on exit.
  - **Observed**:
    - `cubrid server status` (decoded as UTF-8): `@ cubrid server status\n++ cubrid master () ǰ  ʽϴ.\n` (`status_ko_euckr_matched: false`, whereas `ko_KR.utf8` matched `true`).
    - `test_oos_concurrent_insert.py` exited `0` (`passed`) with `master_was_running: true`, `master_stopped: null`, leaving `cub_master` (PID `1772328`) running.
- **Fix Direction**: Pin `CUBRID_MSG_LANG=en_US.utf8` in subprocess `env` inside `command()` and/or match the ASCII-only prefix `r'^\s*\+\+\s+cubrid\s+master\b'` (safe because `util_service.c:1866-1877` emits `++ cubrid master ...` solely in the `!css_does_master_exist()` branch).

### REV-03 (`P2`): Shared 35s `cleanup_deadline` starves `status-stopped` / `status-stopped-master` / `cub_commdb -A` to `0.01s` when `cubrid server stop` stalls

- **Priority**: `P2` (Blocking)
- **Pinned Location**: [`unit_tests/oos/scripts/test_oos_concurrent_insert.py#L48-L51`](https://github.com/CUBRID/cubrid/blob/d5c564d050066a029082b0ba2c3cb1a6d8b87221/unit_tests/oos/scripts/test_oos_concurrent_insert.py#L48-L51), [`#L288-L322`](https://github.com/CUBRID/cubrid/blob/d5c564d050066a029082b0ba2c3cb1a6d8b87221/unit_tests/oos/scripts/test_oos_concurrent_insert.py#L288-L322) (`command`, `main` `finally:` cleanup)
- **Reachable Preconditions & Actors**: `master_was_running` is `False` and `status-final` + `cubrid server stop` consume >= 34.95s (compared against observed ~65–74 ms `cubrid server status` wall time) of `cleanup_deadline = time.monotonic() + 35`.
- **Violated Invariant**: The new `cub_master` cleanup path must still execute with a usable timeout budget when `server stop` consumes `cleanup_deadline`.
- **Source Argument**:
  - PR #9285 appends up to 3 new commands (`status-stopped-master`, `stop-master`, `status-master-stopped`) onto the same `cleanup_deadline` used by `status-final`, `stop`, and `status-stopped`.
  - When `cleanup_deadline <= time.monotonic()`, `command()` (`line 51`) sets `timeout=max(0.01, deadline - time.monotonic())`, starving `status-stopped` and `status-stopped-master` to 10 ms so both raise `TimeoutExpired`, causing `status_with_output()` to raise `RuntimeError` and skipping `cub_commdb -A` altogether.
- **Independent Coordinator Replay (Level 5)**:
  - Executed `test_oos_concurrent_insert.py` against the isolated `/tmp` CUBRID sandbox with a `PATH` shim delaying `cubrid server stop` by 36s (`Probe D3`, corroborating Concurrency Reviewer `probe_cleanup_deadline_exhaustion`).
  - **Expected**: `cub_master` cleanup runs with its own bounded sub-budget even if `server stop` exhausts its 35s wait.
  - **Observed**: `stop` timed out at 35s; `status-stopped` (`timed_out: True`) and `status-stopped-master` (`timed_out: True`) immediately timed out at `0.01s`; `stop_master_ran: false`, `master_stopped: null`, and `cub_master` (PID `1788995`), `cub_server` (PID `1789379`), and `cub_pl` (PID `1789383`) all leaked. (`coredumpctl` also timed out at `0.01s`.)
- **Fix Direction**: Give master cleanup its own bounded sub-deadline (e.g., `master_deadline = max(cleanup_deadline, time.monotonic() + 10)`), while noting that `unit_tests/oos/CMakeLists.txt:367` enforces an outer CTest `TIMEOUT 60`.

---

## 2. Minor Findings (`P3`, Non-Blocking)

- **`REV-04` (`P3`) — Mock fidelity & branch coverage gap in `test_oos_concurrent_insert_driver.py`**:
  - [`test_oos_concurrent_insert_driver.py#L135-L161`](https://github.com/CUBRID/cubrid/blob/d5c564d050066a029082b0ba2c3cb1a6d8b87221/unit_tests/oos/scripts/test_oos_concurrent_insert_driver.py#L135-L161): `_run_master_cleanup_case` mocks `cubrid server stop` returning `returncode: 0` even when `fail_start=True`. In real CUBRID (`util_service.c:1813-1857`, observed in Coordinator `Probe C` and Systems Reviewer `probe4_e2e_fail_start`), `cubrid server stop <db>` exits `1` when `<db>` is not running, adding a `'cleanup'` failure (`expected: 'successful server stop'`) to `summary['failures']`. Additionally, `status-stopped-master` (`line 311-312`), `cub_commdb -A` failure (`line 315-316`), and `status-master-stopped` failure (`line 318-319`) have no unit test coverage.
- **`REV-05` (`P3`) — Residual leak boundaries on `server stop` failure / `server start` timeout / CTest `TIMEOUT 60`**:
  - (a) If `cubrid server stop` fails while `args.database` remains registered in `cub_master`, `running_servers(stopped_output)` includes `args.database` and skips `cub_commdb -A` (`test_oos_concurrent_insert.py:313`, verified in Concurrency `probe_server_stop_fails_master_left`); (b) `command()` uses `process.terminate()` instead of `os.killpg()` on `start_new_session=True` children, so a `cubrid server start` timeout after `fork()` can leak `cub_master`; (c) `unit_tests/oos/CMakeLists.txt:367` enforces CTest `TIMEOUT 60` (shorter than Python's `deadline = +550` and `cleanup_deadline = +35`) with no `SIGTERM` handler in `main()`, so a CTest timeout terminates Python without executing `finally:`.

---

## 3. Safety Facts & Effects Outside the Diff

| Behavior / Unchanged Consumer | Safety Fact | Owner & Location | Evidence Level | Status |
|---|---|---|---|---|
| `cub_commdb -A` exit status, debug logging, and immediate `status-master-stopped` timing | `css_process_kill_master()` (`master_request.c:731-761`) closes `css_Master_socket_fd[0]`/`[1]` and unlinks `$CUBRID_TMP/CUBRID<port>` before `exit(1)` closes `commdb`'s `conn->fd`. `commdb -A` prints no `ERROR` (even in `debug_gcc_unit` and with read-only `$CUBRID/log`) and exits `0`; immediate `cubrid server status` gets `ECONNREFUSED`. | Systems & Concurrency (`commdb.c:383-391`, `master_request.c:731-761`, `connection_support.cpp:1079-1086`) | Level 5 (`20/20` iterations clean, read-only log probe, Coordinator `Probe A`) | **Cleared** |
| Pre-existing `cub_master` preservation (`en_US.utf8` / `ko_KR.utf8`) | `status-before` sets `master_was_running = True` when `cub_master` is already running and skips `cub_commdb -A` in `finally:`. | Systems & Coordinator (`Probe B`, `probeA_preexisting_master`) | Level 5 | **Cleared** (fails only under `ko_KR.euckr`, `REV-02`) |
| Concurrent regular (`Server`) DB preservation | `SERVER_ENTRY_RE` detects `Server <otherdb> (rel ..., pid ...)` at `status-stopped` and skips `cub_commdb -A`. | Systems (`probeB_concurrent_otherdb`) | Level 5 | **Cleared** (fails for `HA-Server` & HA log utilities, `REV-01`) |
| `cubrid server start` failure cleanup (`cub_master` up, `cub_server` fails) | `attempted_start = True` runs `finally:`; `status-stopped` sees running `cub_master` with 0 servers and `cub_commdb -A` stops it. | Coordinator (`Probe C`), Systems (`probe4_e2e_fail_start`) | Level 5 | **Cleared** (mock fidelity gap tracked in `REV-04`) |
| Single-invocation `ctest -j N` serialization | `unit_tests/oos/CMakeLists.txt:364-368, 699-706` gives all fixture-using OOS tests `RUN_SERIAL TRUE` and `RESOURCE_LOCK OOS_CONCURRENT_DB`; unserialized tests are SA-mode or mocked. | Concurrency & Systems | Level 3 (CMake & test audit) | **Cleared** (cross-invocation external sharing remains `RISK-02`) |

---

## 4. Unverified Risks, Pre-Existing Defects & Dropped Candidates

### Unverified Risks (Source-Only / Level 3)
- **`RISK-01` (`master.c` LIFO `css_Master_socket_anchor` EOF reap lag, Level 3)**: `src/executables/master.c:1167-1212, 1688` prepends newly accepted `INFO_REQUEST` (`cub_commdb -P`) entries at the head of `css_Master_socket_anchor` and breaks after servicing the first non-listen fd per `select()` iteration. If `cub_server` exits right before `master_util_wait_proc_terminate` completes, a single immediate `status-stopped` query could theoretically still see `Server <db>` before `cub_master` reaps its EOF and skip `cub_commdb -A`. Mitigated in practice by `master_util_wait_proc_terminate`'s 1s `sleep(1)` polling loop; cheapest decisive check is a short retry in `status-stopped` if `args.database` still appears right after `cubrid server stop` returned `0`.
- **`RISK-02` (Cross-invocation / external-process TOCTOU on shared port `1523`, Level 3)**: Two separate `ctest` processes or an external session sharing default `cubrid_port_id=1523` can still race between `status-before` / `status-stopped` and `cub_commdb -A`. Outside a single `ctest` invocation, this is inherent to sharing a single `cub_master` without an external lock or isolated port.

### Pre-Existing Defects (Reported Separately, Not Attributed to PR #9285)
- **`PRE-01` (Level 5, reproduced by Systems Reviewer `probeE_error_dbname`)**: `command()` (`test_oos_concurrent_insert.py:61-62`) treats any line matching `re.search(r'\bERROR\b', line, re.I)` as a command failure even when exit code is `0`. A running database whose name contains word-bounded `error` (e.g., `my-error-db`) causes `cubrid server status` to fail `status_with_output()` and abort the test.

### Candidate Disposition Summary
- **Systems Reviewer (`Gemini Neon (XHigh)`)**: 4 candidates (`SYS-01`, `SYS-02`, `SYS-03`, `SYS-04`). Accepted `SYS-01` as `REV-01` (`P2`), `SYS-02` as `REV-02` (`P2`), `SYS-03` as `REV-04` (`P3`), merged `SYS-04` Path A into `REV-03` (`P2`), and retained `SYS-04` Path B as `RISK-01` (Level 3). Retained `PRE-01` and `PRE-02` separately. Dropped: `0`.
- **Concurrency Reviewer (`Gemini Hydrogen (High)`)**: 3 candidates (`C-01`, `C-02`, `C-03`). Deduplicated `C-01` into `REV-01` (`P2`), accepted `C-02` as `REV-03` (`P2`), and accepted `C-03` as `REV-05` (`P3`). Dropped: `0`.

---

## 5. Budget Accounting

- **Budget Mode**: `bounded` (default; **no hard spending cap enforced** by harness; overshoot possible).
- **Total Envelope & Allocation**: 2 independent specialist reviewers (`Systems Reviewer` on `Gemini Neon (XHigh)`, `Concurrency Reviewer` on `Gemini Hydrogen (High)`) + coordinator runtime verification/replay + publication.
- **Model Diversity Note**: Reduced cross-vendor diversity — `invoke_subagent` exposes Gemini models only, so distinct Gemini models (`Gemini Neon (XHigh)` and `Gemini Hydrogen (High)`) were assigned to the shared challenge question.
- **Usage Telemetry**: Exact per-agent token/credit usage is **unknown** (unavailable from harness telemetry). Both reviewers completed within their bounded single-pass scopes with `0` retries.
- **Coverage Details**: See companion [`coverage.md`](code-review-coverage.md).
