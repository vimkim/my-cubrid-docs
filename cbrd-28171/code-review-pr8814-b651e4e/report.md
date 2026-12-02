# Code review — CUBRID/cubrid#8814 and TC CUBRID/cubrid-testcases-private-ex#5243 ([CBRD-28171])

Goal: review engine PR #8814 (release the debug page-fix tracker records when READ→WRITE latch promotion gives the page up and fails) and its companion shell TC #5243.

**Most consequential result:** no confirmed defect in either PR. The two added `decrement (*pgptr_p, fix_count)` calls remove exactly what the per-thread tracker holds for the page. A failed `pgbuf_block_bcb` normally means no latch was granted. One pre-existing race (R1) can break that, and it is not caused by this PR. The TC reaches the changed path and cannot pass without reaching it. It passed in CI at the exact heads in 27.4 s.

## Snapshot

| Item | Value |
|---|---|
| Engine | CUBRID/cubrid#8814, merge base `c56cddb105524f5a43b87e65094d74082a9e9cd7` → head `b651e4eda737f245f7928f866eeceddad9af3f0c` |
| Engine comparison | `git diff c56cddb105524f5a43b87e65094d74082a9e9cd7 b651e4eda737f245f7928f866eeceddad9af3f0c` (`src/storage/page_buffer.c` +7/-0) |
| TC | CUBRID/cubrid-testcases-private-ex#5243, `tc/pr-8814` head `19931aedf61310d61db233a9b9e0d4b02f9804df`, base `develop` (`ad50595f25f4`). One new file, `shell/_06_issues/_26_2h/cbrd_28171/cases/cbrd_28171.sh` (+148) |
| Rechecked | 2026-12-02T10:56Z: both heads unchanged; both PRs open |
| Manifest, coverage | [manifest.md](manifest.md), [coverage.md](coverage.md) |

## Verdicts

| PR | Verdict | Follow-up review required |
|---|---|---|
| #8814 | `no-confirmed-findings` | **no**. Every risk still open is pre-existing and outside this diff (R1, R2) or is optional extra evidence (fix_count > 1, E1). None has to be resolved before merge. |
| #5243 | `no-confirmed-findings` | **no**. The remaining points are non-blocking robustness suggestions (T1–T4). |

## Confirmed findings

None.

## Safety facts and effects outside the diff

### Engine #8814

| ID | Safety fact | Evidence | Level | Status |
|---|---|---|---|---|
| S-A | At the decrement, the tracker's current-level count for `*pgptr_p` equals `fix_count`. | There is one increment site, `page_buffer.c:2583` (`fast_path`). Every successful fix reaches it: lock-free fix at 8466/8484 then `goto fast_path` at 2384; locked fix through `pgbuf_latch_bcb_upon_fix` at 2494. Every holder `fix_count` change pairs with a tracker ±1 (7154, 7181, 7205, 7297, 3059; unfix sites 3241, 3457, 3484, 8535, 16307). The tracker is per thread. An empty stack or an aborted tracker makes `decrement` a no-op (`resource_tracker.hpp:262-270`). | 3 | Holds (source). The CI and author runs exercise `fix_count == 1` only. |
| S-B | When `pgbuf_block_bcb` returns ER_FAILED, this thread holds no latch. | The grant (`pgbuf_wakeup_reader_writer`: entry lock, then `request_latch_mode == PGBUF_NO_LATCH` check, then `fcnt += request_fix_count`) and the give-up (`pgbuf_timed_sleep` timeout and interrupt branches: entry lock, then `RESUMED` re-check, then `request_latch_mode = PGBUF_NO_LATCH`) are serialized by the waiter's entry lock. Evidence: `evidence/timed_sleep_7974.txt`, `evidence/wakeup_reader_writer_8159.txt`. | 3 | Holds for timeout and interrupt. Exceptions R1 and R2 are pre-existing. |
| S-C | Release and SA builds are unaffected in behaviour. | Both blocks sit inside `#if defined(SERVER_MODE)` and `#if !defined(NDEBUG)`. Only `__LINE__` constants after line 3013 shift (E2). | 2 | Holds. CI built release and debug at head. |

