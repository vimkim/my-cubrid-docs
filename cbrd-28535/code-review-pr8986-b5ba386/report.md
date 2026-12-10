# Code review: CUBRID/cubrid#8986 at `b5ba386`

[CUBRID/cubrid#8986](https://github.com/CUBRID/cubrid/pull/8986) — "[CBRD-28535] Show the reason and free the message when the next backup volume cannot be created" (author `hornetmj`). Reviewed 2026-12-10 (KST) with `cubrid-code-review`. The linked testcase PR has its own report: [../code-review-tc5496-a1f99e0/report.md](../code-review-tc5496-a1f99e0/report.md).

**Result: no confirmed findings.** I found no defect introduced or exposed by the change. The fix is correct. Before the fix, a successful `asprintf` was neither shown nor freed. A failed `asprintf` showed and freed a dangling pointer. After the fix, the reason is shown and freed exactly once per failed attempt, and the pointer is never read when `asprintf` fails. The new shell testcase passes on a debug build of the head.

## Verdict and follow-up

| Item | Value |
|---|---|
| Verdict | `no-confirmed-findings` |
| Confirmed findings | 0 (P0 0 / P1 0 / P2 0 / P3 0) |
| Non-blocking notes | 2 (N1, N2 below) |
| Follow-up review required | **no**. All applicable coverage is complete. No material unverified risk remains. |
| Formal GitHub review | `APPROVE` |

## Snapshot

| Item | Value |
|---|---|
| Repository | `CUBRID/cubrid`, PR #8986, `develop` ← `CBRD-28535-backup-volume-msg` |
| Base | `7ccb5bc867707a637f8bd82ea8dbf30522b3466f` |
| Head | `b5ba38616363d7141829ad31f313c2ca3ad461a1` |
| Merge base | `7ccb5bc867707a637f8bd82ea8dbf30522b3466f` (same as base) |
| Comparison | `git diff 7ccb5bc867707a637f8bd82ea8dbf30522b3466f b5ba38616363d7141829ad31f313c2ca3ad461a1` |
| Patch | sha256 `2644a793c3aa1e7204fdb13e6ef24db61a353bd38c2070b74520a37afe14af59` |
| Changed paths | `src/storage/file_io_backup.c` (+3/−4). No renames, deletions, submodules or binaries. |

I rechecked the live base and head SHAs before publishing. They had not moved.

## What changed

In [`fileio_get_next_backup_volume`](https://github.com/CUBRID/cubrid/blob/b5ba38616363d7141829ad31f313c2ca3ad461a1/src/storage/file_io_backup.c#L4725-L4855):

1. [L4765](https://github.com/CUBRID/cubrid/blob/b5ba38616363d7141829ad31f313c2ca3ad461a1/src/storage/file_io_backup.c#L4762-L4766): after the BACKUP_LABEL_INFO message is displayed, `free` becomes `free_and_init`, so `message_area_p` is `NULL` again.
2. [L4833](https://github.com/CUBRID/cubrid/blob/b5ba38616363d7141829ad31f313c2ca3ad461a1/src/storage/file_io_backup.c#L4829-L4839): after the next volume fails to be created, `asprintf (...) < 0` becomes `>= 0`, and `free` becomes `free_and_init`.

### Base defect (pre-existing, fixed by this PR)

- With `< 0`, a successful `asprintf` skipped the block. The `Unable to mount disk volume ...` reason was never shown, and the buffer leaked on every retry.
- A failed `asprintf` took the block while `message_area_p` still held the BACKUP_LABEL_INFO buffer freed at L4766. Glibc 2.34 leaves `*strp` unchanged on failure, so the code displayed freed memory and freed it a second time.
- The inverted check predates this file. `git log -S` finds it in `file_io.c` at the 2008 R1.0 import (`cba60decb8`). It moved to `file_io_backup.c` in `753d46afbf` (CBRD-27623).

## Safety facts and effects outside the diff

| ID | Fact that makes the change safe | Where | Evidence level |
|---|---|---|---|
| S1 | Glibc `asprintf` returns −1 and leaves `*strp` unchanged on failure (EOVERFLOW and ENOMEM probed on glibc 2.34) | standalone probe | 4 (libc) |
| S2 | `message_area_p` is read and freed only when `asprintf` succeeds. It is `NULL` on every return path: L4759, the `FILEIO_RELOCATION_QUIT` return at L4805, L4851 and L4854. | L4730, L4753–4766, L4800–4806, L4829–4851 | 3 |
| S3 | No printer uses the message as a format string. `asprintf` uses `"%s\n"`. SA prints with `fprintf (stdout, "%s", …)` in `fileio_request_user_response`. The CS client prints with `fprintf (stdout, "%s", display_string)` (`network_cl.c:1517`). A path containing `%n%s` printed literally in a probe. | `file_io_backup.c:4833,5301`; `network_cl.c:1517` | 3 + 4 |
| S4 | The CS exchange stays balanced. For `FILEIO_PROMPT_DISPLAY_ONLY` the client always replies (`response_needed = true; pr_status = NO_ERROR`, `network_cl.c:1620-1621,1643-1648`). This is the same exchange as the existing BACKUP_LABEL_INFO prompt, on the same request thread. The server copies the prompt into its own send buffer, so the later `free_and_init` cannot affect an in-flight send. | `network_cl.c`, `network_interface_sr.cpp` (`xio_send_user_prompt_to_client`) | 3 |
| S5 | If the client disconnects or is interrupted, the loop still ends. The ignored return value of the new display call leads to `fileio_find_restore_volume`. That prompt fails the same way and returns `FILEIO_RELOCATION_QUIT`, so the function sets `ER_LOG_CANNOT_ACCESS_BACKUP` and returns `ER_FAILED`. | L4800–4806, L4621–4626 | 3 |
| S6 | A normal multi-volume backup does not change. The new display runs only when `vdes < 0`. The only failure value from `fileio_create_backup_volume`/`fileio_create` is `NULL_VOLDES` (−1). | L4829, `file_io.h:41` | 3 |
| S7 | Display output grows by one reason line per failed creation attempt, and attempts are bounded by the user's answers. A CS run costs one extra client round-trip per failed attempt, on the failure path only. | L4799–4845 | 3 |
| S8 | `free_and_init` is valid for a `char *` lvalue in C and C++ (the file compiles as CXX in the `cubrid` and `sa` targets). Base already freed `asprintf` buffers through `free`/`cub_free` at L4766, so the allocator interaction is unchanged. | `memory_alloc.h:132-158`, `memory_cwrapper.h` | 2 |

Not applicable:
- **Recovery:** the hunks write no log records, WAL, page or undo/redo data. They format and free a prompt string.
- **HA:** no replication, log stream, protocol format or configuration change. Only the `backupdb` prompt path changes.
- **Concurrency:** merged into the systems seat. `message_area_p` is a local pointer used by one thread. The prompt goes out on the request thread that owns the client connection.

## Non-blocking notes

- **N1 (P3-level suggestion, exposed rather than introduced).** The reason shown now is always `ER_IO_MOUNT_FAIL` plus `strerror(errno)`. [L4832](https://github.com/CUBRID/cubrid/blob/b5ba38616363d7141829ad31f313c2ca3ad461a1/src/storage/file_io_backup.c#L4832) replaces the more specific error that `fileio_create_backup_volume` may have set, such as `ER_IO_FORMAT_OUT_OF_SPACE` with page counts at L370–375. On that out-of-space precheck path `errno` can be stale. The text was hidden before this PR. An optional follow-up could show the callee's error instead. This PR needs no change.
- **N2 (style).** The new display call at L4835 lacks the `(void)` cast that the call at L4763 has. This is cosmetic.

## Pre-existing issues (not caused by this PR)

| ID | Issue |
|---|---|
| PE-1 | `fileio_finish_backup` still has `/* Note: Not free_and_init */ free (msg_area)`. It is harmless because `msg_area` is not reused, and the PR description already marks it out of scope. |
| PE-2 | SA `fileio_request_user_response` always returns `ER_FAILED` for `DISPLAY_ONLY`, so every caller has to ignore the result. This is a latent trap for future callers. |
| PE-3 | Windows only: the `porting.c` `vasprintf` leaves `*ptr` allocated when `_vsprintf_p` fails. With `>= 0` that rare failure leaks there. Glibc is not affected. |
| PE-4 | `ER_IO_MOUNT_FAIL` stays in the error context after a later retry succeeds, as in base. |

## Coverage and verification

Coverage table: [coverage.md](coverage.md).

### Checks run by the coordinator

| Check | Revision and configuration | Command | Result |
|---|---|---|---|
| Build and install | head `b5ba386`, preset `debug_gcc`, clean worktree | `just configure-build-and-install` (personal wrapper over the project CMake preset) | exit 0; `CUBRID 11.5.0 (11.5.0.3244-b5ba386) (64bit debug build for Linux)` |
| Static analysis of the change | `7ccb5bc86`..`b5ba386` | `cubrid-static-check 7ccb5bc867… b5ba386163…` | exit 0. New issues: cppcheck 0, clang-tidy bugprone 0, CPD clones 0. `fileio_get_next_backup_volume` CCN 14, length 132 → 131. |
| New shell TC `shell/_06_issues/_26_2h/cbrd_28535` | engine head `b5ba386` debug; TC `a1f99e0df429`; CTP develop `3c2e99197967` | native cubrid-testkit, contained, one case (`TESTKIT_NATIVE=shell TESTKIT_CONTAIN=1 testkit shell -c …`), then `testkit-focused.py verify --suite shell` | `[OK]`; verify `total=1 success=1 fail=0`. The SA case showed 1 reason line for 1 prompt and the CS case 2 for 2 (level 5 for S2/S3/S4 on the tested paths). |
| Reviewer probes | glibc 2.34, standalone C models of the base and head pointer life cycle | gcc, ASan, valgrind | Head model: no leak, no invalid access. Base model: leaks 46 B per success and aborts with `free(): double free detected in tcache 2` on `asprintf` failure. These are models of the logic, not the CUBRID binary. |

### Not run

- **The TC on base.** The author reports 2 NOK on base `7ccb5bc86` with 0 reason lines. Both reviewers derived the same result independently from the inverted check.
- **Valgrind or ASan on the CUBRID binaries.** The author reports valgrind (SA, 4 failures): definitely lost 348 B/4 blocks on base and 0 on head. The author also reports ASan/UBSan clean on head. I relied on the source argument plus the probes above.
- **A release build, a device (`FILEIO_BACKUP_VOL_DEVICE`) backup destination, and a real disk-full failure.** All of them reach the same changed branch. The author reports a release build and TC pass.

### Shared challenge

The question went to two independent seats: is every path through the changed hunks memory-safe and display-safe in SA and CS, with no new double free, use-after-free, format-string issue, client protocol stall or desync, or normal-path regression?

| Seat | Model | Answer |
|---|---|---|
| Systems (systems + storage + concurrency merged) | opus, xhigh | Yes. Safety facts at levels 3–4 (S1–S8). |
| TC + shared challenge | sonnet, xhigh | Yes, independently, with the same facts (pointer life cycle, `"%s"` printers, DISPLAY_ONLY reply, `vdes < 0` guard), levels 3–4. |

Both seats reached the same result with no disagreement. The coordinator's head TC run adds runtime evidence on the tested paths.

## Unverified risks and dropped candidates

- **Unverified material risks:** none.
- **Candidates:** the systems seat raised 1 (N1) and the TC seat 0 for the engine. N1 is kept as a non-blocking note. It is exposed rather than introduced, and the message it shows is still a valid explanation of the failure.
- **Rejected hypotheses (evidence in the reviewer reports):**
  - A newly exposed format-string bug: all printers use `"%s"`.
  - A client buffer overflow from a long path: prompt buffers are sized to the message.
  - The server blocking on the DISPLAY_ONLY reply: the client always replies.
  - A prompt sent from a reader thread: only the request thread sends.
  - `vdes < 0` vs `== NULL_VOLDES`: the only failure value is −1.
  - `cub_free` on a glibc buffer: base already freed such buffers at L4766.
  - An infinite loop on EOF: EOF leads to QUIT.
  - Normal backups taking the new branch: the branch needs `vdes < 0`.

## Budget

- **Mode:** bounded (no user budget). No hard cap was enforced, so overshoot was possible.
- **Agents:** 2 reviewer agents (one opus, one sonnet), each targeting one focused pass of about 25 minutes. Both finished within the target (about 9 minutes each). There were no retries and no continuation agents.
- **Usage:** the reviewers reported about 132k and 211k subagent tokens. Coordinator usage was not measured, and per-agent attribution against the account allowance is unknown.
