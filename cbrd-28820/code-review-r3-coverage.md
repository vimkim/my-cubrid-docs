# CBRD-28820 PR #9275 review round 3: coverage

Snapshot: engine `bbc320accdddf805af7932fe3006f99b17ef228f` (merge base `5c72a93aeeed1fe71a15cfe12c815349552c0ae7`, base `a121b471cc39812e3fa97768223e949a0306d9d5`); shell TC `c62093b34b1bd86fe7c1facfbe158c089a9d7c03`; SQL TC `8fbbc4bd63681febc12d66dd32755f1cc0953edb` (no change). Report: [code-review-r3.md](code-review-r3.md). Earlier coverage: [round 1](code-review-coverage.md), [round 2](code-review-r2-coverage.md).

## Changed paths

| Path | Changed this round | Owner | Invariant | Evidence | Result |
| --- | --- | --- | --- | --- | --- |
| `src/base/fault_injection.c`, `.h`, `src/query/vacuum_oos.cpp`, `.hpp`, `unit_tests/oos/CMakeLists.txt` | No | Coordinator | As in round 2 | Builds (debug, release); round-2 evidence | Clear |
| `unit_tests/oos/test_oos_real_vacuum_server.cpp` | Yes (+6/-2) | Coordinator | Detects the early forward-page release; no false failure on a stall | 20/20; 16/16 group; stall probe 5/5 pass; revert 5/5 fail at 3165 | Clear |
| `shell/_40_guava/cbrd_28820/cases/cbrd_28820.sh` | Yes (+5/-2) | Coordinator | Shell rulebook; verdict 9 truth | Rulebook read; checker PASS; debug and release 17/17 OK | Clear |
| SQL TC PR #5132 | No | Coordinator | — | Checker: 0 files | Not applicable |

## Roles

Systems, concurrency, recovery and testcase: coordinator. Storage/performance and HA: not applicable, since no product code changed in this round (round 2 covered the product hunk).

## Checks run

| Check | Result |
| --- | --- |
| `just build-and-install` debug_gcc_unit at `bbc320accd` | exit 0 |
| ctest `test_oos_real_vacuum_intent_fail` x20 | 20/20 passed |
| ctest `^test_oos_real_vacuum` | 16/16 passed |
| Stall probe (+1.5 s after the forward page fix), disposable worktree | 5/5 passed, home check skipped with the message each run |
| CBRD-27858 revert, disposable worktree | 5/5 failed at line 3165 (`hold_ended`) |
| `just build-and-install` release_gcc at `bbc320accd` | exit 0 |
| `cubrid-tc-rules-check` both TC repos | PASS, 0 errors, 1 warning on the older commit `e62a2e8d9a` |
| Shell TC native testkit, debug (`~/tk/r9275a3-1`) | 17/17 OK, verify 1/1 |
| Shell TC native testkit, release (`~/tk/r9275a3-2`) | 17/17 OK, verify 1/1 |

## Not covered

TLA+ slot-undo model; crash during the vacuum sysop abort; PR CI at this head.
