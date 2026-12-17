# Code review round 2: CUBRID/cubrid#9314 (CBRD-29075), TC delta after TC-1

Review goal: `cubrid-pr-flow` asked for the review of PR #9314 again at the same engine head. In the meantime the shell TC PR moved to a commit that addresses TC-1 from [round 1](code-review.md). This round reviews that TC delta and gives the verdict for the current snapshot. For the engine safety facts, the coverage table and the probes, see the [round 1 report](code-review.md) and its [coverage](code-review-coverage.md). They are unchanged, because the engine head is unchanged.

**Result: `no-confirmed-findings`.**

- **TC-1:** fixed. Scenario B now waits for the value that the slot daemon writes back, and checks it.
- **Engine:** no P0, P1 or P2 defect, as in round 1.
- **Minor:** two P3 items remain (M1, M2), plus non-blocking suggestions. One new suggestion is M7.
- **Blocking findings:** 0. **Follow-up review required: no.**

## Snapshot

| Item | Value |
|---|---|
| Engine PR | `CUBRID/cubrid` [#9314](https://github.com/CUBRID/cubrid/pull/9314), draft, author `vimkim` (self-review: summary comment only) |
| Base / head / merge base | `a121b471cc39812e3fa97768223e949a0306d9d5` / `6ea522cb1a8dc5c6b316dc0e762b588b9148c33c` / `a121b471cc39812e3fa97768223e949a0306d9d5`, all unchanged since round 1 |
| Engine patch SHA-256 | `72c0f74dea83d7f32c83513dac9bf8e4e091de9e4bc0c73fa1881b51ec6ce945` (unchanged) |
| Shell TC PR | [cubrid-testcases-private-ex#5926](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/5926). Round 1 reviewed `b7698c67e528588ff968a7871fbbf72bc6497fd2`; this round reviews `5721d8806a599fb893b9f8162996fca8183be6d0`. |
| TC delta | One commit, `5721d8806` "Revise testcase for cbrd_29075: check that a value set at run time takes effect". It changes one file, `shell/_06_issues/_26_2h/cbrd_29075/cases/cbrd_29075.sh`. |
| SQL TC PR | [cubrid-testcases#5179](https://github.com/CUBRID/cubrid-testcases/pull/5179) at `2e4e360672`, 0 changed files (unchanged) |

## TC-1: resolved

**Round 1 finding:** scenario B ran `SET SYSTEM PARAMETERS` with values below the core count, and only checked that each statement succeeded.

**What `5721d8806` adds:**

```bash
wait_param() {
    # eval runs inside wait_until, where $2 and $3 are its own arguments: pass the name and the value in variables
    wait_name=$2
    wait_value=$3
    if wait_until -i 0.2 30 eval '[ "$(param $wait_name)" = "$wait_value" ]'; then
        write_ok "$1: $2 becomes $3"
    else
        write_nok "$1: $2 does not become $3; $(tr '\n' ' ' < get.log)"
    fi
}
...
set_param "B" "max_request_concurrency=3" ok
wait_param "B" max_request_concurrency 3
set_param "B" "max_request_concurrency=1" ok
wait_param "B" max_request_concurrency 2
check_two_cores "B"
set_param "B" "max_request_worker=1" ok
wait_param "B" max_request_worker 2
```

**Each verdict against the engine, at the pinned head:**

| Step | Server state | Evidence |
|---|---|---|
| Start (A) | The server starts with `max_request_concurrency=2`. `max_request_worker` takes its server default, `CSS_MAX_CLIENT_COUNT` (4000), so `m_` = (2, 4000). | prm_Def default |
| `SET concurrency=3` | Stores 3, which is above the core count. The daemon sees 3 ≠ `m_`, and the tuned value is still 3. It propagates (3, 4000) and writes back 3. | `concurrency_slot.cpp:1048-1062` |
| `SET concurrency=1` | Stores 1. The daemon raises it to `max (1, 2)` = 2, propagates, and writes back 2. | Same lines |
| `wait_param … 2` | Passes only after the daemon's write-back. The daemon calls `css_set_max_concurrency_and_workers` (`:1058`) before `prm_set_integer_value` (`:1061`), so when `;get` shows 2, the pool already holds 2. | Ordering at those lines |
| `check_two_cores "B"` | Then reads target 1 on both cores. With 3 the targets would be 2 and 1, so this verdict separates the raise from the earlier state. | — |
| `SET worker=1` | The daemon raises the worker to `max (1, 2)` = 2, which is still ≥ concurrency 2, and writes back 2. | — |

**Without the fix:**

- Both SETs of 1 are refused (2 NOK).
- The concurrency stays 3, so `wait_param … 2` and `check_two_cores` fail.
- The worker stays 4000, so `wait_param … 2` fails.

That makes 3 more NOK. Scenarios C and D fail to start (2 NOK). The TC PR body records exactly this: 7 NOK on develop `5c72a93aee` debug, and OK 19/19 with the fix on debug and on release (14 verdicts before, plus 5).

**Rulebook checks of the new code:**

| Rule (`shell/rules/*.md`) | Result |
|---|---|
| Wait for a state with `wait_until` and a whole-second *wait limit*, with `-i` for a faster interval | OK: `wait_until -i 0.2 30`. Checked against upstream CTP `wait_until` (`CTP/shell/init_path/init.sh:134-149`): `-i` sets the `sleep` interval, and the limit is added to `$SECONDS`. |
| Wrap a condition with `$(...)` in `eval '...'` | OK. The command runs in the calling shell, so the globals `wait_name` and `wait_value` are visible. The comment explains why `$2` and `$3` cannot be used. |
| Pass `write_nok` a message that shows why | OK: the message includes the last `;get` output. |
| A multi-step sequence used more than once goes into a function | OK: `wait_param` is called three times. |
| After a parameter change, check that the new value took effect | **OK now.** Each `ok` SET of a value below the core count has a verdict on the raised value. |
| The description block states the premises, and the result before and after the fix | OK. The new text says that `;get` shows the value as set until the daemon runs, which matches round 1's S3. It also names the values left without the fix (3 and 4000). The sentence that pointed to the unit test is gone. |
| Commit message | `Revise testcase for …`. The TC is new in this PR, so `Add shell testcase for …` would also fit. This is not a breach. |

`cubrid-tc-rules-check` at the new heads:

```
$ cubrid-tc-rules-check --repo /home/vimkim/gh/cubrid-testcases/develop --pr 9314 --base origin/develop --fetch
cubrid-tc-rules-check origin/tc/pr-9314 (2e4e360672) vs origin/develop (merge-base a4ca714aa3)
PASS: 0 error(s), 0 warning(s), 0 waived, 0 TC file(s) checked, 0 skipped
Format only: label truth, the bug path, placement, and known wrong results need a reviewer.
exit=0

$ cubrid-tc-rules-check --repo /home/vimkim/gh/cubrid-testcases-private-ex/CBRD-29075 --pr 9314 --base origin/develop --fetch
cubrid-tc-rules-check origin/tc/pr-9314 (5721d8806a) vs origin/develop (merge-base 918bf363ba)
PASS: 0 error(s), 0 warning(s), 0 waived, 1 TC file(s) checked, 0 skipped
Format only: label truth, the bug path, placement, and known wrong results need a reviewer.
exit=0
```

## Minor findings (non-blocking)

M1 to M6 carry over from [round 1](code-review.md#minor-findings-non-blocking) unchanged.

- **M1 (P3):** a repeated SET of the same value below the core count re-applies the pool parameters, and resets the elastic pool's stall-expansion state each time.
- **M2 (P3):** the comments in `shell_perf` `cbrd_28402` and `cbrd_28867` still call the core count "the lowest value it accepts". The TC delta did not touch them.
- **M3 to M6:** suggestions. They cover the duplicated tuning rule, a missing unit test for the range, weak unit-test assertions, and optional asserts and logging.

New in this round:

| ID | Kind | Finding |
|---|---|---|
| M7 | suggestion | **The `=3` control step proves less than its comment says, and leaves a small timing window.**<br>`wait_param "B" max_request_concurrency 3` passes on the first `;get`, which returns the stored value before the daemon has run. The description says the value is "kept as 3", but the step does not show that the daemon applied it.<br>The next `SET … =1` can then land while the daemon is between its read (`concurrency_slot.cpp:1048`) and its write-back (`:1061`) of 3. In that case the pre-existing lost-update race (round 1, "Pre-existing behavior") overwrites the 1 with 3, `m_` becomes 3, and `wait_param … 2` times out with a NOK. The window is only microseconds on growth, and a `csql` process start comes in between, so the chance is very low. It would show as a rare NOK on a loaded pod.<br>A cheap fix makes the control real and closes the window: after the `=3` SET, wait until `SHOW JOB QUEUES` shows the targets 2 and 1, that is `cores_with_target 2` = 1. Only the daemon's propagate produces that state. |

## Verification in this round

| Check | Result |
|---|---|
| Engine PR base and head rechecked | Unchanged: `a121b471cc…` / `6ea522cb1a…` |
| TC delta read in full (`git diff b7698c67e5 5721d8806a`) | One file, as shown above |
| CTP `wait_until` contract | Read from upstream `CUBRID/cubrid-testtools` `CTP/shell/init_path/init.sh:134-149` |
| TC rules checker | PASS on both repos (above) |
| Engine checks | Reused from round 1 at the same engine head: unit test 7/51 and 24/208 pass; range and startup probes at L4; SQ1 answered by two reviewers |
| Live TC run | Not run by the reviewer. The author's TC PR reports 19/19 OK on debug and on release, and 7 NOK without the fix. |

No reviewer agents were launched in this round. The delta is one TC file, and the coordinator reviewed it.

## Verdict

- **Verdict:** `no-confirmed-findings`
- **Findings:** P0 0, P1 0, P2 0, P3 2 (M1, M2). Suggestions: M3 to M7.
- **Blocking:** 0
- **Follow-up review required:** no.
- **CI:** the TC push to `tc/pr-9314` makes any earlier CI run stale for the final handoff. The run that covers `5721d8806a` is what counts.
