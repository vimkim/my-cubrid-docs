# Code review of PR #9315 at head 4eeae1f7a8 (CBRD-29065)

Review goal: a full `cubrid-code-review` self-review of [CUBRID/cubrid#9315](https://github.com/CUBRID/cubrid/pull/9315), attempt 1 for `cubrid-pr-flow`. The PR changes how a committed OOS reclaim handles a page that cannot be read (`ER_IO_READ`). The review also covers the linked testcase PRs.

**Main result:** no confirmed P0, P1, P2 or P3 defect. The implementation does what the PR says, and the new and existing unit tests pass at the pinned head.

The change still cannot merge on code review alone. It replaces a design rule that the team lead accepted: OOS-ADR-0008 decision 3, fail-stop. The amendment, OOS-ADR-0013, is still `proposed`. Both specialist reviewers worked out on their own that `ER_IO_READ` is not always permanent. On network or virtualised storage, a read error can clear on a rerun, and the PR then turns it into a permanent space leak. It never causes corruption. ADR-0013 accepts this cost as its consequence 3. Accepting it is a design decision for the team lead, not an implementation bug.

## Verdict and follow-up

| Field | Value |
| --- | --- |
| Verdict | **`needs-decision`** (결정 필요) |
| Decision required | Yes. The team lead accepts or rejects OOS-ADR-0013 (option A, which this PR implements) against options B and C. |
| Confirmed findings | P0 0, P1 0, P2 0, P3 0 |
| Blocking count | 0 |
| Minor findings (non-blocking) | 5 (M1 to M5 below) |
| Follow-up review required | **No**, for the code at this head. If the decision picks option B or C, the code changes and the new head needs a fresh review. |
| Formal GitHub review | Not submitted. The PR author (`vimkim`) is the authenticated reviewer account, and GitHub forbids self-`APPROVE` or self-`REQUEST_CHANGES`. |

## Pinned scope

| Item | Value |
| --- | --- |
| PR | CUBRID/cubrid#9315, draft, `vimkim:CBRD-29065` into `develop` |
| Base (develop) | `a121b471cc39812e3fa97768223e949a0306d9d5` |
| Head | `4eeae1f7a8a84903dea95c8f5f8f49e386f0eca2` |
| Merge base | `5c72a93aeeed1fe71a15cfe12c815349552c0ae7` |
| Comparison | `git diff 5c72a93aeeed1fe71a15cfe12c815349552c0ae7 4eeae1f7a8a84903dea95c8f5f8f49e386f0eca2` |
| Patch | 7 files, +495/−41, sha256 `255d64bcea056e30a1363c451c563ee1a13bb30c6183677032ed4316cfe9c1b1` |
| Snapshot | 2026-12-17 17:01 KST |
| Spec | `cubrid-oos-context` `f1234cb` (ADR-0008), proposal branch `CBRD-29065` `40a25b5` (ADR-0013, `proposed`) |
| TC PRs | CUBRID/cubrid-testcases#5180 (`tc/pr-9315` `4ca6c57f7a`, 0 files changed); CUBRID/cubrid-testcases-private-ex#5927 (`tc/pr-9315` `1822695602`, 0 files changed) |

Changed paths: `src/storage/oos_file.cpp`, `src/storage/page_buffer.c`, `src/storage/page_buffer.h`, `unit_tests/oos/sql/test_oos_sql_crash_recovery.cpp`, `unit_tests/oos/test_oos_reclaim.cpp`, `unit_tests/oos/test_oos_utils.hpp`, `unit_tests/oos/test_oos_vacuum_server.cpp`. The PR has no renames, deletions, binaries or submodule changes.

## What changed

1. [`oos_reclaim_skip_if_permanent`](https://github.com/CUBRID/cubrid/blob/4eeae1f7a8a84903dea95c8f5f8f49e386f0eca2/src/storage/oos_file.cpp#L4946-L4956) adds `ER_IO_READ` to the errors that a rerun is assumed to meet again. These errors leave the chain and report it; the server does not stop. This covers both callers: the commit postpone [`oos_rv_reclaim_on_postpone`](https://github.com/CUBRID/cubrid/blob/4eeae1f7a8a84903dea95c8f5f8f49e386f0eca2/src/storage/oos_file.cpp#L5057), including its rerun in restart recovery, and the vacuum notification consumer [`oos_reclaim_notified_chains`](https://github.com/CUBRID/cubrid/blob/4eeae1f7a8a84903dea95c8f5f8f49e386f0eca2/src/storage/oos_file.cpp#L5280). An intent whose heap header cannot be read is treated the same way on the postpone path.
2. [`oos_fix_page_if_not_deallocated_in_redo`](https://github.com/CUBRID/cubrid/blob/4eeae1f7a8a84903dea95c8f5f8f49e386f0eca2/src/storage/oos_file.cpp#L3018-L3036) is used by `oos_fix_page_if_oos` while `log_is_in_crash_recovery_and_not_yet_completes_redo ()` is true. In that window, `pgbuf_fix_if_not_deallocated` returns `NO_ERROR` with a NULL page for every failed fix. The wrapper turns such a fix back into an error only when the fix's own error is `ER_IO_READ`. It isolates that error with `er_stack_push` and `er_stack_pop`, so an error left by an earlier step cannot be mistaken for it.
3. [`page_buffer.c`](https://github.com/CUBRID/cubrid/blob/4eeae1f7a8a84903dea95c8f5f8f49e386f0eca2/src/storage/page_buffer.c#L9350-L9371) gets a test-only hook in `pgbuf_claim_bcb_for_fix`: `pgbuf_test_fail_reads_of_page` and `pgbuf_test_clear_read_failures`, compiled only under `CUBRID_UNIT_TEST_ENABLED`. The read path was restructured around a `read_failed` flag.

No log record, disk format, system parameter or SQL behaviour changes.

## Design decision required

**The trade-off.** ADR-0008 decision 3 (accepted 2026-11-05) says a failed reclaim of a committed intent stops the server, and restart recovery or vacuum reruns it. The ADR records that "a persistent error can therefore also stop restart" and that an alternative "needs a new decision". This PR implements OOS-ADR-0013 option A: on `ER_IO_READ`, leave and report the chain, both at runtime and in the recovery rerun.

**Evidence that the trade-off is real.** Both reviewers independently traced the error mapping of `fileio_read` (`src/storage/file_io.c:3624-3685`):

- `ER_IO_READ` is set for any `pread` errno other than EINTR. That includes EIO from a soft-mounted NFS timeout, ESTALE, EIO from dm-multipath when all paths are down without `queue_if_no_path`, ENOMEM and EAGAIN. It is also set for a short read, with a stale errno.
- A rerun can succeed after any of these, so the code comment's premise is not universally true. The comment says the device and the kernel retried the read, so a rerun meets the same error.
- Under option A such an error leaks the chain permanently, with one error-log report. Before the PR, the fail-stop rerun would have reclaimed it.

**What argues for the PR.**

- At the merge base, the restart-recovery rerun already swallowed `ER_IO_READ` as a deallocated page. Without any report, it deleted the prefix up to the head and left the rest of the chain unlinked. ADR-0013 Context records a local reproduction; this review re-derived the same path from source.
- At the merge base, the vacuum notification consumer crash-loops on a medium error.
- The PR is therefore a strict improvement in recovery. In every case the worst outcome is a space leak. No corruption path exists (safety fact S3 below).

**Options, from ADR-0013:**

- **A (this PR):** leave and report the chain on `ER_IO_READ` everywhere. The database always opens. A transient read error also leaks its chain.
- **B:** fail-stop on the first runtime `ER_IO_READ`, so one restart serves as a retry. Leave the chain in the recovery rerun. In vacuum, leave it after N failures counted in memory.
- **C:** keep ADR-0008 fail-stop everywhere, including the recovery rerun, and offer option A behind a hidden system parameter.
- **Narrowing within A:** keep option A, but soften the comment so it no longer promises that a rerun fails the same way. This is minor finding M2.

Who decides: the team lead (`hornetmj`), who approved ADR-0008. ADR-0013 itself says this.

## Confirmed findings

None. No candidate reached a demonstrated wrong behaviour that breaks the PR's stated intent.

## Minor findings (non-blocking)

- **M1. The comment and the report about an unreadable heap header do not match what vacuum does.**
  - The comment on `oos_reclaim_skip_if_permanent` ([`oos_file.cpp:4936-4945`](https://github.com/CUBRID/cubrid/blob/4eeae1f7a8a84903dea95c8f5f8f49e386f0eca2/src/storage/oos_file.cpp#L4936-L4945)) lists "the header of the heap that names its file" and says that "vacuum the same log block ... stops again".
  - The vacuum consumer never fail-stops on that header. It still defers the block, as CBRD-27933 did ([`oos_file.cpp:5341`](https://github.com/CUBRID/cubrid/blob/4eeae1f7a8a84903dea95c8f5f8f49e386f0eca2/src/storage/oos_file.cpp#L5341)), and it retries a permanently unreadable header without limit. That retry is existing behaviour.
  - On the postpone path, the heap-header skip report says "skipped a chain ... chain oid=<first ref>" with a NULL file, although every chain of the intent is left. The preceding `oos_resolve_intent_vfid` line does name the heap and the number of chains.
  - Suggestion: align the comment with the vacuum path, say "N chains" in the heap-header report, and decide whether vacuum should leave the chains too.
- **M2. The comment overstates permanence.** [`oos_file.cpp:4940-4941`](https://github.com/CUBRID/cubrid/blob/4eeae1f7a8a84903dea95c8f5f8f49e386f0eca2/src/storage/oos_file.cpp#L4940-L4941) says "The operating system returns a read error only after the device and the kernel retried the read, so a rerun meets the same error". This holds for local block devices, not for network or virtualised storage. Under option A, say "usually meets" and point to ADR-0013 consequence 3.
- **M3. Line length.** [`oos_file.cpp:5003`](https://github.com/CUBRID/cubrid/blob/4eeae1f7a8a84903dea95c8f5f8f49e386f0eca2/src/storage/oos_file.cpp#L5003) is a 169-column comment line. It is the only added line longer than 120 columns (checked with `awk 'length>120'`). GNU indent and astyle report no other formatting diff.
- **M4. The redo wrapper turns only `ER_IO_READ` back into an error.**
  - Any other failed fix during analysis or redo still reads as a deallocated page and its error is dropped. Examples: a TDE decryption failure, buffer-allocation or latch timeouts (`ER_PB_ALL_BUFFERS_DIRTY`), `ER_OUT_OF_VIRTUAL_MEMORY`. The silent prefix delete that this PR removes for `ER_IO_READ` therefore remains for those errors.
  - This is existing behaviour that the PR narrows; the PR does not cause it. ADR-0013 decision 2 chooses this scope.
  - Follow-up idea: invert the test. Treat only "no error" (sector not reserved) and `ER_PB_BAD_PAGEID` as deallocated, and return every other error. Whether `ER_PB_BAD_PAGEID` covers every genuine deallocation signal during redo is unproven.
- **M5. Test-hook robustness and test gaps.**
  - The hook bounds its array with `assert (count < PGBUF_TEST_MAX_FAILING_READS)` only ([`page_buffer.c:19031`](https://github.com/CUBRID/cubrid/blob/4eeae1f7a8a84903dea95c8f5f8f49e386f0eca2/src/storage/page_buffer.c#L19031)). A release build with unit tests that arms a ninth page would write past the array. Current tests arm at most two pages.
  - No test covers `ER_IO_READ` in the delete pass, after the tail chunks were deleted.
  - No test covers a stale error left set before a redo-phase fix of a deallocated page, which is the reason for `er_stack_push`.

## Safety facts and effects outside the diff

| # | Safety fact | Owner | Evidence | Level |
| --- | --- | --- | --- | --- |
| S1 | Only the committed reclaim reaches `oos_fix_page_if_oos` during analysis or redo. Readers, CDC, checkdb and the RVOOS undos do not; 2PC postpones run in the runtime branch. Turning `ER_IO_READ` into an error changes no other path. | recovery | `log_recovery.c:4705` (`finish_all_postpone` inside `log_recovery_redo`), phase switch at `:969`, `log_manager.c:9223-9230` | 3 |
| S2 | The new predicate is exactly the window in which `pgbuf_fix_if_not_deallocated` swallows fix errors. Both test the same global `log_Gl.rcv_phase`, which is `LOG_RESTARTED` at runtime. | recovery, systems | `oos_file.cpp:3060`, `page_buffer.c:16844`, `log_manager.c:597` | 3 |
| S3 | A skipped chain is a leak, never corruption. A walk-pass error modifies nothing. A delete-pass error leaves the head and the linked prefix after the tail was deleted; the delete runs tail first and head last. No live record refers to the chain, and identity stamps stop any later walk at a freed slot. | recovery | `oos_file.cpp:4433`, `:4448`, `:4256` | 3 |
| S4 | After a skip the postpone is marked run through the logical run-postpone, and `log_append_empty_record` keeps the system operation non-empty. A crash before that record is durable reruns the reclaim and converges. | recovery | `oos_file.cpp:5096-5111`, `log_manager.c:9230` | 3 |
| S5 | In the vacuum consumer, `ER_IO_READ` is checked before the CBRD-28377 transient deferral and is not on the transient list. A shutdown interruption still leaves the block unfinished. | recovery | `oos_file.cpp:5355-5379`, `:4977-4990` | 3 |
| S6 | The error-stack handling in the wrapper is balanced on every path. `er_errid()` sees only this fix's error, and `ASSERT_ERROR` holds on every returned error. | systems, recovery | `error_manager.c:2407-2495`, `error_context.cpp:278-302` | 3 |
| S7 | With the hook compiled out, `pgbuf_claim_bcb_for_fix` behaves as before. The hook is absent from every production and CI build, because `CUBRID_UNIT_TEST_ENABLED` is defined only with a `UNIT_TEST*` option. | systems | Compile probe at `-O2 -DNDEBUG -Werror`: masked `objdump` of head with the hook off against the base differs only in the file-name header; `nm` shows no `pgbuf_test*` symbols. `CMakeLists.txt:843-846` | 4 |
| S8 | HA is not affected. No log record changes. applylogdb reads only `RVOOS_INSERT`, and the replica reclaims its own chains. For `ER_IO_READ`, a commit postpone no longer stops between `LOG_COMMIT_WITH_POSTPONE` and `LOG_COMMIT`, so ADR-0008 consequence 8 (lost replication records) no longer applies. | recovery, coordinator | `log_applier.c:4194`, `:5605`, `:6838` | 3 |

Cleared hypotheses:

- An unmounted volume (EBADF) mapped to `ER_IO_READ` during recovery: the sector check returns `DISK_INVALID` first.
- A genuinely deallocated page reported as `ER_IO_READ`: an unreserved sector returns no error, and a reserved but deallocated page gives `ER_PB_BAD_PAGEID`.
- A stale earlier error mistaken for this fix's error: the wrapper reads a fresh error level.
- The hook's `er_set` arguments against the catalog format: `cubrid.msg` set 5, message 13, `%1$d %2$s`, matched.
- Hook state leaking between tests: every `TearDown` clears it first, and the SQL test arms only in a forked child.
- A race between two reclaimers of one chain: the worst result is a false "left" report, because every delete runs under a write latch that rechecks the stamp.

## Coverage and verification

| Path or invariant | Reviewer (model) | Result |
| --- | --- | --- |
| `oos_file.cpp` reclaim classification, redo wrapper, delete pass, rerun convergence, vacuum ordering | Recovery+Concurrency (opus) | complete, level 3; no defect |
| `page_buffer.c`/`.h` hook and read-path refactor, `fileio_read` mapping, C++ error stack and format strings | Systems+Storage (sonnet) | complete, level 3 and 4 (compile and disassembly probes); no defect |
| Unit-test validity (do the tests take the bug path) | Systems+Storage (sonnet), coordinator replay | tests pass at head; source argument that they fail without the fix |
| HA | coordinator, with the recovery reviewer's S8 | not affected |
| Spec conformance (ADR-0008 against ADR-0013) | coordinator | needs a decision |
| Shared challenge: can `ER_IO_READ` be transient, or come from a deallocated page, and can a skip corrupt? | both reviewers, independently (opus, sonnet) | Agreed: it can be transient (network storage, ENOMEM, EAGAIN, short read), giving a permanent leak; it cannot come from a deallocated page; no corruption path exists. |

Checks run by the coordinator, on build preset `debug_gcc_unit` of the pinned head, GCC 11.5.0:

| Check | Result |
| --- | --- |
| `direnv exec . just configure-build`, then `just install` | passed (1824/1824). No warning in any changed file. |
| `ctest -R '^(test_oos_reclaim\|test_oos_vacuum_server\|test_oos_sql_crash_recovery)$'` | `test_oos_reclaim` passed (includes `OosReclaimTest.ChainWithAnUnreadablePageIsLeftAndReportedWhileTheOtherChainsAreReclaimed`). `test_oos_sql_crash_recovery` passed (includes `OosCrashRecoveryTest.RestartRecoveryLeavesAndReportsAChainWithAnUnreadablePage`). `test_oos_vacuum_server` was stopped by SIGTRAP in the existing test `HeapRecdesGetOosRefsRejectsShortFieldBeforeAnotherAttribute`; see the note below. |
| Same, with `GTEST_FILTER` excluding the two existing failing tests | `test_oos_vacuum_server`: 19/19 passed, including `NotifyConsumerLeavesAndReportsAChainWithAnUnreadablePage` and `HeapIntentWhoseHeapHeaderCannotBeReadLeavesAndReportsItsChains` |
| Full `ctest` (100 tests) with the same exclusion | 98/100 passed. `test_oos_concurrent_insert_3` timed out at 60 s and `test_oos_update_reuse_rollback` failed one byte comparison, both while the host load average was 48 to 100. Both passed in two reruns at load 18. Neither arms the hook nor runs in recovery, so they are classified as load-sensitive flakes, not attributed to this PR. |
| `cubrid-tc-rules-check` on both TC repos | PASS, 0 TC files (output below) |

Not run:

- A base-attribution build (head tests with only `oos_file.cpp` reverted). The claim that the four new tests fail without the fix rests on the systems reviewer's source argument and the PR's own record. The hook does not exist at the merge base, so this check needs a custom tree.
- The two existing failing tests at the merge base. They are unchanged by this PR: `heap_file.c` and `heap_oos.cpp` have no diff. The PR body records them failing at `5c72a93aee`.
- A real transient-EIO reproduction (`dm-flakey`). It would only demonstrate the trade-off already accepted in ADR-0013 consequence 3.
- A `SERVER_MODE` `-Werror` compile probe of `page_buffer.c`. The debug server build compiled the same source.
- CI: the PR is a draft and its CI is driven by `cubrid-pr-flow`. Unit tests are not part of CI (`docs/build.md:34`).

### Existing defect outside the PR's scope (unverified)

`log_execute_run_postpone` (`log_manager.c:9185-9198`) uses `pgbuf_fix_if_not_deallocated` for physical postpones. During redo, an `ER_IO_READ` there reads as a deallocated page, and the postpone is dropped without a report. This is outside OOS and not attributed to this PR; it is level-3 source only.

## Testcase review

Rulebooks read from `origin/develop`:

- `cubrid-testcases`: `sql/AGENTS.md`, `sql/rules/test-perspectives.md`, `sql/rules/writing-rules.md`
- `cubrid-testcases-private-ex`: `AGENTS.md`, `shell/AGENTS.md`, `shell/rules/test-perspectives.md`, `shell/rules/writing-rules.md`

```
$ cubrid-tc-rules-check --repo ~/gh/cubrid-testcases/develop --pr 9315 --base origin/develop --fetch
cubrid-tc-rules-check origin/tc/pr-9315 (4ca6c57f7a) vs origin/develop (merge-base a4ca714aa3)
PASS: 0 error(s), 0 warning(s), 0 waived, 0 TC file(s) checked, 0 skipped
Format only: label truth, the bug path, placement, and known wrong results need a reviewer.
exit=0

$ cubrid-tc-rules-check --repo ~/gh/cubrid-testcases-private-ex/develop --pr 9315 --base origin/develop --fetch
cubrid-tc-rules-check origin/tc/pr-9315 (1822695602) vs origin/develop (merge-base 918bf363ba)
PASS: 0 error(s), 0 warning(s), 0 waived, 0 TC file(s) checked, 0 skipped
Format only: label truth, the bug path, placement, and known wrong results need a reviewer.
exit=0
```

Judgment:

- Both TC PRs change no file, so no label, Coverage line, answer file, placement or file split applies, and no rulebook breach is possible.
- Not adding a SQL or shell TC is reasonable. A deterministic disk read error needs fault injection, which neither CTP category provides. The SQL rulebook sends crash and restart checks to shell, and a shell TC would need an `LD_PRELOAD` or `dm-error` layer that the CI pod does not offer. The engine unit tests cover the bug path instead.
- Per vimkim's policy, both TC PRs stay open until `/cubrid-pr-merge`.

## Budget accounting

- Mode: bounded default. No user-supplied absolute budget, and no hard cap was enforced.
- Agents: 2 specialist reviewers. Recovery+Concurrency on opus used about 164k subagent tokens, 49 tool uses, 8.6 min. Systems+Storage on sonnet used about 296k tokens, 119 tool uses, 12.2 min. Both stopped at their roughly 40-minute target with complete coverage. No retries or continuations.
- Coordinator: build, install, four ctest runs (about 12 min of test time on the full suite), adjudication and publication. Coordinator token usage is not measured.
- Overshoot: none observed against the targets. Per-agent attribution beyond the figures above is unavailable.