Changed behaviour: in debug builds, when the promotion gives up the page and fails, the tracker no longer keeps the record. Consumers are `pop_track` at request end and nested `push_track`/`pop_track` levels. A page fixed at an outer level and promoted at an inner level would now hit "not found" in `decrement`, where it used to hit the outer `pop_track`. The existing `pgbuf_unfix` already behaves this way, so the code already requires fixes to stay within one level. Not new.

### TC #5243

| Fact | Evidence | Status |
|---|---|---|
| The TC reaches the changed path. | The only `-76` inside the promotion comes from `pgbuf_block_bcb`'s zero-wait branch, with message "timed out waiting on WRITE on page". The stack filter `pgbuf_promote_read_latch` separates it from the WRITE `-76` of `pgbuf_latch_bcb_upon_fix`. | Holds (source and author's runs) |
| No always-pass. | `hits == 0` gives NOK, and a pid change gives NOK. | Holds (source) |
| It runs in CI at the reviewed heads. | `cubrid-tcc history`: PASS, run 46338026460, engine `b651e4eda737`, TC `19931aedf613`, optdebug, time 27.409 s (`evidence/tcc-history-cbrd_28171.txt`, `evidence/ci-cbrd_28171-time.txt`). | Observed (level 4, a single CI sample) |
| Answer file. | Not needed: CTP judges only the `.result` OK/NOK lines, and peers such as `cbrd_27486` have the `.sh` only. | Holds |

## Unverified risks and non-blocking items

### Pre-existing (not attributable to #8814)

- **R1 (pre-existing, standalone severity about P2; separate issue suggested).** An unguarded interrupt wakeup can overwrite a latch grant.
  - `thread_wakeup_internal` sets `resume_status = resume_reason` without checking the current status (`thread_entry.cpp:805-813`).
  - A deadlock victim loops on `logtb_wakeup_thread_with_tran_index (…, THREAD_RESUME_DUE_TO_INTERRUPT)` (`lock_manager.c:3015`), and `css_stop_non_log_writer` (`server_support.c:2278`) does the same.
  - Schedule: the promoter is granted WRITE (`fcnt += fix_count`, `RESUMED`). Before it relocks its entry, the interrupt overwrites `resume_status`. `pgbuf_timed_sleep` then takes the interrupt branch and returns ER_FAILED while the latch is held with no holder.
  - Before #8814, debug builds aborted on this case at `pop_track` as a side effect. With #8814 the leak is silent in debug, as it always was in release and on the non-promote wait path.
  - Source evidence: `evidence/c1-unguarded-wakeup.txt` (level 3). Not reproduced.
  - Cheapest check: a gdb non-stop interleaving on a debug server, as described in [reviewers/engine-systems-concurrency.md](reviewers/engine-systems-concurrency.md) C1.
- **R2 (pre-existing; already listed in the PR Remarks).** The `ER_CSS_PTHREAD_COND_TIMEDWAIT` branch leaves the waiter queued with `request_latch_mode = WRITE`. It is reachable only on EINVAL or EPERM.
- **R3 (pre-existing, reachability unproven).** The in-place nested READ→WRITE grant in `pgbuf_latch_bcb_upon_fix` sets `new_impl.impl.fcnt = 1` (`page_buffer.c:7101`) while the holder becomes N+1 (7181). The code before #6704 did `fcnt++`. The coordinator confirmed this in source against `58cef8e01fc^`. It is out of scope for this PR.

### Engine — description wording (non-blocking)

- **E1.** The Remarks say the promote-needed path in `pgbuf_latch_bcb_upon_fix` was "unreachable before #6704 because a debug assert forbade nested READ→WRITE fixes". That assert sat under `#if 0 /* TODO: do not delete me */` from 2014 until #6704 removed it (coordinator check of `58cef8e01fc^`). Excluding the path is still right, for the reason the Remarks also give: on failure the holder is already removed while the caller's pointer stays live, so a tracker-only fix would hide the real problem.
- **E2.** "release 바이너리는 바뀌지 않는다" holds for behaviour. The bytes differ only in `__LINE__` constants.

