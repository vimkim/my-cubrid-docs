# Code Review Report — CUBRID PR #8094 (`[CBRD-27443]`, `a24e55183f`)

- **Review Goal**: Final re-verification gate (`cubrid-static-check` + `cubrid-code-review` + runtime/testkit checks + CI evidence) for PR [`CUBRID/cubrid#8094`](https://github.com/CUBRID/cubrid/pull/8094) prior to Ready-for-review transition.
- **Snapshot Reviewed**:
  - `base` / `merge_base`: `ee53a5045e4403395d4519684768dab6fc8c9447`
  - Prior reviewed snapshot: `519f8dc7349f33fdb87867e693b6bd03cdc78502` ([earlier report](https://github.com/vimkim/my-cubrid-docs/blob/main/cbrd-27443/code-review-pr-8094.md))
  - `head`: `a24e55183fd3d0c21ec58c926cde028374cd376b`
  - Date: 2026-12-24 (Asia/Seoul)
- **Verdict**: **`no-confirmed-findings`** (`blocking_count: 0`, `P0: 0`, `P1: 0`, `P2: 0`)
- **Follow-up review required**: **`no`** (all 4 blocking broker/console defects and the high-risk `HA-001` failover gap from `519f8dc734` are fixed, verified at runtime, and signed off by specialist reviewers; CI build failure `clock_gettime` in `cub_console` is fixed at `a24e55183f`).

---

## 1. Resolution of Previously Flagged Defects & Risks

| ID | Fix Commit | Resolution Summary & Source Evidence | Verification | Signoff |
| --- | --- | --- | --- | --- |
| `CONC-01` (`P1`) | `6289398298` | Normalized failed `group->start()` PID `< 0` to `0` in `as_activate` (`src/broker/broker_admin_pub.c:3605-3612`) and `admin_restart_cmd` (`:861-866`); guarded `kill(pid, 0)` / `kill(pid, SIGUSR1)` with `pid > 0` in `find_idle_cas` (`src/broker/broker.c:2808`) and `receiver_thr_f` (`:1001`). | `chmod 000 cub_cas` repro shows `PID = 0` (not `-1`) in `broker_monitor` and subsequent healthy slot activation (`add BROKER1`). | `PASS` (Concurrency Verifier) |
| `CONC-02` (`P2`) | `6289398298` | Added thread-scoped `SIGPIPE`/`SIGXFSZ` block + `sigtimedwait` drain in `console_log::write_stream` (`src/base/console_log.hpp:150-185`) and `broker_process_perror` (`src/broker/broker_process.hpp:64`, `src/broker/broker_process.cpp:270,297-311`); applied in `background_process_wait` (`src/base/background_process.cpp:487,505`) and all 4 POSIX `group.start() < 0` parent sites in `src/broker/broker_admin_pub.c`. | Closed-pipe `cubrid_broker start 2>err \| head -n 0` (`rc=255`, stderr `broker console: Broken pipe`) and `2>&1 \| head -n 0` both leave 0 leaked processes and `SHM_DELTA=0`. | `PASS` (Systems Verifier) |
| `SYS-01` / `CONC-03` (`P2`) | `6289398298` | Replaced 100 ms poll with `CLOCK_MONOTONIC` 5000 ms bounded backoff (`1 ms -> 10 ms`) in `console_log::lock` (`src/base/console_log.hpp:86-122`); skipped redundant 4-file `initialize()` when `reuse == true` via `!reuse` in `background_process_start` (`src/base/background_process.cpp:351`, `console_log.hpp:388,405`). | Transient `flock` contention (`0.4s` on `start`, `0.3s` on `add`) succeeds (`rc=0`); 7 s lock contention still bounds and rolls back in `5s`. Focused shell `cbrd_27443/logging.sh` & `broker.sh` `1/1` PASS. | `PASS` (Systems Verifier) |
| `CONC-04` (`P2`) | `6289398298` | Called `group.finish(0)` before SHM detach in `admin_add_cmd` (`src/broker/broker_admin_pub.c:705-723`), clearing `service_flag = SERVICE_OFF` **before** `as_inactivate` (eliminating `cas_monitor_worker` respawn race), resetting counts and `admin_err_msg`; added `group.finish(0)` + `mutex_locked` (`SHM_MUTEX_ADMIN`) cleanup on all post-lock `restart_error` paths in `admin_restart_cmd` (`:812-926`). | `chmod 000 cas-console.log.lock` during `cubrid_broker add BROKER1` cleanly returns `rc=255`, rolls back `AS=1`, and succeeds (`AS=2`) after permission restore. | `PASS` (Concurrency + Systems Verifiers) |
| `HA-001` (High risk) | `49ab681296` | Extracted `hb_resource_handle_start_retry_exceeded` (`src/executables/master_heartbeat.c:3126-3172`) and invoked it from both `hb_resource_job_proc_start` (`:3257-3279`) and `hb_resource_job_confirm_start` (`:3669-3676`) so synchronous `hb_spawn_process() < 0` counts toward `max_retries` and demotes non-isolated `MASTER -> SLAVE`. | Single-node HA fault injection (`ha_max_process_start_confirm=2`, `server-console.log` replaced by directory) logs `exceed max retry count` on every 3rd failed spawn (`count_exceed=3` vs `0` before) and auto-recovers to `active` upon restore; focused shell `cbrd_27443/ha.sh` `1/1` PASS. Multi-node non-isolated demotion path verified by source inspection. | `PASS` (HA Verifier) |
| CI link fix | `a24e55183f` | Linked `cub_console` with `rt` under `if(UNIX AND NOT APPLE)` (`util/CMakeLists.txt:123-125`) for `clock_gettime` in `console_log::lock()` on older glibc CI images. | Local `debug_gcc` build & install succeeded (`build.ninja` confirms `-lrt`); GitHub Actions run [`51368783579`](https://github.com/CUBRID/cubrid/actions/runs/51368783579) `build (debug)` and `build (release)` both `SUCCESS`. | `PASS` |

---

## 2. Non-Blocking Observations (Carried Forward, Informative Only)

- **Multi-node `HA-001` demotion path**: Single-node HA runtime testing directly covered `hb_Cluster->is_isolated == true`; the `is_isolated == false` `MASTER -> SLAVE` + `HB_RJOB_DEMOTE_START_SHUTDOWN` transition in `hb_resource_handle_start_retry_exceeded` (`src/executables/master_heartbeat.c:3136-3158`) shares exact logic with `hb_resource_job_confirm_start` and was verified by source inspection.
- **Residual low-severity notes**:
  - `HA-003`: `hb_resource_job_proc_start` / `hb_start_util_process` hold `hb_Resource->lock` across `hb_spawn_process()` (only impactful under severe log-filesystem stalls).
  - Preexisting `P3` items unchanged from `519f8dc734` (`SYS-02` `process.pid` reset under non-`SIG_IGN`, `SYS-03` `poll()` error loop on non-`EINTR`, `SYS-04`/`CONC-07` `proxy_monitor_worker` stat reset, `CONC-05` 10 ms poll cadence in `broker_process_group`, `CONC-06` `WNOHANG` reap in `libbrokeradmin.so`, `HA-004` single-node HA utility startup contention mitigated by 5 s `lock()` backoff, `util_service.c` non-SHM-rollback `fprintf(stderr)` sites, and legacy `Copyright 2008` header lines with passing `license` check).

---

## 3. Checks & CI Evidence (`ee53a5045e..a24e55183f`)

- **Static Analysis (`cubrid-static-check`)**: `cppcheck = 0`, `clang-tidy = 0`, `PMD CPD = 0`, `lizard` flagged functions = 10 (`hb_resource_job_confirm_start` CCN reduced `20 -> 15`).
- **Compiler Warning Check (`-O2 -DNDEBUG -Wall -Wextra -fsyntax-only`)**: `rc = 0` with `0` warnings across all modified `.c`/`.cpp` translation units (`background_process.cpp`, `broker_process.cpp`, `broker.c`, `broker_admin_pub.c`, `master_heartbeat.c`).
- **GitHub Actions CI (Run [`51368783579`](https://github.com/CUBRID/cubrid/actions/runs/51368783579) on `a24e55183f`)**:
  - `github-checks` (`code-style`, `cppcheck`, `license`, `pr-style`, `memory-monitor-check`) & `TC Merge Gate` (`Check TC PRs`): all **`SUCCESS`**.
  - `gha-ci`: `build (debug)`, `build (release)`, `test_medium`, `test_sql`, `test_sql_by_cci`: all **`SUCCESS`**.
  - `test_shell`: 4,001 / 4,002 executed passed (30 skipped); sole failure `shell/_32_features_930/issue_12506_show_heap_header/_06_partition_extend/cases/_06_partition_extend.sh` (`Avg_rec_len: 23 vs 24`) is confirmed `flaky` (`CUBRIDQA-1821`, unrelated to PR `#8094`).
