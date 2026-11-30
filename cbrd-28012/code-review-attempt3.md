# Code review (attempt 3): CUBRID PR #8841 (CBRD-28012)

**Change:** resolve the OOS file of a non-MVCC reclaim intent at commit.

**Goal.** Run the third `cubrid-pr-flow` self-review round for [CUBRID/cubrid#8841](https://github.com/CUBRID/cubrid/pull/8841) at its new pinned head. The new head rebases the PR onto the current `develop`. The round checks two things:
- the rebased PR commits against the previously reviewed `ce4266f58f`, using the [minor-verification report](code-review-minor-verification.md) as the reference;
- the new `develop` commits for any interaction with the change.

**Result.**
- The rebase does not change the PR's code. The three PR commits differ from the previous snapshot only in context and comment lines merged next to CBRD-28377.
- None of the four new `develop` commits breaks a safety fact the PR relies on.
- The full OOS ctest set passes, 78/78. It now includes the tests that `develop` added.

| Item | Value |
|---|---|
| Verdict | `no-confirmed-findings` |
| Follow-up review required | **no** |
| Confirmed findings | P0 0, P1 0, P2 0, P3 0 |
| New non-blocking suggestions | none |

## Pinned snapshot

| Field | Value |
|---|---|
| base_sha = merge_base_sha | `26c69b7c6962fc56f69a7273a6b2fb225e1a030e` (`develop`, 4 commits after the previous base `7bfcaf7c8c`) |
| head_sha | `1544b4f40c469ec5580c92c155c93b8cfbfc1351` |
| Previous reviewed head | `ce4266f58fec17fd161ffa0e7dd5c23e3e75dcb6` (**not** an ancestor: rebase) |
| Full diff | `git diff 26c69b7c6962fc56f69a7273a6b2fb225e1a030e 1544b4f40c469ec5580c92c155c93b8cfbfc1351` |
| Full diff size | 6 files, +314/−63 |
| Full diff SHA-256 | `8f9d8f9f…e335` |
| Incremental check | `git range-diff 7bfcaf7c8c..ce4266f58f 26c69b7c69..1544b4f40c` |
| Snapshot date | 2026-12-01 |

## Rebase check (range-diff)

| Old commit | New commit | Difference |
|---|---|---|
| `959cd7b7ab` | `6f571d101d` | Context and comment only. |
| `847d89978c` | `2dc906bed1` | Context only, at the same comment. |
| `ce4266f58f` | `1544b4f40c` | Identical. |

`6f571d101d` sits next to the `oos_reclaim_defer_notification` that CBRD-28377 added. The `oos_rv_reclaim_on_postpone` header comment now joins the PR's text with CBRD-28377's sentence: "That includes a wait that timed out: unlike vacuum's notification consumer, a postpone has no later run to leave it to."

No code line of the PR changed.

## Interaction with the new `develop` commits

| Commit | What it changes | Interaction with this PR |
|---|---|---|
| CBRD-28377 (#8757) | Vacuum's `RVOOS_NOTIFY_VACUUM` consumer (`oos_reclaim_notified_chains`) defers a timed-out wait or a failed allocation to a later run of the log block (`oos_reclaim_error_is_transient`, `ER_VACUUM_OOS_RECLAIM_DEFERRED`). It also adds test fault injection in `oos_delete_chain`. | None harmful. The PR's path is `RVOOS_RECLAIM_POSTPONE` (`oos_rv_reclaim_on_postpone`). That path still stops the server on a timeout, which the merged comment states explicitly. The heap-only intent's header lookup error goes to `oos_reclaim_fail_stop` as before. The notification consumer already handled a NULL `oos_vfid`. |
| CBRD-28379 (#8753) | `pgbuf_latch_bcb_upon_fix` no longer sets `waiter_exists` for a refused conditional latch. An unlatch with no waiter left now places a void-zone BCB in an LRU list. | The new test detects its latch cycle with `pgbuf_has_any_waiters (data_page)`. The holder waits on that page with an unconditional fix, so `waiter_exists` is still set. The attempt-2 check also still holds: under `LK_ZERO_WAIT` the base header lookup is still refused at once. The test passed. |
| CBRD-28062 (#8632) | The OOS inline threshold is configurable through `oos_trigger_threshold`. System classes keep the automatic target. | It changes how often records go to OOS, not the reclaim path or the latch order. |
| CBRD-28404 (#8764) | The log writer keeps its concurrency slot while it waits for copylogdb. | It does not touch OOS or heap latches. |

The safety facts from the attempt-1 review (SF-1 to SF-7) rely on these points:
- postpones run only at commit with logging on;
- the heap header's `oos_vfid` is stable;
- no reader mishandles a NULL VFID;
- HA does not consume the record.

None of the new commits changes these points.

## Verification

| Check | Command | Exit | Result |
|---|---|---|---|
| Build | `just build-and-install` (preset `debug_gcc`, `UNIT_TEST_OOS=ON`), then `just install` | build 0, install 0 | No warnings in the changed files. The first install was deferred by a leftover `cub_master` from this review's previous ctest run, which was stopped by verified PID. |
| Full OOS ctest | `ctest --test-dir build_preset_debug_gcc -j 3` | 0 | **78/78 passed** in 251 s, with no leftover processes. |
| Static check | `cubrid-static-check --jobs 8 26c69b7c… 1544b4f4…` | 0 | No new cppcheck, clang-tidy or CPD findings. lizard reports `oos_rv_reclaim_on_postpone` CCN 13→17, below the threshold. |

The 78 tests include the PR's `test_oos_vacuum_server` latch-cycle test, `test_oos_eager_diagnostics` and `test_oos_sql_crash_recovery`. They also include the new `develop` test `test_pgbuf_conditional_latch_server`.

An earlier attempt of the full run was not a PR result. It used the stale install. When it was aborted, it left the scratch `oosconcurdb` database behind, so in the next run `oos_setup_concurrent_db` refused to recreate it. After `cubrid deletedb oosconcurdb` in the scratch registry, the concurrent tests passed 6/6, and the clean full run passed 78/78.

**Limits:**
- Only a debug build was run.
- The earlier rounds' limits still apply (see [attempt 1](code-review.md) and [attempt 2](code-review-attempt2.md)).

## Status of earlier suggestions

No suggestion is open beyond those the author declined in the cleanup round (N-3, the rest of N-4, and the optional parts of N-1 and N-5, recorded in the [minor-verification report](code-review-minor-verification.md)). They are not raised again.

## Coverage and budget

- **Coverage:** the coordinator did the range-diff, the interaction analysis of the four new `develop` commits, the build, the tests and the static check. No specialist agent was launched, because the rebase leaves the PR content unchanged.
- **Budget:** bounded mode, no hard cap. 0 reviewer agents. Coordinator usage was not measured.