### TC — robustness suggestions (non-blocking)

- **T1 (P3).** The stack dump is not flushed. `er_call_stack_dump_on_error` writes the stack to `er_Msglog_fh` after the record header, and nothing calls `fflush` until the next log record. `error_manager.c` has no `setvbuf` (`evidence/errlog-stackdump-flush.txt`).
  - Effects: `promote_timeouts` can lag by one stack. On the unfixed server, `abort()` drops the buffered stack, so the NOK text can read "stopped after 0 promotion timeouts". The verdict is unaffected.
  - Suggestion: before the final count, force one more server log record, or reword the NOK text. Source-level only.
- **T2 (P3).** The reader loops call `csql` with no time limit, and `wait` is unbounded. A wedged server holds the TC until the CTP timeout (1200 s). If CTP kills the TC, the loops keep spinning because the `stop` file is gone with the case directory. Suggestion: `timeout 60 csql …` (as `cbrd_27486` does) or a `kill -0 $$` guard.
- **T3 (P3 / question).** On release builds and stripped binaries, the stack-name match depends on `addr2line` and `.symtab`. Where the match fails, the TC ends NOK ("path not tested"). Some peers skip on `cubrid_rel`. Confirm the intended behaviour in QA release-build shell runs.
- **T4 (nit).** These are redundant because `init` and `finish` already do them: the setup `rm -f $CUBRID/log/server/${dbname}_*.err` and the explicit `delete_ini`.

## Coverage and verification

See [coverage.md](coverage.md). Checks actually run:

| Check | Command or source | Result |
|---|---|---|
| Patch identity | `git diff <base> <head>` → `evidence/engine.patch` sha256 `b24da823…` | done |
| CI at exact head | `cubrid-ci status 8814` → `evidence/ci-status.txt` | release and debug builds, medium, sql, sql_by_cci and shell all SUCCESS. "Check TC PRs" FAILURE is the TC Merge Gate, which is expected while the TC PRs are open. |
| TC history | `cubrid-tcc history …/cbrd_28171.sh` → `evidence/tcc-history-cbrd_28171.txt` | PASS, run 46338026460, engine b651e4e, TC 19931aed |
| TC runtime | CI JUnit XML shard 30 → `evidence/ci-cbrd_28171-time.txt` | 27.409 s |
| S-B replay | coordinator source read, `evidence/timed_sleep_7974.txt`, `evidence/wakeup_reader_writer_8159.txt` | consistent with the reviewer |
| R1 source | `evidence/c1-unguarded-wakeup.txt` | unguarded overwrite confirmed in source; not executed |
| T1 source | `evidence/errlog-stackdump-flush.txt` | no `fflush` after the stack dump; no `setvbuf` |
| Synthetic awk tests (reviewer-tc) | inline in [reviewers/tc-5243.md](reviewers/tc-5243.md) | as expected |

Not run: no local build, no local TC run, no gdb interleaving for R1. Domains marked not applicable: Recovery and HA, because the diff adds debug-only tracker bookkeeping and touches no log record, WAL, undo/redo or replication stream.

## Dropped and downgraded candidates

- **reviewer-engine C2 and C4** became description notes E1 and E2. **C1** became R1 (pre-existing). **C3** became R3 (pre-existing).
- **reviewer-tc Finding 1** went from P2 to P3 (T1): it affects only the diagnostic text and the loop iteration count, not the verdict.
- **reviewer-tc Finding 2** (runtime unknown) was resolved by CI evidence of 27.4 s. The hit-rate distribution is still unknown, but 1/1 CI run and 7/7 of the author's runs reached the path.
- **reviewer-tc Finding 3** became the T3 question.

## Budget

- Mode: bounded; no absolute budget was given and no hard cap was enforced.
- Agents: 2 in-process reviewers on account ai3 (engine on opus, 35 tool calls, ~125k tokens; TC on sonnet, 51 tool calls, ~155k tokens). The TC reviewer exceeded its ~35-call target.
- Coordinator: about 30 tool calls; usage not measured.
- Retries and continuations: 0.
