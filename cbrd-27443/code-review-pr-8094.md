# Code Review Report — CUBRID PR #8094 (`[CBRD-27443]`)

- **Review Goal**: Self-review gate (`cubrid-static-check` + `cubrid-code-review` + Greptile check) for PR [`CUBRID/cubrid#8094`](https://github.com/CUBRID/cubrid/pull/8094) before Ready-for-review transition.
- **Snapshot Reviewed**:
  - `base` / `merge_base`: `ee53a5045e4403395d4519684768dab6fc8c9447`
  - `head`: `519f8dc7349f33fdb87867e693b6bd03cdc78502`
  - Date: 2026-12-23 (Asia/Seoul)
- **Verdict**: **`changes-required`**
- **Follow-up review required**: **`yes`** (blocking defects must be fixed before Ready-for-review / merge; HA runtime fault-injection scenarios in `handoff.md` also remain unexecuted).
- **Findings Summary**: Confirmed **4 blocking defects** (`P1`: 1, `P2`: 3) via local runtime reproduction against the `debug_gcc` install (`519f8dc734`): `CONC-01` (`as_activate` storing `pid = -1` and unguarded `kill(pid, 0)` in `find_idle_cas`), `CONC-02` (`SIGPIPE` terminating `cubrid_broker` mid-startup when stdout closes early), `SYS-01`/`CONC-03` (100 ms `console_log::lock` starvation causing spurious rollback), and `CONC-04` (`admin_add_cmd` missing SHM/slot rollback on failure). Material unverified HA failover risk (`HA-001`) and lock-hold risk (`HA-003`) are also flagged for follow-up. Greptile (`greptile-apps[bot]`) posted no inline threads.

---

## 1. Confirmed Findings (Reproduced Against Pinned Implementation)

### `[P1]` `CONC-01`: `as_activate()` stores `pid = -1` on exec failure and `find_idle_cas()` calls `kill(pid, 0)` without checking `pid > 0`

- **Locations**: `src/broker/broker_admin_pub.c:3575` (`as_activate`), `src/broker/broker.c:2808` (`find_idle_cas`), `src/broker/broker.c:1001,1046` (`receiver_thr_f`).
- **Preconditions & Violated Invariant**: Non-shard broker (`shard_flag == OFF`) where `group->start()` fails `execve()` for `cub_cas` (`exec_failed == true`). A failed CAS slot must never store an invalid PID (`<= 0`) that `kill(pid, ...)` treats as a process-group (`0`) or UID-wide (`-1`) target.
- **Root Cause**:
  1. `group->start()` returns `-1` while leaving `broker_process_group::m_error == 0` when `exec_failed == true` (`src/broker/broker_process.cpp:177-180`).
  2. Unlike `br_activate()` (`broker_admin_pub.c:3274`) and `proxy_activate_internal()` (`3787`), `as_activate()` writes raw `-1` into `as_info->pid` (`3575`), sets `uts_status = UTS_STATUS_IDLE` (`3583`), and marks `service_flag = SERVICE_ON` (`3586`).
  3. `find_idle_cas()` evaluates `shm_appl->as_info[i].uts_status == UTS_STATUS_IDLE && kill (shm_appl->as_info[i].pid, 0) == 0` without checking `pid > 0`. On Linux, `kill(-1, 0)` succeeds whenever the invoking user owns any process, causing `dispatch_thr_f` to select dead slot `-1` ahead of healthy CAS slots (livelock) and exposing `receiver_thr_f` (`broker.c:1046`) to `kill(-1, SIGUSR1)`.
- **Coordinator Reproduction (Level 5)**:
  - Scratch environment `/tmp/repro-conc01-8094c` with `chmod 000 $S/bin/cub_cas`, `MIN_NUM_APPL_SERVER = 2`:
  - `cubrid_broker start` exited `0` (printing `cub_cas: Permission denied`), and `broker_monitor` printed:
    ```
    ID   PID   QPS  LQS  PSIZE STATUS
     1    -1     0    0     -1 IDLE
     2    -1     0    0     -1 IDLE
    ```
- **Suggested Fix**: Guard `shm_appl->as_info[i].pid > 0` in `find_idle_cas()` (`broker.c:2808`) and `pid > 0` in `receiver_thr_f()` (`broker.c:1001`), and normalize `pid < 0` to `0` in `as_activate()` (`broker_admin_pub.c:3575`).

---

### `[P2]` `CONC-02`: `background_process_wait()` writes diagnostics to stdout/stderr without `SIGPIPE` protection, killing `cubrid_broker` mid-startup

- **Locations**: `src/base/background_process.cpp:487,505` (`background_process_wait`), called via `broker_process_group::wait()` (`src/broker/broker_process.cpp:201`) in `cubrid_broker` (`src/broker/broker_admin.c`, where `SIGPIPE == SIG_DFL`).
- **Preconditions & Violated Invariant**: Any caller whose stdout/stderr pipe closes early (e.g., `cubrid broker start | head -n 1`) while a child prints early output during startup. Closing stdout must set `output_error` and trigger `group.finish()` rollback rather than killing the launcher mid-activation with leaked brokers/SHM.
- **Root Cause**: PR `#8094` moves child stdout/stderr emission from child processes (which ignore `SIGPIPE`) into the launcher (`background_process_wait`). Commit `731b39e0f9` added `pthread_sigmask` protection only for `SIGXFSZ` inside `console_log::start()`, not for `SIGPIPE` on `write_all(stream + 1, ...)` in `background_process_wait()`.
- **Coordinator Reproduction (Level 5)**:
  - Scratch environment `/tmp/repro-conc02-8094` with `cub_cas` emitting one line (`diag-line-from-cas`) and `cubrid_broker start 2>&1 | head -n 0` (`set -o pipefail`):
  - Exited `141` (`128 + SIGPIPE`), bypassing `group.finish()` rollback and leaving `cub_console` processes and SHM keys `0x00047231` / `0x00047240` behind until stopped manually.
- **Suggested Fix**: Block `SIGPIPE` and `SIGXFSZ` around `console_log::write_all(stream + 1, ...)` in `background_process_wait()` using the same `pthread_sigmask` + `sigtimedwait` pattern already used in `src/base/console_log.hpp:339-360` so `EPIPE`/`EFBIG` sets `process.output_error` and runs rollback cleanly.

---

### `[P2]` `SYS-01` / `CONC-03`: 100 ms non-fair `console_log::lock()` contention drops log data and triggers spurious startup failure/rollback

- **Locations**: `src/base/console_log.hpp:86-104` (`lock`), `181-260` (`retain_tail`, `initialize`), `src/base/background_process.cpp:351-365` (`background_process_start`, `reuse == true`), `src/executables/console_relay.cpp:162-165` (`main`).
- **Preconditions & Violated Invariant**: Multi-process startup sharing `<service>-console.log.lock` (e.g., `cubrid broker start`, `cubrid broker add` under active logging, or preexisting `> 1 MiB` log migration). Transient lock contention must not drop diagnostics or abort/roll back healthy startups.
- **Root Cause**:
  1. `console_log::lock()` polls `flock(LOCK_EX | LOCK_NB)` 100 × 1 ms (100 ms cap) without fairness.
  2. Even when `reuse == true`, `background_process_start()` calls `console_log::start()` -> `initialize()` (`ftruncate` + 4× `lstat`/`open_owned`/`retain_tail`) + `append()`, competing against live `cub_console` relays locking on every 8 KiB chunk.
  3. A single `EWOULDBLOCK` in `background_process_start()` aborts spawning (`m_error = -1`), and a single `EWOULDBLOCK` in `console_relay.cpp:162-165` drops that 8 KiB chunk and permanently latches `status = 1`, forcing `admin_start_cmd` / `admin_on_cmd` rollback.
- **Coordinator Reproduction (Level 5)**:
  - Holding `flock -x $S/log/broker-console.log.lock sleep 0.4` during `cubrid_broker start`: failed with `exit=255`, `cub_broker: Resource temporarily unavailable` / `fork error`.
  - Holding `flock -x $S/log/cas-console.log.lock sleep 0.3` during `cubrid_broker add broker1`: failed with `exit=255`, `cub_cas: Resource temporarily unavailable`.
- **Suggested Fix**: Skip `console_log::initialize()` when `reuse == true` in `background_process_start()`; raise the `console_log::lock()` timeout to multiple seconds (or use jittered polling / fair waiting); avoid poisoning startup acknowledgement on transient log-lock contention.

---

### `[P2]` `CONC-04`: `admin_add_cmd()` lacks SHM/slot rollback on `group.start()` / `group.finish()` failure

- **Locations**: `src/broker/broker_admin_pub.c:688-708` (`admin_add_cmd`), `src/broker/broker_admin_pub.c:844-883` (`admin_restart_cmd`).
- **Preconditions & Violated Invariant**: Calling `cubrid broker add <broker>` (`AUTO_ADD_APPL_SERVER = OFF`, `SHARD = OFF`) when `group->start()` or `group.finish(0)` fails (`cub_console` / `console_log` error). Admin commands returning `-1` must not leave incremented CAS counts or active phantom slots in SHM.
- **Root Cause**: `admin_add_cmd()` increments `appl_server_num` and `num_appl_server` (`688-689`), calls `void as_activate(...)`, sets `service_flag = SERVICE_ON` (`702`), detaches SHM (`704-705`), and only then returns `group.finish(0)` (`708`). Non-CAS `admin_restart_cmd()` similarly detaches SHM and leaves the server active before `group.finish(0)` (`883`).
- **Coordinator Reproduction (Level 5)**:
  - With 1 running CAS (`MIN_NUM_APPL_SERVER = 1`, `MAX_NUM_APPL_SERVER = 2`, `AUTO_ADD_APPL_SERVER = OFF`) and `flock -x cas-console.log.lock sleep 0.3`:
  - `cubrid_broker add broker1` returned `rc=255` (`cub_cas: Resource temporarily unavailable`), yet immediately afterward `broker_monitor -b` reported `AS = 2` (up from `1`) with an active slot.
- **Suggested Fix**: Call `group.finish(0)` while SHM is still attached in `admin_add_cmd()`, and on failure call `as_inactivate()`, decrement `appl_server_num`/`num_appl_server`, and populate `admin_err_msg`.

---

## 2. Material Unverified Risks & Non-Blocking Findings

### Material Unverified Risks (Source-Only — Handoff Required)

1. **`HA-001` (High risk — Level 3 source proof)**: `hb_resource_job_proc_start()` (`src/executables/master_heartbeat.c:3196-3210`) does not increment `proc_arg->retries` or trigger master demotion when synchronous `hb_spawn_process()` returns `-1` (e.g., `cub_server` `execv` failure or `$CUBRID/log/server-console.log*` error). Unlike base (where `fork()` returned `pid > 0` and queued `HB_RJOB_CONFIRM_START`), `cub_master` logs `ERR_CSS_CANNOT_FORK` every 1 s forever and never demotes to standby — the exact twin of the `server_monitor::revive_server` bug fixed in commit `cbab6e4b84`.
2. **`HA-003` (Medium risk — Level 3 source proof)**: `hb_resource_job_proc_start()` (`master_heartbeat.c:3137-3216`) and `hb_start_util_process()` (`6782-6808`, called on `cub_master` main loop) hold `hb_Resource->lock` across the entire synchronous `hb_spawn_process()` (disk I/O + 2× `fork`/`execv` + relay finish), blocking `hb_Cluster->lock` and `css_Master_socket_anchor_lock` waiters (`4909-4912`) during log-disk stalls.
3. **`HA-004` (Medium risk — Level 3 source proof)**: `us_hb_start_local()` (`util_service.c:3522-3554`) spawns one `cub_console` per HA utility process all contending on `server-console.log.lock`; a single 100 ms `flock` timeout latches `status = 1` and causes `process_heartbeat_start()` (`4999-5009`) to run `us_hb_deactivate`, tearing down the entire HA node.

### Minor Non-Blocking Items (`P3`) & Compliance Notes

- **`[P3]` `SYS-02`**: `background_process_start()` (`src/base/background_process.cpp:301-306,425-429`) does not zero `process.pid`/`process.relay_pid` on non-reuse entry; currently harmless in `process_master` due to `SIGCHLD = SIG_IGN`, but violates `background_process.hpp:33` for `SIG_DFL` callers.
- **`[P3]` `SYS-03`**: `background_process_wait()` (`background_process.cpp:443-448`) leaves `output[0..1]` open if `poll()` fails with `errno != EINTR` (`ENOMEM`), spinning `background_process_finish_start()`.
- **`[P3]` `SYS-04`/`CONC-07`**: `proxy_monitor_worker` `shm_init:` (`src/broker/broker.c:3127-3130`) resets `proxy_info_p->cur_client`/`stmt_waiter_count` after synchronous `run_proxy_server()`.
- **`[P3]` `CONC-05`**: `broker_process_group::wait()`/`finish()` sleep unconditionally 10 ms per 8 KiB chunk (`src/broker/broker_process.cpp:193-211,249-262`), capping drain at ~800 KiB/s.
- **`[P3]` `CONC-06`**: `broker_process_group::finish()` `waitpid(WNOHANG)` (`broker_process.cpp:275`) can leave a zombie relay in long-lived `libbrokeradmin.so` callers (`uc_add`/`uc_restart`).
- **Disproven Candidate (`HA-002` long-path crash)**: Tested `/tmp/cbrd27443_long_socket_path_...` (87-char `CUBRID` root) with debug `cub_master`: exited `0` because `css_does_master_exist("localhost", port_id)` uses IPv4 TCP rather than UNIX domain socket; only `-DCUBRID_DEBUG` or TCP socket creation errors inside `tcp.c:525,614` reach `er_set`/`er_log_debug` after `master.c:1526` `er_final()`.
- **Compliance (non-defect)**: Six newly created files (`src/base/background_process.{hpp,cpp}`, `src/base/console_log.hpp`, `src/executables/console_relay.cpp`, `src/broker/broker_process.{hpp,cpp}`) carry `Copyright 2008 Search Solution Corporation` above `Copyright 2016 CUBRID Corporation` (`docs/pull-requests.md` / `src/AGENTS.md` specify `Copyright 2016 CUBRID Corporation` alone for new files; `.github/workflows/check.yml` `license` still passes).

---

## 3. Checks Executed & Provenance

- **`cubrid-static-check`** (`ee53a5045e..519f8dc734`, `build_preset_debug_gcc/compile_commands.json`): `cppcheck=0`, `clang-tidy=0`, `PMD CPD=0`, `lizard complexity flags=10` (exit `1` solely due to complexity flags).
- **GCC release syntax check** (`g++ -fsyntax-only -O2 -DNDEBUG -Wall -Wextra -Werror -std=c++17`): `rc=0` across all 9 target translation units (`SA_MODE` and `SERVER_MODE`).
- **`memory_wrapper.hpp` check**: exact `// XXX: SHOULD BE THE LAST INCLUDE HEADER` + `#include "memory_wrapper.hpp"` verified in `src/base/background_process.cpp` and `src/sp/pl_sr.cpp`.
- **Coordinator runtime probes** against `/home/vimkim/.cub/install/CBRD-27443-pr-8094/debug_gcc`: 4 defects (`CONC-01`, `CONC-02`, `SYS-01`/`CONC-03`, `CONC-04`) reproduced; `HA-002` Trigger 1 disproven; Linux `waitpid`/`SIGCHLD == SIG_IGN` contract verified (`0.101s` `ECHILD`).
- **Greptile**: `@greptileai review this` requested at `2026-12-23T12:16:02Z`; `greptile-apps[bot]` responded at `2026-12-23T12:23:29Z` (`https://github.com/CUBRID/cubrid/pull/8094#issuecomment-7992408348`) on commit `519f8dc7349f33fdb87867e693b6bd03cdc78502` with `0` inline review comments.

## 4. Budget Accounting

- **Budget mode**: Bounded default (no hard spending cap enforced).
- **Agents**: 3 specialist read-only subagents (`Systems` `Gemini Neon (XHigh)`, `Concurrency` `Gemini Neon (XHigh)`, `HA` `Gemini Neon (High)`), `0` retries, plus coordinator adjudication and local runtime probes (`coverage.md`).
- **Usage telemetry**: Unavailable in subagent harness (`unknown`).
