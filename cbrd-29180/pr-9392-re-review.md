# Re-review — CUBRID/cubrid#9392 (CBRD-29180) at `e301e8202f`

- **Pull request:** [#9392](https://github.com/CUBRID/cubrid/pull/9392), author `beyondykk9`
- **Goal:** check the fixes and answers given for the [first review](pr-9392-code-review.md) of `a8c982e877`, and review the new code.
- **Snapshot:** base `ba3f0138a94cc8d75cc92ae07b0870aaef0ae326`, head `e301e8202fd65aa3a85d6c9ed56fa0c1736e25d4`, merge base `aa1a13a1f77d7a3a7b5740cd9060ff0ddcade8f2`
- **Patch SHA-256:** full `82c761c4e6af49177c7541db8e5f7c7236ad2abb6f31b2e19e2a860a88ed02c6`, delta from `a8c982e877` `76f57202735b3a2d6b47a26a946c79024245e5fec7192461b49fdeeeeb1b2830`
- **Changed file:** [`src/storage/file_io.c`](https://github.com/CUBRID/cubrid/blob/e301e8202fd65aa3a85d6c9ed56fa0c1736e25d4/src/storage/file_io.c) (+194/-5)
- **Date:** 2026-12-22 (Asia/Seoul)

## Verdict

- **Verdict:** `no-confirmed-findings` for blocking defects (P0/P1/P2: 0). Two non-blocking P3 items were reproduced.
- **Follow-up review required:** `no`.

`fileio_lock ()` now returns `FILEIO_LOCKF` only after its own `fcntl` call succeeds. The double mount and the mount without a lock from the first review no longer reproduce.

## Status of the first review's items

| ID | First review | Author's response | Re-review result |
|---|---|---|---|
| F-01 | P1, `ESRCH` fallthrough mounts without the lock | Fixed: retry within the shared 60 s cap, then fail | **Resolved.** Reproduction and control flow both checked |
| F-02 | P2, holder ends between `kill (pid, 0)` and `/proc` | Fixed: `ENOENT`/`ESRCH` or no `State:` line returns true | **Resolved.** The function returned `true` and the mount succeeded |
| F-03 | P2, empty lockby file read during `fopen "w"` | Partly fixed: read again for up to 3 s, no `rename ()` | **Resolved for this PR.** The waiter now reports the real holder. The reason for not changing the lockby protocol here is accepted |
| F-04 | P3, `SigPnd` and `strtoull` overflow | Fixed, except the `tgkill` window inside `exit_mm ()` | **Resolved.** The remaining window fails at once, as on base |
| U-01 | HA start confirmation budget of 60 s | Not changed, with reasons | **Accepted**, see below |
| U-02 | `applylogdb` lock path has no wait | Out of scope | **Accepted.** The path is unchanged from base |
| U-03 | `EINTR`, `dowait` total, empty `cuserid ()` | Not changed, `pid <= 0` now rejected | **Accepted.** The waits are bounded. F-05 below is a separate effect on `dowait` |

## Why the lock invariant holds

The `while` loop tries the lock with a non-blocking `F_SETLK`. It ends when that call succeeds or when `retry` is false. `retry` becomes false only after a failed attempt. Every path from there sets `retry = true` and tries the lock again, or returns `FILEIO_NOT_LOCKF`:

| After a failed lock attempt | Next step |
|---|---|
| `EINTR` | Try again |
| Lockby file missing | Sleep 3 s, try once more, then `FILEIO_NOT_LOCKF` |
| Lockby file empty or partial | Try again for up to 3 s, then handled as an unknown holder |
| Holder exiting | Try again for up to 60 s |
| Holder alive | `FILEIO_NOT_LOCKF`, or the existing `dowait` loop |
| Holder gone (`ESRCH`) | Try again for up to 60 s, then `FILEIO_NOT_LOCKF` |

No caller was found that depended on the removed fallthrough. `fileio_mount ()` opens the volume `O_RDWR`, so the write lock does not fail with `EBADF`.

## Non-blocking findings

### [F-05] P3 — `num_loops` is not reset on the new retry paths, so a `dowait` mount can fail early

- **Location:** the three new `goto again` paths in `fileio_lock ()`, against the `num_loops <= 3` check for a missing lockby file.
- **Condition:** `dowait == true` (for example `databases.txt`). The lockby file is missing, then empty, then missing again while other processes hold the lock.
- **Cause:** on base an empty lockby file led into the `dowait` loop, which reset `num_loops` to 0. The new path tries again and keeps `num_loops` at 3, so the next missing file ends the wait.
- **Reproduction:** a process held `databases.txt` for 9 s. The lockby file was created empty after 1 s and removed after 4.5 s. `cubrid createdb` ran at the same time.

  | Build | Result |
  |---|---|
  | base `file_io.c` | success after 11.4 s |
  | head | `ER_IO_MOUNT_LOCKED` (`user ??? on process 0`) after 7.6 s |

- **Impact:** low. The timing was set by hand. In ordinary contention (12 concurrent `createdb` on one `databases.txt`, 144 runs per build) base failed 4 times and head 0 times. A separate earlier head run failed 1 of 12 with the same message. That failure mode also exists on base.
- **Fix direction:** set `num_loops = 0` before `goto again` on the new paths when `dowait` is true.

### [F-06] P3 — without a visible `/proc`, a live holder is treated as exiting

- **Location:** `fileio_is_exiting_process ()`, the `fopen () == NULL` branch.
- **Condition:** `/proc` is not mounted, as in a minimal chroot. `kill (pid, 0)` finds the live holder, `fopen` fails with `ENOENT`, and the function returns true.
- **Reproduction:** `csql -S` ran in a mount namespace with an empty `/proc` while a live process held `_lgat`. Base rejected after 0.07 s. Head rejected after 60.3 s.
- **Impact:** low. The rejection is late, but there is no double mount.
- **Fix direction:** on `ENOENT`, return true only if a second `kill (pid, 0)` now fails with `ESRCH`.

## Checks run

Build: `debug_gcc` of the head, `stored_procedure=no`, Linux 5.14.0-570.30.1.el9_6.x86_64. The base comparison used the head's `libcubridsa.so` relinked with only `file_io.c` from the merge base. "Holder" is a small test program that keeps the `fcntl` lock.

| Check | Result |
|---|---|
| F-01, waiter A paused in GDB with the lock and before the lockby write, B started | B rejected with A's pid after 2.0 s, once A went on |
| F-01, same with A paused for 65 s | B rejected after 60.1 s. The message names the dead pid from the old lockby file |
| F-01, holder ends after A read the lockby file | A mounted, and `/proc/locks` showed A's write lock |
| F-02, holder ends at the entry of `fileio_is_exiting_process ()` | Returned `true`, mount succeeded |
| F-03, A paused with a 0-byte lockby file, B started | B rejected with A's pid after 1.0 s |
| Lockby file empty for the whole wait, live holder | Rejected after 3.0 s with `user ???` |
| Exiting (zombie) holder for 1.5 s | Mounted after 1.9 s |
| Live holder | Rejected after 0.035 s |
| `fileio_is_sigkill_in_mask ()` called in GDB with 6 masks (64-bit, 128-bit, short, all bits but SIGKILL) | All correct |
| Load: exiting holder and 16 concurrent `csql -S`, 42 rounds | Exactly one mount in every round, no overlap |
| `cub_server` and `cub_master` killed with `kill -9` under load, then `cubrid server start`, 5 rounds | 5 of 5 started in about 1 s. The killed server was a zombie that still held the lock each time. `checkdb` passed |
| `cubrid-static-check a8c982e877 e301e8202f` | No new cppcheck, clang-tidy or clone results. `fileio_is_exiting_process` complexity rose from 10 to 15 |
| GNU `indent` 2.2.11 | No difference |

## HA (U-01)

The server registers with `cub_master` only after the mount, so the wait uses part of the start confirmation time (20 checks of 3 s). By source reading, a holder that lingers for the whole time leads to demotion on base too, after repeated failed starts. Head may reach it somewhat sooner (about 63 s against up to about 84 s). For the usual exit of under a second, head avoids a failed start and a restart cycle. This was not run in an HA cluster.

## Coverage and limits

| Scope | Reviewer | Evidence |
|---|---|---|
| Lock invariant and the three wait budgets | Coordinator and an independent reviewer (`opus`), same question | Source, GDB, load runs. Both reached the same result |
| `/proc` parsing and signal masks | Both | Source, GDB calls |
| Callers, `databases.txt`, TDE keys, `copylogdb`, restore | Both | Source, `createdb` contention runs |
| HA start confirmation | Independent reviewer, coordinator read the code | Source only |
| Other Unix, Windows, `CUBRID_DEBUG` | Independent reviewer | Source only, not compiled |

- Not run: HA cluster, release build, SQL/medium/shell suites, and the TC of [cubrid-testcases-private-ex#6031](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/6031). That TC PR needs its own re-review.
- At review time the PR's GitHub checks were lint and TC-branch checks, all passing. No regression suite result was listed for this head.
- Budget: bounded, no hard cap enforced. One reviewer agent, about 137k tokens. Coordinator usage was not measured.
- Dropped candidate: under an account with no passwd entry the lockby file has an empty user name and cannot be parsed. This exists on base. The PR only adds a 3 s delay before the rejection.
