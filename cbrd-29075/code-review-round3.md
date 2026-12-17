# Code review round 3: CUBRID/cubrid#9314 (CBRD-29075), minor-cleanup verification at `fdad85247a`

Review goal: verify the Option-A minor cleanup of PR #9314. The question is whether the incremental engine diff `6ea522cb1a..fdad85247a` and the matching TC delta introduce any P0, P1 or P2 regression, and which earlier minor findings they close. Earlier rounds: [round 1](code-review.md) (full review, TC-1), [round 2](code-review-round2.md) (TC-1 resolved). Nothing else in the round-1 safety analysis changes. The engine changes outside the incremental diff are identical to the ones round 1 reviewed.

**Result: `no-confirmed-findings`.** The cleanup introduces no defect.

- **Closed:** all seven earlier minor items, M1 to M7. M6 is closed apart from the optional log line.
- **New:** two non-blocking notes, M8 and M9.
- **Blocking findings:** 0. **Follow-up review required: no.**

## Snapshot

| Item | Value |
|---|---|
| Engine PR | `CUBRID/cubrid` [#9314](https://github.com/CUBRID/cubrid/pull/9314), draft, author `vimkim` (self-review: summary comment only) |
| Base / head / merge base | `a121b471cc39812e3fa97768223e949a0306d9d5` / `fdad85247adaadaca0e1935d95ff1b6ab13425d3` / `a121b471cc39812e3fa97768223e949a0306d9d5` |
| Incremental diff | `git diff 6ea522cb1a8dc5c6b316dc0e762b588b9148c33c fdad85247adaadaca0e1935d95ff1b6ab13425d3`, one commit `fdad85247a`, 6 files, +71/−31. SHA-256 `2ee2480ac98274f795c28b3e30938c743b14c3f9ee3cb78f12adb5d87b148be1`. |
| Full PR diff | `git diff a121b471cc… fdad85247a…`, SHA-256 `8921f8144dc43ca6d7ab1993787e8eda3d96c3c61072a674f4e82fa544347c9f` |
| Shell TC PR | [cubrid-testcases-private-ex#5926](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/5926). Round 2 reviewed `5721d8806a`; this round reviews `b639672c3a8aeabdbab71ab2be5230a41923af79`, one commit, 3 files. |
| SQL TC PR | [cubrid-testcases#5179](https://github.com/CUBRID/cubrid-testcases/pull/5179) at `2e4e360672`, 0 changed files |
| Greptile | No review threads on the PR |

## What the incremental engine diff changes

1. **Shared startup rule** ([system_parameter.c:11120-11138](https://github.com/CUBRID/cubrid/blob/fdad85247adaadaca0e1935d95ff1b6ab13425d3/src/base/system_parameter.c#L11120-L11138)). `prm_tune_parameters ()` now calls `cubthread::tune_request_parameters ((size_t) system_cpu_count, CSS_MAX_CLIENT_COUNT, …)` and writes back only a value that changed. Before, it had its own copy of the rule. The include of `concurrency_slot.hpp` sits inside the existing `#if defined (SERVER_MODE)` include block.
2. **Daemon skips an unchanged pair** ([concurrency_slot.cpp:1046-1071](https://github.com/CUBRID/cubrid/blob/fdad85247adaadaca0e1935d95ff1b6ab13425d3/src/thread/concurrency_slot.cpp#L1046-L1071)). The daemon still writes the tuned values back to the parameters. It now calls `css_set_max_concurrency_and_workers` only when the tuned pair differs from `m_max_request_*`. The write-back now comes **before** the propagate (see M8).
3. **Asserts.** `css_init` asserts `max_request_concurrency >= system_core_count ()` and worker ≥ concurrency. `css_set_max_concurrency_and_workers` asserts concurrency ≥ the core count, in place of `> 0`.
4. **Tests.**
   - `test_request_parameters.cpp` checks each core's share explicitly and adds a client count other than 4000.
   - `test_system_parameter.cpp` adds a range test: 1 and 4000 are accepted, and 0, -1 and 4001 give `PRM_ERR_BAD_RANGE`, for both parameters.

## Regression checks

| Hypothesis | Disposition | Evidence |
|---|---|---|
| The shared rule changes startup results | **No.** The old startup logic was concurrency = max(c, cores), then worker = max(w, concurrency). The shared rule also raises the worker to the core count, which concurrency ≥ cores already implies, and caps both at 4000, which the prm range already enforces. The results are identical for every reachable input. | Coordinator probe through `sysprm_load_and_init` from the pinned-head `libcubrid.so`, on 8 cores (`taskset -c 0-7`): conf (1,1) → (8,8); conf worker=2 alone → (48,48); conf (79,5) → (79,79). Same results as round 1. The range is [1, 4000] for both parameters. |
| The removed fallback (set the worker to the core count if `prm_set` fails) matters | **No.** The tuned values are within [1, 4000], so `prm_set` cannot fail on range. | Source (L3) |
| The new include or call breaks a build variant, or trips `-Werror` in release | **No.** | `cmake --preset release_gcc` (RelWithDebInfo, `-Werror`), then `cmake --build … --target cubrid cubridsa cubridcs` succeeded (exit 0). `system_parameter.c` was compiled for all three libraries, and `server_support.c` and `concurrency_slot.cpp` for the server library. None of the 32 build warnings comes from a changed file. |
| The daemon skip leaves the pool stale | **No.** The pool's limits change only through this function. `m_max_request_*` start at the tuned startup values and change only together with the propagate, so a skip happens only when the pool already holds the tuned pair. | Source (L3) |
| The new asserts can fire | **Not on supported hardware.** Startup runs the shared rule before `css_init`, and the daemon tunes before it propagates. Only a host above 4000 cores, where the cap would leave concurrency below the core count, could fire them. That case is pre-existing and unreachable, and the pool already asserts `core_count <= 4000`. | Source (L3), round 1 S1–S3 |
| `size_t` and `int` conversions | **Safe.** Both values are ≥ 1 by range, and the tuned values are ≤ 4000 when written back through `"%d"`. | Source (L3) |
| Tests | **Pass.** | Debug unit-test build at `fdad85247a`: `test_system_parameter` passes 588 assertions in 25 test cases. `[request_parameters]` passes 7 cases / 401 assertions, and the new range test passes 1 case / 30 assertions. |

## Earlier minor findings

| ID | Status at `fdad85247a` / TC `b639672c3a` |
|---|---|
| M1: a repeated SET re-propagates and resets the elastic state | **Closed.** The daemon propagates only a changed pair. |
| M2: `shell_perf` comments say "the lowest value it accepts" | **Closed.** Both now say "the lowest value it uses (it raises a smaller value to C)". `shell_perf` has no rulebook of its own, and the checker skips the suite (2 warnings). A manual read shows the change is limited to the description blocks. |
| M3: the rule exists in two copies | **Closed.** Startup calls `tune_request_parameters`. |
| M4: no test of the range | **Closed.** `test_system_parameter.cpp` checks 1, 4000, 0, -1 and 4001 for both parameters. |
| M5: weak unit-test assertions | **Closed.** The per-core share is checked explicitly, the worker-floor case has a comment, and the client count is a parameter. |
| M6: optional asserts, and the silent raise | **Closed** for the asserts. The raise stays silent, consistent with the other tune blocks, and that is acceptable. |
| M7: the `=3` control passed before the daemon ran | **Closed.** After the `=3` SET, the TC now waits with `wait_until -i 0.2 30 eval '[ "$(cores_with_target 2)" -eq 1 ]'` for the split 2 and 1, which only the daemon's propagate produces, and gives it its own verdict. The TC PR records OK 20/20 on debug and on release, and 7 NOK without the fix, unchanged because the pre-fix server accepts 3. |

## New minor notes (non-blocking)

| ID | Kind | Note |
|---|---|---|
| M8 | suggestion | **The daemon now writes the parameter before it adjusts the pool.** [concurrency_slot.cpp:1058-1069](https://github.com/CUBRID/cubrid/blob/fdad85247adaadaca0e1935d95ff1b6ab13425d3/src/thread/concurrency_slot.cpp#L1058-L1069) runs `prm_set_integer_value` first and `css_set_max_concurrency_and_workers` second; the order used to be the reverse.<br>So when `;get` shows the raised value, the pool may not have applied it yet. Round 2's reasoning that a 2 seen through `;get` implies the pool holds 2 no longer holds strictly.<br>In `cbrd_29075` B, the non-waiting `check_two_cores "B"` right after `wait_param … 2` could in theory read the old split 2/1. The window is the time from the write to core 0's `m_max_concurrency` store, a few mutex acquisitions, against a `csql` process start, so a NOK is very unlikely.<br>Either restore propagate-then-write in the daemon, or poll the split in B with `wait_until` as the `=3` control now does. |
| M9 | note | **TC commit `b639672c3` mixes two kinds of change.** It revises `cbrd_29075` and also edits the comments of two existing `shell_perf` TCs, while its message names only `cbrd_29075` ("…and correct two comments"). The TC PR is squash-merged, and the policy says not to rewrite pushed `tc/pr-<N>` history, so no action is needed. Next time, name the changed TCs or use a separate `Revise testcase for …` commit. |

## TC checker output

```
$ cubrid-tc-rules-check --repo /home/vimkim/gh/cubrid-testcases/develop --pr 9314 --base origin/develop --fetch
cubrid-tc-rules-check origin/tc/pr-9314 (2e4e360672) vs origin/develop (merge-base a4ca714aa3)
PASS: 0 error(s), 0 warning(s), 0 waived, 0 TC file(s) checked, 0 skipped
Format only: label truth, the bug path, placement, and known wrong results need a reviewer.
exit=0

$ cubrid-tc-rules-check --repo /home/vimkim/gh/cubrid-testcases-private-ex/CBRD-29075 --pr 9314 --base origin/develop --fetch
cubrid-tc-rules-check origin/tc/pr-9314 (b639672c3a) vs origin/develop (merge-base 918bf363ba)
skipped: shell_perf/_06_issues/_26_2h/cbrd_28402/cases/cbrd_28402.sh: rules not implemented for this suite
skipped: shell_perf/_06_issues/_26_2h/cbrd_28867/cases/cbrd_28867.sh: rules not implemented for this suite
shell_perf/_06_issues/_26_2h/cbrd_28402/cases/cbrd_28402.sh [warning] rule=cubrid-tc-rules-check#rulebook-sync suite-unsupported: rules not implemented for this suite; review manually against its rulebook
shell_perf/_06_issues/_26_2h/cbrd_28867/cases/cbrd_28867.sh [warning] rule=cubrid-tc-rules-check#rulebook-sync suite-unsupported: rules not implemented for this suite; review manually against its rulebook
PASS: 0 error(s), 2 warning(s), 0 waived, 1 TC file(s) checked, 2 skipped
Format only: label truth, the bug path, placement, and known wrong results need a reviewer.
exit=0
```

## Coverage limits

- **No live server or TC run.** No live `cub_server` and no run of the TC were done in this round. The TC results come from the TC PR body (20/20 on debug and on release).
- **Container CPU limits** were not tested, as in the earlier rounds.
- **No reviewer agents.** The cleanup is small, and the coordinator reviewed it.
- **CI evidence** is outside this review. The new engine head and the new TC head both need the CI run that covers them for the final handoff.

## Verdict

- **Verdict:** `no-confirmed-findings`
- **Findings:** P0 0, P1 0, P2 0, P3 0
- **Blocking:** 0
- **Minor:** M8 (suggestion), M9 (note)
- **Follow-up review required:** no
