# CBRD-28820 PR #9275 review round 2: coverage

Snapshot: engine `8eadfd059f0d94a074ff3c5fcae9440c639ed7bd` (merge base `5c72a93aeeed1fe71a15cfe12c815349552c0ae7`, base `68caeec73150ee3ad6e2d567cc999a3600333ff6`); shell TC `a7cc80b6c85b1d858cc5788b24113a1eac8a9d8f` (same file as `e62a2e8d9aa2cf1a23f19d6b1f956b0a5fbd2d97`); SQL TC `8fbbc4bd63681febc12d66dd32755f1cc0953edb` (no change). Report: [code-review-r2.md](code-review-r2.md).

## Changed paths

| Path | Owner | Invariant | Evidence | Result | Remaining |
| --- | --- | --- | --- | --- | --- |
| `src/base/fault_injection.c`, `.h` | Coordinator (systems) | New code 800002 unique; handler sets an error and returns it; absent from release builds | Source search; release build without warnings; static check 0 new | Clear | — |
| `src/query/vacuum_oos.cpp`, `.hpp` | Coordinator (systems, recovery) | Hook and `FI_TEST` only under unit-test or debug builds; injected error takes the existing abort path with the forward page fixed | Source (`vacuum.c` 2737-2753); mutation replay; 20/20 runs | Clear | — |
| `unit_tests/oos/CMakeLists.txt` | Coordinator | Test registered with 800002 and one vacuum worker; skips in release | `CTestTestfile.cmake` line 137-138; ctest runs | Clear | — |
| `unit_tests/oos/test_oos_real_vacuum_server.cpp` | Coordinator (concurrency) | The test fails when the forward page is released before the intent and passes otherwise; lock order of the `resume_status` read; head-chunk wait | 20/20 pass; 5/5 fail on reverted build; 14/14 group; `page_buffer.c` 8106-8127 | Clear; E-2r stays P3 | — |
| `shell/_40_guava/cbrd_28820/cases/cbrd_28820.sh` (TC PR #5884) | TC reviewer (Sonnet) + coordinator runs | Rulebook (`shell/AGENTS.md`, `shell/rules/*.md`); label truth; bug path in both modes | Rulebook review; checker PASS (1 commit-subject warning); debug and release 17/17 OK | Clear; C-1, C-2, D-2 P3 | — |
| SQL TC PR #5132 | Coordinator | No change | Checker: 0 files | Not applicable | — |

## Roles

| Role | Status | Reason |
| --- | --- | --- |
| Systems | Coordinator | Small engine hunk |
| Concurrency | Coordinator | Test-thread and vacuum-worker interleaving; lock order of the new read |
| Storage and performance | Not applicable | No storage or I/O path changes outside test hooks |
| Recovery | Coordinator | Abort path of the vacuum sysop; mutation replay. Crash restart not in scope of the ticket |
| HA | Not applicable | No log record, replication item, or reader changes |
| Testcase | TC reviewer (Sonnet) | Shell rulebook judgment |

## Checks run

| Check | Revision | Result | Evidence (local run directory) |
| --- | --- | --- | --- |
| `just build-and-install` (debug_gcc_unit) | engine head | exit 0 | `evidence/build-debug-unit.log` |
| ctest `test_oos_real_vacuum_intent_fail` x20 | engine head | 20/20 passed | `evidence/ctest-intent-fail-x20.log` |
| ctest `^test_oos_real_vacuum` | engine head | 16/16 passed (14 tests + fixtures) | `evidence/ctest-real-vacuum-all.log` |
| Mutation: forward page released before the intent | engine head + `evidence/mutation-revert-27858.patch` | 5/5 failed at line 3164 | `evidence/ctest-intent-fail-mutation.log` |
| `just configure-build-and-install` (release_gcc) | engine head | exit 0, no warnings in changed files | `evidence/build-release.log` |
| `cubrid-static-check` | `5c72a93aee..8eadfd059f` | 0 new findings | `evidence/static-check.md` |
| `cubrid-tc-rules-check` (both TC repos) | TC heads | PASS, 1 warning | `evidence/tc-rules-check.txt` |
| Shell TC, native testkit, debug | attempt 2 | 17/17 OK; verify 1/1 | `evidence/shell-verify-debug.txt`, `~/tk/r9275a2-2` |
| Shell TC, native testkit, release | attempt 4 | 17/17 OK; verify 1/1 | `evidence/shell-verify-release.txt`, `~/tk/r9275a2-4` |
| Shell TC attempts 1 and 3 | — | Setup failures (missing `/usr/sbin` in PATH; workenv preset mismatch); not runs of the TC | `~/tk/r9275a2-1`, `~/tk/r9275a2-3` (attempt 3 preflight printed `FAIL: CUBRID_DATABASES is not set by the selected CUBRID worktree environment`) |

## Not covered

- TLA+ vacuum slot-undo model: not run (round 1 found its script out of sync with the base too).
- Crash during the vacuum sysop abort: outside the ticket.
- PR CI `/run all` at this head: outside this review.
