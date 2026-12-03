# TC review: CUBRID/cubrid-testcases-private-ex#5366 at `604cd9609a25` — MULTI_CONN sub-clients closed together after a server kill (CBRD-28576)

- **Goal:** check that the TC for engine PR [CUBRID/cubrid#8897](https://github.com/CUBRID/cubrid/pull/8897) follows the shell rulebook, takes the bug path, and fails without the fix but passes with it.
- **Result:** no defects. On a real debug build of the PR head, the TC fails 2 of 2 runs with the base client library (rc 134 `double free or corruption (fasttop)` in round 1, rc 139 segfault in round 2) and passes 2 of 2 runs with the fixed library (10 rounds each).
- **Verdict:** `no-confirmed-findings`. **Follow-up review required:** no.
- **Date:** 2026-12-03 (Asia/Seoul). Engine review: [../code-review-pr8897-9e4c34d/report.md](../code-review-pr8897-9e4c34d/report.md).

## Snapshot

| Item | Value |
| --- | --- |
| PR | [CUBRID/cubrid-testcases-private-ex#5366](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/5366), `develop` ← `tc/pr-8897` (bot-opened; commits by joonmin83) |
| Head | `604cd9609a25a39b67e1d5eb831a088fa910d2ad` |
| Merge base with `origin/develop` | `0c6a7c045466055d4fd4e0bc3c2024b95f32fd41` |
| Files | `shell/_06_issues/_26_2h/cbrd_28576/cases/cbrd_28576.sh` (new, 132 lines, sha1 `dab9480d…`), `cbrd_28576.c` (new, 98 lines, sha1 `3bd8187d…`) |
| Rulebook | `AGENTS.md`, `shell/AGENTS.md`, `shell/rules/writing-rules.md` at `origin/develop` |

## What the TC does

The client is built with `xgcc -lcubridcs_mc`. CTP's `xgcc` expands this to `gcc -g -I$CUBRID/include -L$CUBRID/lib -lcascci -lcubridcs_mc … -lpthread`, so only the MULTI_CONN library is linked and its `__thread` lists are what the test exercises. The client starts 8 threads. Each thread connects with `db_restart_sub`, creates 50 dirty instances of `t`, and waits at a barrier. The script then kills only this install's `cub_server` for this database: it matches the PID by `/proc/<pid>/exe` and the command line, uses `xkill_pid`, and has set `auto_restart_server=no`. After that, all threads call `db_commit_transaction` together. Each commit fails, which triggers the server-down abort with deferred frees. Then each thread calls `db_shutdown_sub`, which drains its lists in `ws_final(true)`. This is exactly the window where the shared lists used to be pushed, popped, and turned off concurrently.

Verdict per round: client exit code 0, 8 `shutdown_sub err=` lines, 1 `DONE`. Up to 10 rounds run, and the TC stops at the first failure. Every setup step (build, table creation, server start, `ready`, 8 dirty threads) has its own NOK message. The CTP `cubrid deletedb` wrapper also turns a client core file into a NOK.

## Rulebook check

`cubrid-tc-rules-check` checks SQL TCs only, so this list was checked by reading the files.

| Rule | Result |
| --- | --- |
| Placement: Correct Error under `_06_issues/_<yy>_<h>h/` for the half-year the TC was written (CBRD-28576 is Correct Error; written 2026-12, so `_26_2h`) | OK |
| `<name>/cases/<name>.sh`; C source committed in `cases/` and built with `xgcc`; binary not committed | OK |
| `#!/bin/bash` on line 1; quoted `:<<'DESCRIPTION'` block on line 2 with Issue, Test, Expected | OK |
| `. $init_path/init.sh` and `init test` before the logic; Linux only | OK |
| `rm -rf $db; mkdir` before `cubrid_createdb … --db-volume-size=20M --log-volume-size=20M` | OK |
| `change_db_parameter "auto_restart_server=no"` before killing the server | OK |
| No fixed `sleep`; `wait_until 120/60/300 eval '…'` with whole-second limits | OK |
| Background PID saved and ended with `wait` or `xkill_pid` on every path; kills only processes the TC started | OK |
| `[ ]` tests use defaults (`${dirty:-0}`, `${shut:-0}`, `${done_line:-0}`) and compare counts with `-eq` | OK |
| Every path reaches `write_ok` or `write_nok` with a reason (round number, rc, counts, client output) | OK |
| Cleanup order: `cubrid server stop` → `cubrid deletedb … < /dev/null` → `rm -f` → `finish`; no `exit` at the end | OK |
| No hard-coded port, hostname, absolute path, or `/tmp` | OK |
| Run time well below the 1200 s TC timeout | OK (head: 62 s per case, including createdb, on a heavily loaded host) |
| PR title `[CBRD-28576] …`, no `Draft: TC changes for PR` | OK |
| Commit messages should start with `Add shell testcase for …` | Not followed (`[CBRD-28576] Add a TC that …`). Informational only: the rulebook forbids rewriting pushed history, and the squash title comes from the PR title, which is compliant. |

## Base and head runs

Contained native testkit (`TESTKIT_NATIVE=shell TESTKIT_CONTAIN=1`, copied `shell_ci.conf`, `scenario_disk=on`, one slot, no retry) on a debug_gcc build of engine head `9e4c34d1cc6e`. The two sides differ only in `libcubridcs_mc.so.11.5`. The base library was relinked from the head build tree with `work_space.c` taken from `09a34bf50` (the other changed file only changes a comment). `readelf` shows `ws_Defer_free` as `OBJECT` in the base library and `TLS` in the head library.

| Attempt | Client library (sha256) | Result | Detail |
| --- | --- | --- | --- |
| base | `327453df…` (base) | NOK (verify: failure entry) | round 1: rc=134 `double free or corruption (fasttop)`, `shutdown_sub=0`, `DONE=0`; 16 s |
| base2 | `327453df…` (base) | NOK | round 2: rc=139, `shutdown_sub=0`, `DONE=0` |
| head | `835f7f19…` (head) | OK, `testkit-focused.py verify` PASS (total=1 success=1) | 10 rounds; 62 s |
| head2 | `835f7f19…` (head) | OK, verify PASS | 10 rounds |

The pre-fix race does not fire in every round. Base failed in round 1 in one run and in round 2 in the other, so 10 rounds leave a wide margin. The author reports base NOK 5 of 5 (debug) and an optdebug NOK in round 5. Not run here: a release build (the author reports OK) and the VM-daily environment (normal user, shared host). The TC uses no root-only behavior and no fixed port.

## Notes for the author (non-blocking)

- None that need a change.
