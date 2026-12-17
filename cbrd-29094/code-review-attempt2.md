# Code review: CUBRID/cubrid#9305 (CBRD-29094), attempt 2

This is the self-review gate for [CUBRID/cubrid#9305](https://github.com/CUBRID/cubrid/pull/9305) at head `dbb0e0042f`. The previous round reviewed `bace2190b6` ([code-review.md](code-review.md)) and found no confirmed defects and no blocking issues. This round reviews the incremental delta first and then revalidates the full PR.

**Result.** The delta introduces no defect, and no `P0`/`P1`/`P2` issue remains.

The delta closes two minor items from round 1:
- **M2:** the `cleanfiledb` list request now reports the new error instead of a list cut short.
- **M4:** the `fileio_start_backup_thread` comment is narrowed.

The PR body now tracks the old defects from round 1 in their own issues:
- M1: [CBRD-29131](https://jira.cubrid.org/browse/CBRD-29131)
- M3: [CBRD-29116](https://jira.cubrid.org/browse/CBRD-29116)
- M4's `push_task` part: [CBRD-29121](https://jira.cubrid.org/browse/CBRD-29121)

The PR body's `LOG_CS` wording is corrected, which closes M6.

The delta also fixes a latent client/server size mismatch that existed at the base. The base server sent a 4-byte reply to `NET_SERVER_CLEANFILEDB_DUMP_FILE_LIST`, while the client has always expected 8 bytes: the file size, then an error code.

**Operational blocker, not a code defect.** GitHub reports the PR as `CONFLICTING`. CI run [50002424560](https://github.com/CUBRID/cubrid/actions/runs/50002424560) failed in its `merge` job, so the debug and release builds were skipped. `cubrid-ci status` shows those skipped builds as FAILURE. The cause is a one-line textual conflict in `unit_tests/AGENTS.md` with develop `1d194dc695` (CBRD-29028, PR #9268 added `histogram/` to the same table row). A rebase is needed before CI can run.

## Verdict and follow-up

| Field | Value |
|---|---|
| Verdict | `no-confirmed-findings` |
| Confirmed findings | P0 0, P1 0, P2 0, P3 0 |
| `blocking_count` | 0 |
| Follow-up review required | **no**. No unresolved material risk is attributable to the change. A rebase that resolves the `unit_tests/AGENTS.md` conflict makes a new head; `cubrid-pr-flow` reviews that delta as usual. |
| Linked TC PRs | Both have 0 changed files, and `cubrid-tc-rules-check` passes on both. |

## Pinned scope

| Item | Value |
|---|---|
| Base (PR `baseRefOid`) and merge base | `dd8965df30b1c7d60528878510e04172bbb462bd` |
| Head | `dbb0e0042f0ea5aab62fc6467effde50cc0575dc` |
| Previous reviewed head | `bace2190b64c812226f913d4478b1c5ca166f646` |
| Full comparison | `git diff dd8965df30b1c7d60528878510e04172bbb462bd dbb0e0042f0ea5aab62fc6467effde50cc0575dc`: 16 files, +688/-29, patch sha256 `05d69ea3ba97e4cded066f19e8f369ba64da713425d6b15b089719714804827b` |
| Incremental delta | `git diff bace2190b64c812226f913d4478b1c5ca166f646 dbb0e0042f0ea5aab62fc6467effde50cc0575dc`: 3 files, +30/-8, sha256 `0bd42fc6ad558196fe9b198c8b0d78dfcaf5f31198d78851524811b2bf5e7e12` |
| Delta files | `src/communication/network_interface_sr.cpp`, `src/executables/util_cs.c`, `src/storage/file_io_backup.c` (comment only) |
| Unchanged since round 1 | `src/base/*` (incl. `alloc_error.hpp`), `unit_tests/*`, `src/storage/file_manager.c`, and the code in `file_io_backup.c`. Round-1 evidence still applies to them. |
| Snapshot | 2026-12-17 KST. Base and head were rechecked before publication and had not moved. |

## Delta review

### What changed

1. `sfile_tracker_dump_file_list` (`network_interface_sr.cpp:14928-15006`) now checks the result of `xfile_tracker_dump_file_list`. On error it calls `return_error_to_client`, sends `file_size = 0` and no list, and replies with `OR_INT_SIZE * 2`: the file size, then the error code.
2. `cleanfiledb` (`util_cs.c`, default mode and `-l`) now checks `file_dump_file_list`. On error it prints `db_error_string (3)`, calls `db_shutdown`, and exits with failure. This is the same sequence as the existing `-c` path.
3. A comment in `fileio_start_backup_thread` now says that only a failure to create a task leaves no reader started. Pushing a task can still fail in the worker pool (CBRD-29121).

### Safety facts

The coordinator traced these facts and an independent delta reviewer (sonnet) confirmed them separately.

| # | Safety fact | Evidence (level) |
|---|---|---|
| D1 | **The new reply matches what the client expects.** The client passes an `OR_INT_SIZE` reply buffer (`network_interface_cl.c:13125-13142`). `net_client_request_recv_stream` sets `recv_replybuf_size = replybuf_size + OR_INT_SIZE = 8` (`network_cl.c:3485`), reads `file_size` from bytes 0-3 (`:3559`), and copies bytes 4-7 to the caller's buffer (`:3563`). `file_dump_file_list` then calls `or_unpack_errcode (reply, &error)`. The new server packs `[file_size][errcode]`, 8 bytes. | source (3) |
| D2 | **The base server and client disagreed; the delta removes the mismatch.** The base server sent 4 bytes. `compare_size_and_buffer (8, 4)` then set `ER_NET_DATASIZE_MISMATCH` (`network_cl.c:494-499`), and the `memcpy` copied 0 bytes. The client's reply stayed uninitialized, so `file_dump_file_list` returned an indeterminate value whenever the list was not empty. Base callers cast that value to `(void)`. Without the server half, the new `util_cs.c` checks would have made a healthy `cleanfiledb` fail at random. The two halves are coupled, and both are in this commit. | source (3) |
| D3 | **A healthy run returns exactly `NO_ERROR`.** `xfile_tracker_dump_file_list` returns `NO_ERROR` or a negative code from `file_tracker_map` (`file_manager.c:11889-11918`, `10738-10808`). A healthy dump always writes its header line, so `file_size > 0`, and the chunk loop leaves the transport error at `NO_ERROR`. No positive or warning code exists. | source (3) |
| D4 | **The client consumes the server's error packet.** The server sends the ERROR packet on `rid`, then the DATA packet. The client queues the ERROR packet (`connection_cl.cpp:636-641`, `connection_list_cl.cpp:616-617`). `css_receive_data_from_server_with_timeout` calls `css_test_for_server_errors` after the data arrives (`client_support.cpp:713-717`), which runs `er_set_area_error`. `db_error_string (3)` therefore shows the server's `ER_OUT_OF_VIRTUAL_MEMORY`, and no stale queue entry is left. `sfile_tracker_clean_invalid_file` already uses the same pattern. | source (3) |
| D5 | **The `cleanfiledb` error path releases everything.** `db_shutdown` sends only whitelisted requests after a statement failure (`network_cl.c:151-190`). `error_exit` closes a named output file and returns `EXIT_FAILURE`. Both match the existing `-c` path. | source (3) |
| D6 | **SA mode (`-S`) propagates the error.** `file_dump_file_list` returns the result of `xfile_tracker_dump_file_list` directly (`network_interface_cl.c:13148-13158`). `exit_server` keeps the error. | source (2-3) |
| D7 | **The server error branch leaks nothing.** `rewind`, `fclose`, and the buffer free still run. `error` is always assigned. | source (3) |
| D8 | **No other consumer of this request.** Every other `net_client_request_recv_stream` caller passes `NULL, 0` as the reply buffer, and `NET_SERVER_CLEANFILEDB_DUMP_FILE_LIST` has a single consumer. | grep (2) |
| D9 | **Changed files compile.** `network_interface_sr.cpp` (SERVER), `util_cs.c` (SA, CS), `network_interface_cl.c` (SA, CS) and `file_io_backup.c` (SERVER, SA) compile at the new head with the debug preset flags and with the release warning set plus `-DNDEBUG -Werror`. All exited 0. | compile probe (4) |
| D10 | **Develop drift does not interact with the PR.** Develop has 9 commits past the base. Of the PR's touched files, only `util_cs.c` (an `applyinfo --parallel` change) and `unit_tests/CMakeLists.txt` changed, and both auto-merge. The only conflict is the `unit_tests/AGENTS.md` table row. | `git merge-tree` (4) |

### Round-1 item status

| Round-1 item | Status at `dbb0e0042f` |
|---|---|
| M1: TDE keys-file backup error ignored (old defect) | Tracked in CBRD-29131 (PR body). Code unchanged, non-blocking. |
| M2: `cleanfiledb` dump mode drops the error | **Fixed** by this delta (D1-D7). |
| M3: allocations in `file_is_valid_heap_file` under the walk latch | Tracked in CBRD-29116 (PR body). |
| M4: `push_task` can throw; comment too broad | Comment **fixed**. `push_task` is tracked in CBRD-29121. |
| M5: `new_nothrow` reports the header location | Open (nit). |
| M6: PR body `LOG_CS` wording | **Fixed** in the PR body. |
| M7: FI 200005 cannot reach the `emplace` error branch; restore OOM path not exercised | Open (coverage note). |

## Checks run

| Check | Result | Artifact (local run dir) |
|---|---|---|
| Incremental diff and full-PR patch saved and hashed | done | `delta.patch`, `pr.patch` |
| Translation-unit compile of the changed files, all modes, debug and release flags, at `dbb0e0042f` from the clean implementation checkout | pass, exit 0 for all 18 compiles | `coordinator/tu_compile.txt` |
| `git merge-tree --write-tree origin/develop dbb0e0042f` (develop `a121b471cc`) | conflict in `unit_tests/AGENTS.md` only | coordinator |
| `cubrid-ci status 9305` | run 50002424560: `merge` failed, build skipped (shown as FAILURE), tests pending | coordinator |
| Independent delta review (sonnet, source only) | no P0-P2; two informational P3 items | `reviewer-delta/report.md`, `reviewer-delta/evidence/` |
| `cubrid-tc-rules-check` on both TC repos | PASS, 0 TC files, exit 0 | `tc/` |
| Runtime `cleanfiledb` replay (healthy and FI 200005, CS and `-S`) | **not run** by the review. The PR body's results for the default mode and `-c` with FI 200005 are the author's. | n/a |
| Round-1 checks (unit test at -O0/-O2/ASan, helper probes, round-1 compile probe) | Not rerun. Their inputs are unchanged since round 1. | round-1 report |

TC checker output:

```text
cubrid-tc-rules-check origin/tc/pr-9305 (32a55be98c) vs origin/develop (merge-base b9936eb400)
PASS: 0 error(s), 0 warning(s), 0 waived, 0 TC file(s) checked, 0 skipped
Format only: label truth, the bug path, placement, and known wrong results need a reviewer.
exit=0
cubrid-tc-rules-check origin/tc/pr-9305 (09a48b878a) vs origin/develop (merge-base a98de1d241)
PASS: 0 error(s), 0 warning(s), 0 waived, 0 TC file(s) checked, 0 skipped
Format only: label truth, the bug path, placement, and known wrong results need a reviewer.
exit=0
```

**TC judgment.** I read the rulebooks first: `sql/AGENTS.md` on `origin/develop` of cubrid-testcases and `shell/AGENTS.md` of cubrid-testcases-private-ex. Neither [cubrid-testcases#5170](https://github.com/CUBRID/cubrid-testcases/pull/5170) nor [cubrid-testcases-private-ex#5916](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/5916) changes a file. There is no label, Coverage line, answer file, placement or premise to judge, and no rulebook breach.

The existing shell TC `shell/_06_issues/_26_2h/cbrd_27151/cases/cbrd_27151.sh` runs `cleanfiledb -C -l/-c` and checks its output, not its exit code. A healthy run produces the same output, so that TC is unaffected. Per policy, both TC PRs stay open until the final merge handoff.

## Minor, non-blocking items (`minor_findings`)

1. **R1: rebase needed.** `unit_tests/AGENTS.md` conflicts with develop `1d194dc695`. Add both `alloc_error/` and `histogram/` to the Catch2 row. Until then, CI's `merge` job fails and no build or test runs.
2. **D2-1 (P3, observation): SA-mode output can still be cut short.** With `cleanfiledb -S`, the dump writes straight into the user's `outfp`, so a failure midway leaves the rows written so far, followed by an error and a failing exit. The failure is not silent. The commit title ("instead of printing a list cut short") holds for CS mode only.
3. **D2-2 (P3, informational): new utility with an older 11.5 server.** The version check admits any two 11.5.0 builds (`release_string.c:564-571`). A new `cleanfiledb` against a server that still sends the 4-byte reply would read an indeterminate error code and could fail at random. Mixed-build admin utilities are not a documented scenario, and both halves ship together in this PR. If hardening is wanted, the client could initialize `reply` to a failure value.
4. **M5 (nit, carried over):** `new_nothrow` reports `ARG_FILE_LINE` of the header, not the caller's location.
5. **M7 (coverage, carried over):** FI 200005 always fails the first `add_oid`, so the `invalid_files->emplace` error branch is unreachable by injection. The restore insert failure path is not exercised at runtime.
6. **Tracked elsewhere, for reference only:** M1 is in CBRD-29131, M3 in CBRD-29116, and the `push_task` part of M4 in CBRD-29121.

## Unverified risks and dropped candidates

- No material unverified risk.
- D2-1 and D2-2 are source-level observations at evidence level 2-3.
- The reviewer listed the `file_io_backup.c` comment as an open question. That comment is M4, which round 1 already handled.
- Dropped: 0.

## Coverage

See [code-review-coverage-attempt2.md](code-review-coverage-attempt2.md).
- The delta has two owners: the coordinator traced it in full, and an independent sonnet reviewer read it separately. Both reached the same conclusion.
- The rest of the PR is unchanged since round 1, so it keeps that round's coverage.
- Not covered: runtime replay of `cleanfiledb`, a wire-level capture of the error and data packet order, MSVC, and UBSan.

## Budget

| Item | Value |
|---|---|
| Mode | Bounded. No hard cap was enforced. |
| Agents | 1 reviewer (sonnet, 8.7 min wall, 176k tokens, harness-reported), plus the coordinator. No retries. |
| Target | 15 min with a 20 min stop. The reviewer finished within the stop. |
| Coordinator usage | Unmeasured. |

The run directory, local only, is `/home/vimkim/.local/state/cubrid-pr-flow/runs/pr-9305-dbb0e0042f-a2-review/`. It holds the manifest, the patches, `reviewer-delta/` and the coordinator probes. The decisive results are quoted in this report.
