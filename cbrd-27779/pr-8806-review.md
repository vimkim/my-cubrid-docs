# Code review: CUBRID/cubrid#8806 (CBRD-27779) at `fb557da3ba`

Review goal: the first full code review of [CUBRID/cubrid#8806](https://github.com/CUBRID/cubrid/pull/8806), "Accept the end of the log as a CDC start LSA, and compare it with nxio_lsa read under LOG_CS". The linked TC PR [CUBRID/cubrid-testcases-private-ex#5234](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/5234) has its own report: [tc-pr-5234-review.md](tc-pr-5234-review.md).

**Result: no confirmed defect.** The change is small and correct. Both safety facts it relies on hold:

- `nxio_lsa` is always a record boundary.
- The CDC producer handles a start LSA equal to `nxio_lsa` through its existing steady-state wait.

A gdb probe on a head debug build forced the new `at_end` branch 3 times out of 3. Each time the client then extracted exactly one INSERT item.

## Snapshot

| Item | Value |
|---|---|
| Repository | `CUBRID/cubrid`, PR #8806, author `hornetmj`, `develop` ← `CBRD-27779-cdc-end-lsa` |
| Base | `fe55e3d2eeb5d1622ab74f604314df4331d73f0f` |
| Head | `fb557da3ba60de45b58df9565d74a1620171992a` |
| Merge base | `fe55e3d2eeb5d1622ab74f604314df4331d73f0f` (same as base) |
| Comparison | `git diff fe55e3d2eeb5d1622ab74f604314df4331d73f0f fb557da3ba60de45b58df9565d74a1620171992a` |
| Patch | 1 file, `src/transaction/log_manager.c` +37/−7, sha256 `057f703a3c692685ec59ccda19faf353fe6c22e7ac84092162a4d4e0e4be2f5b` |
| Reviewed | 2026-12-10, for `vimkim` (cubrid-code-review). Base and head were rechecked as unchanged before publication. |

## Verdict and follow-up

- **Verdict: `no-confirmed-findings`.** P0/P1/P2: 0. There is one P3 note about comment accuracy (O1). It is not blocking.
- **Follow-up review required: no.** The only unproven safety fact the reviewers found was the `at_end` branch with no runtime coverage. The coordinator closed it with a level-4 probe (see [Verification](#verification)).

## What the change does

In [`cdc_check_lsa_range()`](https://github.com/CUBRID/cubrid/blob/fb557da3ba60de45b58df9565d74a1620171992a/src/transaction/log_manager.c#L16082-L16190), the function:

1. Reads `log_Gl.append.get_nxio_lsa()` and the archive numbers (`last_deleted_arv_num + 1`, `nxarv_num`) after `LOG_CS_ENTER_READ_MODE` ([L16106-L16114](https://github.com/CUBRID/cubrid/blob/fb557da3ba60de45b58df9565d74a1620171992a/src/transaction/log_manager.c#L16106-L16114)), not before it.
2. Accepts `first_lsa <= lsa <= nxio_lsa` instead of `< nxio_lsa`, and sets `*at_end` when `lsa == nxio_lsa` ([L16180-L16184](https://github.com/CUBRID/cubrid/blob/fb557da3ba60de45b58df9565d74a1620171992a/src/transaction/log_manager.c#L16180-L16184)).

[`cdc_validate_lsa()`](https://github.com/CUBRID/cubrid/blob/fb557da3ba60de45b58df9565d74a1620171992a/src/transaction/log_manager.c#L16193-L16263) returns `NO_ERROR` for `at_end` without fetching the page or walking its records ([L16227-L16233](https://github.com/CUBRID/cubrid/blob/fb557da3ba60de45b58df9565d74a1620171992a/src/transaction/log_manager.c#L16227-L16233)).

## Confirmed findings

None.

### Non-blocking note (P3)

**O1: the new comment says every writer of `nxio_lsa` holds LOG_CS in write mode. That is not true when HA is enabled.**

- The comment is at [`log_manager.c:16108-16110`](https://github.com/CUBRID/cubrid/blob/fb557da3ba60de45b58df9565d74a1620171992a/src/transaction/log_manager.c#L16108-L16110), and the PR body repeats the claim.
- When `!HA_DISABLED () && !writer_info->skip_flush`, `logpb_flush_all_append_pages()` demotes LOG_CS to read at [`log_page_buffer.c:3562`](https://github.com/CUBRID/cubrid/blob/fb557da3ba60de45b58df9565d74a1620171992a/src/transaction/log_page_buffer.c#L3559-L3562). It promotes it again at [`:4002`](https://github.com/CUBRID/cubrid/blob/fb557da3ba60de45b58df9565d74a1620171992a/src/transaction/log_page_buffer.c#L4002).
- The `set_nxio_lsa()` stores at [`:3875`, `:3888` and `:3895`](https://github.com/CUBRID/cubrid/blob/fb557da3ba60de45b58df9565d74a1620171992a/src/transaction/log_page_buffer.c#L3874-L3899) fall between the two. So on an HA server a CDC reader that holds LOG_CS in read mode can run at the same time as an `nxio_lsa` store.
- This is not a correctness problem:
  - `nxio_lsa` is a `LOG_LSA_ATOMIC` (single 64-bit load and store), and it only moves forward.
  - The reader sees either the old value (more conservative) or the new one. Both are record boundaries.
  - The archive numbers are written only under LOG_CS write mode (`logpb_archive_active_log` asserts at `:5941`; `logpb_remove_archive_logs*` at `:6304`/`:6555`), so the claim does hold for them.
- Suggested wording: "the archive numbers are written only under LOG_CS write mode; nxio_lsa is atomic and only moves forward".
- Source: the systems/storage reviewer (sonnet). The concurrency reviewer (opus) had listed every `set_nxio_lsa` site as holding LOG_CS write. The coordinator checked the demote and promote lines and accepted O1.

## Safety facts and effects outside the diff

| # | Safety fact | Evidence | Level |
|---|---|---|---|
| S1 | `nxio_lsa` is only `hdr.append_lsa` or `append.prev_lsa`, and both are record boundaries. | Store sites: `log_page_buffer.c:705` (finalize, NULL), `:2585`, `:2637` (boot/start-append), `:3875`, `:3895` (`append_lsa`), `:3888` (`prev_lsa` while a record is partly flushed). Further details are listed after this table. | 3 |
| S2 | Accepting `lsa == nxio_lsa` is needed, not only allowed. | The producer stops at `next_extraction_lsa >= nxio_lsa` ([`log_manager.c:11771`](https://github.com/CUBRID/cubrid/blob/fb557da3ba60de45b58df9565d74a1620171992a/src/transaction/log_manager.c#L11767-L11785)). The client is handed the `forw_lsa` of the last record it consumed, which equals `nxio_lsa` when it has read everything. | 3 |
| S3 | The downstream path is safe when `next_extraction_lsa == nxio_lsa`. | Details are listed after this table. | 3, plus 4 (probe) |
| S4 | Lock order and hold time are unchanged. | Order is still LOG_CS (read) → LOG_ARCHIVE_CS. Three loads were added inside the hold. No `LOG_CS_EXIT` or `LOG_ARCHIVE_CS_*` line changed. | 2 |
| S5 | No recovery or HA effect. | Details are listed after this table. | 2–3 |
| S6 | Callers do not depend on the old strict `<` or on the page that validation fetched. | The single caller is `scdc_get_loginfo_metadata` ([`network_interface_sr.cpp:13519`](https://github.com/CUBRID/cubrid/blob/fb557da3ba60de45b58df9565d74a1620171992a/src/communication/network_interface_sr.cpp#L13519)). The page buffer used for validation is local. Validation sets no state. | 2 |

**S1 details.**
- `logpb_end_append` applies `LOG_APPEND_ALIGN` and `LOG_APPEND_ADVANCE_WHEN_DOESNOT_FIT` (`:4551-4552`), so `append_lsa` never sits at `offset == LOGAREA_SIZE`.
- `logpb_append_next_record` raises a release-mode fatal error if `start_lsa != hdr.append_lsa` (`:3025`).
- `nxio_lsa` moves past `prev_lsa` only after three things happen: the original header is written back, the page is fsynced, and the page is compared with the buffer (`:3842-3875`).

**S3 details.**
- The producer sleeps until `nxio_lsa` moves past the start LSA, which is the same wait it uses in steady state.
- `is_reset_process_lsa` is set on every path where `consumer.next_lsa` is NULL (`:16857`, `:16906`).
- `cdc_update_arv_num_to_keep` keeps `nxarv_num` because the page at `nxio_lsa` is in the active log.

**S5 details.**
- There is no log-record, on-disk or protocol change.
- `nxio_lsa` moves only after the active-log fsync.
- `cdc_check_lsa_range` is `static`. copylogdb and applylogdb do not share this code: `log_writer.c:2371` reads `nxio_lsa` on its own.

**Effects of the change that the PR does not list:**

- **An improvement in the range check.** `begin = last_deleted_arv_num + 1` is now read under LOG_CS. Archive deletion updates the header under LOG_CS write mode before it unlinks the file outside LOG_CS. In base, a stale `begin` read before the wait could name a file that was already deleted. `fileio_is_volume_exist` then returned false and the check fell back to `hdr.fpageid` ([L16165-L16170](https://github.com/CUBRID/cubrid/blob/fb557da3ba60de45b58df9565d74a1620171992a/src/transaction/log_manager.c#L16165-L16170)). That raised `first_lsa` and wrongly rejected valid LSAs. Both reviewers reported this independently.
- **A reader can now see a later `nxio_lsa` than before.** That only widens the accepted range. The non-`at_end` path still walks the page records, so a non-record LSA below the new `nxio_lsa` is still rejected (TC case2 and the probe both confirm -5).

## Verification

All commands ran against head `fb557da3ba60de45b58df9565d74a1620171992a`.

| Check | Command or setup | Result |
|---|---|---|
| Debug build and install | `just configure-build-and-install` (preset `debug_gcc`) | exit 0; no warnings in `log_manager.c` |
| Release-like and SA compile (systems reviewer) | `g++ … -O2 -DNDEBUG -Wall -Wextra -Wmaybe-uninitialized -c src/transaction/log_manager.c` with the SERVER_MODE flags from `compile_commands.json`; the same with `-DSA_MODE -fsyntax-only` | rc 0, 0 warnings, for both |
| Static analysis | `cubrid-static-check fe55e3d2ee… fb557da3ba…` | New findings: 0 cppcheck, 0 clang-tidy, 0 CPD clones, 0 lizard flags. `cdc_check_lsa_range` grew in length 97→109 at CCN 8; `cdc_validate_lsa` went from CCN 7→8 |
| Focused native shell TC | `cubrid-test-shell-run`. The TC is `shell/_37_elderberry/cbrd_23842_cdc/bug/cbrd_27779` at private-ex `2a6aaa7257`, with `TESTKIT_NATIVE=shell TESTKIT_CONTAIN=1 testkit shell` on a contained copy of the head debug install | `testkit-focused.py verify`: total 1, success 1, fail 0. case1 `ONCE rc=0` ×5; case2 `-5`/`-5`; case3 `INSERTS rc=0 count=1` |
| **Probe of the forced `at_end` branch** | Described in the list after this table | **3/3**: gdb printed `AT_END_BRANCH … at_end=1`. The server logged `validation success at the end of the log`. The client got `INSERTS rc=0 count=1`. One `dml type:0` item was produced per round. |

How the `at_end` probe works:

1. It starts a head debug server with `supplemental_log=1` and `cdc_logging_debug=yes`.
2. The TC client's `end` mode reads to the end of the log, so the client holds L (a real record boundary).
3. gdb breaks at [`log_manager.c:16180`](https://github.com/CUBRID/cubrid/blob/fb557da3ba60de45b58df9565d74a1620171992a/src/transaction/log_manager.c#L16180) and runs `set var nxio_lsa = *lsa`. It also breaks at `:16231` to read `at_end`, then detaches.
4. One row is inserted. The `inserts L` client then extracts from L. This copy of `test.c` sets the extraction timeout to 30 s instead of 3 s.

This test runs the new branch and the producer start at a boundary LSA. The producer did not have to wait in it, because the real `nxio_lsa` had already moved past L.

Notes on the probe runs:

- **Runs 1 and 2 used the TC client's 3 s extraction timeout.** The gdb stop took about 5.6 s on this multithreaded server, so the client gave up and got -10. Its END_SESSION cleanup then ran while the validation request was still in progress, and set the extraction LSA to NULL. That is the documented CBRD-28457 race, triggered by the probe's pause and not by this change.
- **In run 2 the server also hit the `DMRBMemoryPool::consume` assert.** The stack was `restore` ← `receiver::release_unlocked` ← `css_free_queue_entry`: a request on a closed connection released its packet late. That is the known CBRD-28464 (fix in PR #8850), which the PR body also reports on both base and head.
- **Every session logged `-1293` (`Cannot get log page while producing log infos`) notifications.** This includes the unforced first session of each run. They are the existing refresh of the CDC temp page cache at the end of the log ([L11336-L11345](https://github.com/CUBRID/cubrid/blob/fb557da3ba60de45b58df9565d74a1620171992a/src/transaction/log_manager.c#L11336-L11345)) and are not caused by this change.

Not run:

- A release-build run of the TC. The PR reports release 3/3.
- The discriminating backup scenario, where reconnection happens while `backupdb` holds LOG_CS. The PR reports base 3/3 -5 and head 0 -5 runs on its own scripts. We did not replay it.
- A run of the producer's wait in the true end state, where `nxio_lsa` has not moved. Only a source argument covers it (S3). It is the same code path the producer takes in steady state when it has caught up.

## Coverage

| Area | Owner (model) | Second seat | Result |
|---|---|---|---|
| C/C++ correctness of both hunks: `at_end` initialized on every path, CS balance, use before assignment, SERVER/SA/release variants | systems-storage (sonnet) | concurrency-recovery (opus) | pass |
| Writers of `nxio_lsa` and the archive numbers vs LOG_CS | concurrency-recovery (opus) | systems-storage (sonnet) | O1 (P3) |
| Shared question Q1: whether `lsa == nxio_lsa` is a record boundary, and whether the downstream producer and consumer are correct | concurrency-recovery (opus) | systems-storage (sonnet) | Both reached the same conclusion independently, citing different evidence. Coordinator probe at level 4. |
| Interleavings, lock order, hold time | concurrency-recovery | — | pass |
| Recovery and restart | concurrency-recovery | — | no effect |
| HA | concurrency-recovery | — | not applicable (no shared code, no format change) |
| Performance | systems-storage | — | three loads added under LOG_CS. One page fetch removed on the `at_end` path. |

No independent challenge is missing: Q1 had two seats on different models.

## Pre-existing issues seen (not attributed to this PR)

- **CBRD-28498.** `fileio_mount` failure at [L16132-L16133](https://github.com/CUBRID/cubrid/blob/fb557da3ba60de45b58df9565d74a1620171992a/src/transaction/log_manager.c#L16132-L16133) returns without `LOG_ARCHIVE_CS_EXIT`. `first_lsa` also stays `LSA_INITIALIZER`, so the lower bound is skipped. This is already tracked, and the PR does not change it.
- **The `cdc_validate_lsa` record walk on a continuation-only page.** On a page that holds only the continuation of a long record, `hdr.offset` is `NULL_OFFSET`. The walk then starts from offset −1 ([L16239-L16250](https://github.com/CUBRID/cubrid/blob/fb557da3ba60de45b58df9565d74a1620171992a/src/transaction/log_manager.c#L16239-L16250)). Both reviewers noticed it. Neither built a probe, so reachability is unconfirmed. It is worth a separate look. The `at_end` path avoids the walk entirely.
- **Archive removal between validation and `cdc_update_arv_num_to_keep`.** This window existed before the PR, and the PR makes it smaller.
- **The CDC temp page cache is reset only by `cdc_initialize`, not by `cdc_cleanup`.** It behaves the same as in steady state.

## Rejected hypotheses (summary)

Reviewers rejected these, with pinned evidence in their reports:

- `nxio_lsa` mid-record after a partial flush, or at `offset == LOGAREA_SIZE`.
- `nxio_lsa` moving backward at runtime.
- The producer reading a missing page at `nxio_lsa`.
- The producer resuming from a stale local `process_lsa`.
- A new deadlock.
- A wrong archive being kept for an LSA at the end.
- `at_end` left uninitialized on an early return.
- A build break in SA or release.
- An HA log copy or apply effect.

Dropped candidates: 0 from concurrency-recovery. 0 from systems-storage, plus 1 accepted as P3 (O1).

## Budget

- Mode: bounded. No hard cap was enforced, so overshoot was possible.
- Agents: 3 reviewers:
  - concurrency-recovery: opus, about 6.5 min, about 151k tokens.
  - systems-storage: sonnet, about 9 min, about 221k tokens.
  - TC: sonnet, about 10 min, about 227k tokens.
- Coordinator: the build (about 25 min wall), the static check, the focused TC run, and 3 probe iterations.
- The per-agent token figures come from the harness. Coordinator usage was not measured. All reviewers stayed within their targets.
