# Review coverage: CUBRID/cubrid#9197 and private-ex#5771 (CBRD-28806)

Companion to [pr-9197-review.md](pr-9197-review.md).

- Engine: base and merge base `17ad4ea5c2f56165798409fb7e07d2898998f5e8`, head `3e18819d647bd0b72c22318e2cffda4bad0edce0`, patch SHA-256 `c3f0a0545f55740133ed1d91d8c0a75a20be808ffdb19f0c4b4893598286e332`.
- Testcase: base and merge base `b5bed3421253bc6d47669b85708980ae5d357bf9`, head `19814176c6e7c4757573033c6269247e2011f605`, patch SHA-256 `f81bd670dbae66b576d59f75d388ff49adabce8f2013c439b23c7b543a0ad2e0`.

## Coverage

Level 3 is a complete argument from the source. Level 4 is an executed test. Level 5 is a reproduction in a running server.

| Path or invariant | Reviewer | Second check | Level | Result | Remaining action |
|---|---|---|---|---|---|
| `log_manager.c`: flag, init, wakeup, execute | Engine (Opus) | Coordinator (runs) | 5 | Pass; `E-1` (`P3`) | None required |
| Shared question: can a needed or requested checkpoint be lost? | Engine (Opus) | Testcase (Sonnet), independent | 5 | Only in the `E-1` window | None required |
| Interval and log size triggers | Engine (Opus) | Coordinator (runs) | 5 | Pass | None |
| Crash recovery, then a second crash | Engine (Opus) | Coordinator (runs) | 5 | Pass | None |
| Failed retry of the restart checkpoint | Engine (Opus) | Coordinator (state set with gdb) | 3; 5 for the state only | Pass | None |
| Shutdown before the first run | Engine (Opus) | Coordinator (runs) | 5 | Pass | None |
| Log manager restarted in one process | Engine (Opus) | - | 3 | Pass | None |
| HA maintenance during the boot | Engine (Opus) | Coordinator (source) | 3 | Pass | None |
| Standalone build | Engine (Opus) | Coordinator (debug build) | 4 | Not affected; the flag is server only | None |
| Storage and performance | - | - | - | Not applicable: no I/O or page code changes | None |
| `cbrd_28806.sh` | Testcase (Sonnet) | Coordinator (4 runs) | 4 | Pass; `T-1` (`P3`) and smaller notes | Author's choice |
| `ckpt_hold.c` | Testcase (Sonnet) | Coordinator (used in all held runs) | 4 | Pass | None |

## Commands

Debug builds (`debug_gcc`) on one host that other work was using at the same time. Each run used its own install copy, database and port.

| Check | Exit | Result |
|---|---|---|
| Build and install: head, base, instrumented head | 0 | All built |
| `cubrid-static-check 17ad4ea5c2f5... 3e18819d647b...` | 0 | 0 cppcheck, 0 clang-tidy, 0 clones, 0 complexity flags |
| Held-first-run probe, 9 cases, base | 0 | See the table in the review |
| Held-first-run probe, the same 9 cases plus the 1-minute interval in the usual order, head | 0 | See the table in the review |
| `cbrd_28806` with native `cubrid-testkit`, contained: head | 0 | 1/1 OK, 4 verdicts OK |
| The same: base | 1 | Case 1 NOK with 1 checkpoint, as expected |
| The same: no clear in the wakeup | 1 | Case 2 NOK |
| The same: no clear in the boot branch | 0 | 4 verdicts OK (`T-1`) |
| 1-minute interval, no clear in the boot branch | 0 | First checkpoint 120 s after the start command (head: 62 s) |
| Request held in the `E-1` window, instrumented head | 0 | 0 checkpoints after 5 s; 1 after a second request |

The instrumented build is the head's `log_manager.c` with an environment switch for each change. With no switch set it behaved like the head in the first-run and request cases.

## Discarded runs

None of these counts as evidence.

- First testkit run: it stopped at setup because the work environment was not initialized.
- First log-size runs: the inserted rows compressed, so the log never reached the limit. The repeat used incompressible rows and checked the log page numbers.
- First "due" run: gdb used a wrong field name and changed nothing.
- First `E-1` runs: the preload shim could not intercept the call, so the instrumented build replaced it.

## Candidates

| Source | Candidate | Disposition |
|---|---|---|
| Engine, Testcase | Request lost after the first run's test | Accepted as `E-1`, reproduced |
| Testcase | The flag clear in the boot branch is not covered | Accepted as `T-1`, reproduced; lowered from medium to `P3` because the head is correct |
| Testcase | No abort path, parameters not checked, wrong precedents named | Kept as smaller notes |
| Testcase | Empty commit message body; no release result for the head in the PR table | Dropped: no effect on the TC |
| Engine | Boot comment omits the mode that skips recovery | Dropped: behavior equals the base when the first run comes during the boot |
| Engine | Stop request can miss the daemon before it waits | Old risk outside this PR; not run |
