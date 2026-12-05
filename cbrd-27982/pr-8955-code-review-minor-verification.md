# Minor-fix verification: CUBRID/cubrid#8955 (CBRD-27982) at `d18c8250ac`

Review goal: verify the minor-cleanup commit after the [round-3 review](pr-8955-code-review-round3.md) of `7b96e2dfe8`. Confirm that it fixes the non-blocking notes R1 and R2 and adds no P0, P1, or P2 regression.

**Result: no confirmed defect, and R1 and R2 are fixed.**

- The commit changes only the regression test, by +11 −3 lines.
- Both fixes were checked at run time in a disposable probe:
  - **R1:** a fatal failure injected into `update_row_to_new_oos ()` now ends the test. The scope guard aborts T, and a later vacuum-draining test in the same process passes.
  - **R2:** with the fix reverted, the test reports only the two meaningful failures. The misleading "not reused after T ended" failure is gone.
- The unmodified test passes 3/3 at the head.

| Item | Value |
|---|---|
| Verdict | `no-confirmed-findings` |
| Follow-up review required | **no** |
| Findings | P0 0, P1 0, P2 0, P3 0. Two items carry over: N3 and pre-existing E1. |
| Repository / PR | [CUBRID/cubrid#8955](https://github.com/CUBRID/cubrid/pull/8955), draft, base `develop` |
| Base (`develop`) | `7c02f03bcbb62165edde8970b5f4dce16ea41f6a` |
| Head | `d18c8250ac60222a83442c0bd021f08007cc1573` |
| Merge base | `7c02f03bcbb62165edde8970b5f4dce16ea41f6a` |
| Previous reviewed head | `7b96e2dfe85c57514dadd4fb0b96dacae5290881` ([round-3 report](pr-8955-code-review-round3.md)) |
| Incremental comparison | `git diff 7b96e2dfe85c57514dadd4fb0b96dacae5290881 d18c8250ac60222a83442c0bd021f08007cc1573`: 1 file, +11 −3, a fast-forward from round 3 (SHA-256 `f8f25a43730fa91cee64baa6420c727b813261dd8bf1a666f909da04bc75c02d`, [incremental.diff](pr-8955-review-minor-evidence/incremental.diff)) |
| Full comparison | `git diff 7c02f03bcbb62165edde8970b5f4dce16ea41f6a d18c8250ac60222a83442c0bd021f08007cc1573`: 3 files, +187 −7 (SHA-256 `53879081e1062ecf0a712e97ae98fac7b57ff0a09372dcab9add248b1fefc559`) |
| Snapshot | 2026-12-05. The head and base were rechecked and unchanged before publication. |
| Linked TC PRs | [cubrid-testcases#4733](https://github.com/CUBRID/cubrid-testcases/pull/4733) and cubrid-testcases-private-ex#5462. Both still have 0 changed files and the same heads as in round 3. |

## The delta

Commit `d18c8250ac`, "End the reused-heap test cleanly on a helper failure or a reused dropped file", changes only [`unit_tests/oos/test_oos_real_vacuum_server.cpp`](https://github.com/CUBRID/cubrid/blob/d18c8250ac60222a83442c0bd021f08007cc1573/unit_tests/oos/test_oos_real_vacuum_server.cpp#L964-L1007):

- `insert_row_with_oos (...)` (line 967) and T's `update_row_to_new_oos (...)` (line 974) are now wrapped in `ASSERT_NO_FATAL_FAILURE`. A fatal failure inside either helper now ends the test before `logtb_release_tran_index` and `t_released = true`, so the scope guard aborts and releases T.
- After the expectations at lines 980-984, `if (reused_while_t_active) return;` (line 986) skips the after-T reuse check. That check cannot pass once the dropped file is already in use.

The production code (`file_manager.c`) and the test registration (`CMakeLists.txt`) are unchanged.

## Prior notes: status at `d18c8250ac`

| Item | Status | Evidence |
|---|---|---|
| R1: a fatal failure in `update_row_to_new_oos ()` skipped the guard's `log_abort` | **Fixed** | Probe (injected failure), level 4 |
| R2: a misleading second failure at the after-T reuse check in the regression case | **Fixed** | Probe (fix reverted), level 4 |
| N3: the test file needs open PR #8895 to compile | Unchanged. #8895 is still OPEN, and the replay again needed its test-only commit `59128a630c`. | Build |
| E1 (pre-existing): `file_create ()` VFID reuse checks only the creator's MVCCID | Unchanged and outside the PR's scope. A separate JIRA issue is still recommended. | Round 1 |

## Regression check of the delta

| Possible regression | Finding | Level |
|---|---|---|
| The early `return` skips cleanup | No. The guard still runs: it destroys the new heaps, including the fixture's own heap after the swap. `TearDown` destroys `hfid`, which is the reused dropped file. Nothing is destroyed twice. The probe's following test passed after this path ran. | 3-4 |
| A fatal helper failure leaves the current transaction index at `t_idx` | Harmless. The guard sets `t_idx`, aborts and releases it, and restores `worker_idx` before destroying heaps, and `TearDown` runs after it. | 3-4 |
| A failure after the helper's commit (in `close_log_block_containing`) makes the guard abort a committed T | Harmless. `log_abort ()` returns early for a transaction that is not active (`log_manager.c`, the `!LOG_ISTRAN_ACTIVE (tdes)` check). | 2 |
| The early return hides a real failure | No. `EXPECT_TRUE (wait_for_vacuum ...)` and `EXPECT_FALSE (reused_while_t_active)` have already recorded the regression before the return. | 4 |
| The regression test still detects the bug | Yes. With the fix reverted, the test fails on the vacuum skip and on `reused_while_t_active` (probe run). | 4 |

## Confirmed findings

None.

## Verification

All runs used a throwaway worktree: head `d18c8250ac`, plus the test-only commit `59128a630c` from #8895, built as debug_gcc with a scratch install and a scratch `CUBRID_DATABASES`.

[probe-r1-r2.diff](pr-8955-review-minor-evidence/probe-r1-r2.diff) is a disposable probe. It changes three things:

- It sets gtest `break_on_failure` to false. `main` forces it to true, which would stop the process at the first failure.
- It injects `FAIL ()` at the start of `update_row_to_new_oos ()` when `PROBE_R1` is set.
- It runs `OosRealVacuum.MultiVersionForwardChainDrains` right after the reviewed test in the same process. That test needs vacuum to drain, so it would stall if T were left active.

| Check | Source change | Result | Artifact |
|---|---|---|---|
| `ctest -R '^test_oos_real_vacuum_reused_heap$' --repeat until-fail:3` | none | **Passed 3/3** (1.4-2.4 s) | [ctest-head.txt](pr-8955-review-minor-evidence/ctest-head.txt) |
| Probe, no injection | probe only | Both tests passed | [ctest-probe-noinject.txt](pr-8955-review-minor-evidence/ctest-probe-noinject.txt) |
| Probe, `PROBE_R1=1` (R1) | probe only | The reviewed test failed only at the injected `FAIL` (probe line 457) and at its `ASSERT_NO_FATAL_FAILURE` (probe line 978, head line 974). It then ended without waiting on vacuum (29 ms). **`MultiVersionForwardChainDrains` passed next** (131 ms), so the guard aborted and released T. | [ctest-probe-r1-inject.txt](pr-8955-review-minor-evidence/ctest-probe-r1-inject.txt) |
| Probe with `file_manager.c` reverted to the base (R2 and detection) | probe + fix hunk reverted | Two failures were reported: `vacuum skipped the chain ... which reuses the dropped file` (probe line 984) and `a new heap reused the dropped heap file while T ... was active` (probe line 988). The "not reused after T ended" failure **was not reported**. The next test passed. | [ctest-probe-reverted.txt](pr-8955-review-minor-evidence/ctest-probe-reverted.txt) |
| `cubrid-tc-rules-check --repo <cubrid-testcases> --pr 8955 --base origin/develop --fetch` | `origin/tc/pr-8955` `72c1145de5` vs `origin/develop` | exit 0, `PASS: 0 error(s), 0 warning(s), 0 waived, 0 TC file(s) checked, 0 skipped` | [tc-rules-check.txt](pr-8955-review-minor-evidence/tc-rules-check.txt) |
| Same checker on a cubrid-testcases-private-ex checkout | `origin/tc/pr-8955` `c42c4ad2d5` vs `origin/develop` | exit 0, `PASS` with 1 checker warning: the shell repository has no `sql/rules/writing-rules.md`. This is about which rulebook the checker reads, not a TC breach. | [tc-rules-check-private-ex.txt](pr-8955-review-minor-evidence/tc-rules-check-private-ex.txt) |
| GitHub checks on the head (snapshot) | head `d18c8250ac` | `code-style`, `pr-style`, `license`, and `memory-monitor-check` passed. `cppcheck`, Greptile, and the gha-ci builds and suites were pending. `Check TC PRs` failed because the draft TC PRs are open, which is expected until the final merge handoff. | `gh pr checks` |

Not run: a contrast run of the round-3 test code under the R1 injection. Round 2 established the earlier gap from source, and this round needs only the fixed behavior.

## Linked TC PR review

| Repository | TC PR | Head | Changed files | Rulebook result |
|---|---|---|---|---|
| CUBRID/cubrid-testcases | #4733 (draft, base `develop`) | `72c1145de5`, unchanged since round 3 | 0 | `sql/AGENTS.md` and `sql/rules/*.md` were last changed on 2026-11-16 (`ebe52dcbb`), before round 3 read them, so that reading still applies. With 0 changed files, there is no label, Coverage line, placement, or known wrong result to judge. |
| CUBRID/cubrid-testcases-private-ex | #5462 (draft, base `develop`) | `c42c4ad2d5`, unchanged since round 3 | 0 | `shell/AGENTS.md` and `shell/rules/*.md` were last changed on 2026-11-16 (`ddc1e61bb`). No shell TC changed. |

The owner's personal policy keeps both TC PRs open until `/cubrid-pr-merge`, and it takes precedence over the rulebooks' advice to close an unchanged draft TC PR. Rulebook breaches: none.

## Coverage

| Scope | Owner | Evidence | Result |
|---|---|---|---|
| Test delta (lines 964-990) | Coordinator | Source, level 3; probe runs, level 4 | R1 and R2 fixed, no regression |
| Production code | Rounds 1-3 | Unchanged | No defect |
| TC PRs | Coordinator | Checker, level 4; rulebook dates checked | No changes, no breach |

Reviewer agents: none. An 11-line test-only change is within the coordinator's direct check, and its two claims were each tested at run time.

## Budget

- **Mode:** bounded, with no user-supplied absolute budget and no hard cap enforced.
- **Agents:** none.
- **Coordinator:** one debug build and four incremental rebuilds. One rebuild had only half the probe applied, and one failed on the OOS 60-second TIMEOUT cap; the probe was fixed both times. Six ctest runs: the two runs against the half-built probe were discarded, and the reported results come from rebuilt binaries. Two checker runs.

## Publication notes

- The author is the authenticated account (`vimkim`), so no formal GitHub approval was submitted.
- The earlier round reports stay unchanged as the record of their heads.
