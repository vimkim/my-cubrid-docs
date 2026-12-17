# Code review: CUBRID/cubrid#9314 (CBRD-29075): raise max_request_* to the core count

Review goal: find defects in PR #9314, "[CBRD-29075] Raise max_request_* to the core count when it is lower", at the pinned head, and review its linked TC PRs against the testcase rulebook. The PR changes two things:

- In the server build, the lower limit of `max_request_concurrency` and `max_request_worker` drops from the core count to 1.
- `prm_tune_parameters()` raises a `max_request_concurrency` below the core count to the core count.

The PR also extracts the run-time tuning rule of the slot daemon into `cubthread::tune_request_parameters()`.

**Result: `changes-required`.** The engine change has no confirmed defect. One P2 blocking finding is in the shell TC, and it is a rulebook breach.

- **TC-1:** scenario B runs `SET SYSTEM PARAMETERS 'max_request_concurrency=1'` and `'max_request_worker=1'`. It only checks that the statement succeeds, not that the value took effect. The behavior that the PR newly exposes at run time (the slot daemon raises the value to the core count) is therefore checked by nothing that CI runs.
- **Minor:** two P3 defects and four non-blocking suggestions are listed under [Minor findings](#minor-findings-non-blocking).
- **Follow-up review required: no.** No material risk is unresolved. After TC-1 is fixed, the new TC head needs only a delta check.

## Snapshot

| Item | Value |
|---|---|
| Repository | `CUBRID/cubrid`, PR [#9314](https://github.com/CUBRID/cubrid/pull/9314), draft, base `develop`, author `vimkim` (self-review: summary comment only, no formal review) |
| Base SHA | `a121b471cc39812e3fa97768223e949a0306d9d5` |
| Head SHA | `6ea522cb1a8dc5c6b316dc0e762b588b9148c33c` |
| Merge base | `a121b471cc39812e3fa97768223e949a0306d9d5` |
| Comparison | `git diff a121b471cc39812e3fa97768223e949a0306d9d5 6ea522cb1a8dc5c6b316dc0e762b588b9148c33c` |
| Patch SHA-256 | `72c0f74dea83d7f32c83513dac9bf8e4e091de9e4bc0c73fa1881b51ec6ce945` |
| Changed files | `src/base/system_parameter.c` (+11/−4), `src/thread/concurrency_slot.cpp` (+4/−7), `src/thread/concurrency_slot.hpp` (+10/−0), `unit_tests/system_parameter/CMakeLists.txt` (+1/−0), `unit_tests/system_parameter/test_request_parameters.cpp` (+128, new). No renames, deletions, submodule or binary changes. |
| Linked TC PRs | [cubrid-testcases#5179](https://github.com/CUBRID/cubrid-testcases/pull/5179) at `2e4e360672` (0 changed files); [cubrid-testcases-private-ex#5926](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/5926) at `b7698c67e528588ff968a7871fbbf72bc6497fd2` (adds `shell/_06_issues/_26_2h/cbrd_29075/cases/cbrd_29075.sh`) |
| Specification | JIRA CBRD-29075 (Correct Error): a `cubrid.conf` that worked on fewer cores must not stop the server on more cores. |

## What changed

1. **Lower limits** ([system_parameter.c:5395-5433](https://github.com/CUBRID/cubrid/blob/6ea522cb1a8dc5c6b316dc0e762b588b9148c33c/src/base/system_parameter.c#L5395-L5433)). In `SERVER_MODE`, both entries of `prm_Def` used `cubthread::system_core_count ()` as their lower limit. They now use 1, as the client and standalone builds already did. The upper limit stays `CSS_MAX_CLIENT_COUNT` (4000).
2. **Startup raise** ([system_parameter.c:11118-11124](https://github.com/CUBRID/cubrid/blob/6ea522cb1a8dc5c6b316dc0e762b588b9148c33c/src/base/system_parameter.c#L11118-L11124)). `prm_tune_parameters()` raises a `max_request_concurrency` below the core count to the core count. The existing block after it raises `max_request_worker` to at least the concurrency.
3. **Extracted rule** ([concurrency_slot.cpp:1033-1043](https://github.com/CUBRID/cubrid/blob/6ea522cb1a8dc5c6b316dc0e762b588b9148c33c/src/thread/concurrency_slot.cpp#L1033-L1043)). The member `concurrency_slot_daemon_task::tune_parameters` becomes the free function `cubthread::tune_request_parameters (core_count, max_client_count, ...)` with the same body. Its only caller passes `system_core_count ()` and `CSS_MAX_CLIENT_COUNT`.
4. **Unit test.** The new test `test_request_parameters.cpp` checks the extracted rule for core counts 1 to 80.

## Blocking findings

### TC-1 [P2]: scenario B of `cbrd_29075` does not check that the SET values took effect

- **Location:** [`shell/_06_issues/_26_2h/cbrd_29075/cases/cbrd_29075.sh:133-137`](https://github.com/CUBRID/cubrid-testcases-private-ex/blob/b7698c67e528588ff968a7871fbbf72bc6497fd2/shell/_06_issues/_26_2h/cbrd_29075/cases/cbrd_29075.sh#L133-L137) in `CUBRID/cubrid-testcases-private-ex#5926`, head `b7698c67e5`.
- **Rule broken:** `shell/rules/test-perspectives.md`, "Evidence in a verdict": *"After you change a parameter or a driver property, check that the new value took effect and that a verdict shows the difference it makes. A TC that still passes when the engine ignores the value misses the regression."*
- **What the TC does:**
  - `set_param "B" "max_request_concurrency=1" ok` and `set_param "B" "max_request_worker=1" ok` grep only for `Execute OK.`.
  - Nothing then reads `;get max_request_concurrency` or `SHOW JOB QUEUES`.
  - If the server accepted the value and then ignored it, or applied 1 instead of raising it to 2, scenario B would still pass.
- **Why the reason given in the TC PR does not hold:**
  - The description block (lines 21-22) and the TC PR body give the reason: the slot daemon applies the change within 50 ms, so the TC leaves the check to the engine unit test.
  - The rulebook's tool for waiting on a state is `wait_until` with a whole-second limit, plus `-i 0.2` to poll faster than once a second (`writing-rules.md`, "Waiting and processes"). The 50 ms delay is therefore no obstacle.
  - The unit test checks only the pure function `tune_request_parameters`. It does not check that the daemon reads the SET value, calls the function, and writes the raised value back (`concurrency_slot.cpp:1048-1062`).
  - No workflow in `.github/workflows` builds `UNIT_TESTS` or runs ctest, so CI never runs that unit test.
- **Why this matters for this PR:** before the PR, the lower limit kept every value below the core count out of the run-time path. This PR is the first to let such a value reach the slot daemon through `SET SYSTEM PARAMETERS`. The daemon's raise is now the only thing between that value and the per-core split in `worker_pool_elastic::adjust_runtime_parameter` ([thread_worker_pool_elastic.hpp:623-632](https://github.com/CUBRID/cubrid/blob/6ea522cb1a8dc5c6b316dc0e762b588b9148c33c/src/thread/thread_worker_pool_elastic.hpp#L623-L632)). There, a quotient of 0 gives a core no slot and trips `assert (max_concurrency > 0)` at line 1019.
- **Fix:** in scenario B, after each `ok` SET, add one verdict on the effect, reusing the TC's existing helpers. For example, after `max_request_concurrency=1`:

  ```bash
  wait_until -i 0.2 10 eval '[ "$(param max_request_concurrency)" = 2 ]' \
      && write_ok "B: max_request_concurrency=1 is raised to 2" \
      || write_nok "B: max_request_concurrency=1 is not raised to 2; $(tr '\n' ' ' < get.log)"
  check_two_cores "B"
  ```

  Add the same check for `max_request_worker=1`, expecting 2. Then update the description block and the "빠진 항목" line of the TC PR body. Run the TC again on debug and release builds, and record the new verdict count.
- **Evidence:** this is a rulebook breach, read from the TC text at the pinned TC head (L2). `cubrid-tc-rules-check` checks only the format and passes. The engine path the check would observe was confirmed at L3 by both reviewers. No live server run was done (see [Coverage limits](#coverage-limits)).

## Minor findings (non-blocking)

| ID | Kind | Finding |
|---|---|---|
| M1 | P3 | **A repeated SET of the same value below the core count re-applies the pool parameters.**<br>After `SET max_request_concurrency=1` on an 8-core server, the daemon raises the parameter to 8. A second `SET ... =1` makes the parameter differ from `m_max_request_concurrency` again ([concurrency_slot.cpp:1051](https://github.com/CUBRID/cubrid/blob/6ea522cb1a8dc5c6b316dc0e762b588b9148c33c/src/thread/concurrency_slot.cpp#L1051)), so the daemon propagates the same tuned pair again.<br>`worker_pool_elastic::adjust_runtime_parameter` then clears the stall and queue expansion requests and backoff counters (elastic.hpp:640-647), and `core_elastic::adjust_runtime_parameter` zeroes `m_stall_slot_count` and `m_worker_capacity_count` (elastic.hpp:1023-1024). Stall capacity added to break a stall is dropped until the next progress check adds it back.<br>The trigger is operator-driven and the effect is transient. A value below the concurrency re-SET for `max_request_worker` already did this before the PR; the PR widens it.<br>Fix direction: tune first, and skip the propagate when the tuned pair equals `m_`. |
| M2 | P3 | **`shell_perf` TC comments now state a false premise.**<br>`shell_perf/_06_issues/_26_2h/cbrd_28402/cases/cbrd_28402.sh:7` and `cbrd_28867/cases/cbrd_28867.sh:6` in `cubrid-testcases-private-ex` describe `max_request_concurrency=C` (the core count) as "the lowest value it accepts". After this PR, the server accepts 1 and raises it.<br>Both TCs still behave the same. Only the comment is wrong. Correct it in `tc/pr-9314` or in a follow-up. |
| M3 | suggestion | **The tuning rule now exists in two copies.** One copy is in `prm_tune_parameters` (startup, `system_parameter.c:11118-11134`) and the other in `tune_request_parameters` (run time). They agree today, but the unit test covers only the run-time copy. The startup raise, which is the fix the user sees, is covered only by the shell TC (scenarios C and D). Consider calling `cubthread::tune_request_parameters` from the `SERVER_MODE` block, or note that each copy must follow the other. |
| M4 | suggestion | **No unit test pins the new range.** Reverting either lower limit in `prm_Def` would leave every new unit test green. The existing `check_one` helper in `test_system_parameter.cpp` could assert that 1 is accepted and that 0, -1 and 4001 give `PRM_ERR_BAD_RANGE`. The shell TC checks 1 and 0 through `SET` (B) and through the conf (E), so this only adds a faster check. |
| M5 | suggestion | **Two assertions in `test_request_parameters.cpp` are weaker than they look.**<br>`tune (8, 8, 4)` passes with or without the worker floor `std::max (max_request_worker, core_count)`, because the worker ≥ concurrency rule already covers it.<br>`t.concurrency / cores >= 1` restates `concurrency >= cores`.<br>`max_client_count = 4000` is hard-coded. It matches `CSS_MAX_CLIENT_COUNT` today. |
| M6 | suggestion | **Optional hardening.** `css_init` and `css_set_max_concurrency_and_workers` assert only `> 0` and worker ≥ concurrency. An `assert (max_concurrency >= cubthread::system_core_count ())` would catch a future path that skips the tune. The raise is silent, which is consistent with `parallelism` and `max_connection_worker`; an `er_log_debug` line would help operators. |

## Safety facts and effects outside the diff

| # | Safety fact | Evidence | Level |
|---|---|---|---|
| S1 | The core count is one value for the life of the process. `system_core_count ()` returns `os::resources::cpu::effective ().adjusted_max`, which is built once in a function-local static (`resources.cpp:193-195`, `thread_worker_pool_impl.cpp:62-65`). The prm_Def default, `prm_tune_parameters` (`system_parameter.c:11103`), the pool (`server_support.c:667`) and the daemon (`concurrency_slot.cpp:1054`) therefore all see the same number. A later affinity or cgroup change cannot open a gap. | R1, R2 independently | L3 |
| S2 | Every server parameter load runs the tune before the pool reads the values. `prm_tune_parameters` is called only in `sysprm_load_and_init_internal` (`system_parameter.c:6939`). `network_sr.c:1294` loads, `boot_restart_server` loads again (`boot_sr.c:2060`), and then `css_init` (`network_sr.c:1342`) reads both parameters (`server_support.c:653-654`) and builds the daemon and the pool. Neither parameter is `PRM_RELOADABLE` or has a `force_value`. | R1, R2 independently | L3 |
| S3 | At run time, the slot daemon is the only reader of the parameter, and it raises the value before it propagates. `sprm_server_change_parameters` only range-checks and stores the value. The daemon tunes it (`concurrency_slot.cpp:1054`) before `css_set_max_concurrency_and_workers` (`:1058`). The pool's atomics never see a value below the core count. During one daemon tick (about 50 ms), `;get` can show the value as typed. | R1, R2 independently | L3 (not run live; this is what TC-1 asks the TC to observe) |
| S4 | The extraction changes no behavior. The function body is identical to the base member, and the arguments equal the old locals. No reference to `tune_parameters` remains. | R1, R2; diff against base | L2 |
| S5 | The new range is [1, 4000] for both parameters. 0 and -1 are refused, and so is 4001. | Coordinator probe at the pinned head: `sysprm_check_range` returns 16 (`PRM_ERR_BAD_RANGE`) for -1, 0, 4001 and 0 for 1 and 4000; `sysprm_get_range` gives min 1, max 4000 | L4 |
| S6 | The startup raise gives the intended values. On 8 cores (`taskset -c 0-7`): conf `(1, 1)` → `(8, 8)`; conf `(79, 5)` → `(79, 79)`; conf `max_request_worker=2` alone → `(48, 48)`, the default concurrency 8 × 6. | Coordinator probe: `sysprm_load_and_init` from a pinned-head `libcubrid.so` | L4 |
| S7 | No other consumer depended on the old lower limit. The client and standalone builds already had 1. The parameters are `PRM_FOR_SERVER` only. No SQL or shell TC expects `SET` below the core count to fail (`git grep` over the testcase repos). | R1, R2 | L2 |
| S8 | HA is not affected. `applylogdb`, `copylogdb` and `cub_master` are CS clients that skip server-only parameters at parse. The master heartbeat reload touches only reloadable parameters. The change writes no log record and changes no protocol. | R2, coordinator | L2 |

Pre-existing behavior, not attributed to this PR:

- **Lost update.** The daemon's read-tune-write-back in `check_and_propagate_parameters` can overwrite a concurrent `SET` that lands between its read (`:1048`) and its write (`:1061`). This existed before the PR for any value. Worth its own ticket.
- **Hosts above 4000 cores.** On a host with more than 4000 cores, the raise `prm_set` fails silently on the upper limit. Before the PR such a host could not set either parameter at all, and the pool asserts `core_count <= 4000` first. It is not reachable in practice.

## TC PR review

### `cubrid-tc-rules-check`

```
$ cubrid-tc-rules-check --repo /home/vimkim/gh/cubrid-testcases/develop --pr 9314 --base origin/develop --fetch
cubrid-tc-rules-check origin/tc/pr-9314 (2e4e360672) vs origin/develop (merge-base a4ca714aa3)
PASS: 0 error(s), 0 warning(s), 0 waived, 0 TC file(s) checked, 0 skipped
Format only: label truth, the bug path, placement, and known wrong results need a reviewer.
exit=0

$ cubrid-tc-rules-check --repo /home/vimkim/gh/cubrid-testcases-private-ex/CBRD-29075 --pr 9314 --base origin/develop --fetch
cubrid-tc-rules-check origin/tc/pr-9314 (b7698c67e5) vs origin/develop (merge-base 918bf363ba)
PASS: 0 error(s), 0 warning(s), 0 waived, 1 TC file(s) checked, 0 skipped
Format only: label truth, the bug path, placement, and known wrong results need a reviewer.
exit=0
```

### `CUBRID/cubrid-testcases#5179` (SQL)

The PR has 0 changed files, so there is nothing to review. Per policy it stays open until the final merge handoff.

### `CUBRID/cubrid-testcases-private-ex#5926` (shell), read against `AGENTS.md`, `shell/AGENTS.md`, `shell/rules/test-perspectives.md` and `shell/rules/writing-rules.md`

| Check | Result |
|---|---|
| Placement | OK. CBRD-29075 is a Correct Error issue, and the TC was written in 2026 H2, so it belongs in `shell/_06_issues/_26_2h/cbrd_29075/cases/cbrd_29075.sh`. The directory and script names match. |
| Shell TC rather than SQL TC | OK. The scenarios need server restarts with `cubrid.conf` changes. |
| File split | OK. One TC, one database, and one script. It is a flow TC, so its SQL is in heredocs and `-c`. It commits no answer file, and all verdicts are greps. |
| Description block and premises | OK, except that lines 21-22 state the premise TC-1 rejects. The block states the result before and after the fix. The TC checks the 2-core premise itself with `SHOW JOB QUEUES` (scenario A). |
| Bug path | OK for startup. Without the fix, scenarios C and D fail to start (`Value is out of range`) and B's SET of 1 is refused. The TC PR records this: 4 NOK on develop `5c72a93aee` debug, 14/14 OK with the fix on debug and release. C checks the raised value and two cores with a slot target of 1. **For run time, see TC-1.** |
| Labels and verdict texts | OK. Each `write_ok`/`write_nok` label names its scenario and matches what the command checks. I checked `cores_with_target` against `SHOW JOB QUEUES`: column 3 is `Num_request_concurrency_target` (`show_meta.c:568-576`). |
| Positive control and boundary values | OK. A (the core count) is the control. B and E cover 0. |
| Error checked by message | OK. B greps `Unknown system parameter or bad value.`, and E greps `Value is out of range` on the `max_request_concurrency` line. |
| Abort paths | OK. They run `write_nok`, `cleanup` (which calls `finish`) and `exit 1`. No `exit` at the normal end. |
| Environment | OK. The TC uses `cubrid_createdb` at 20M/20M and `change_db_parameter`. `taskset` picks the first 2 CPUs allowed to the script. There is no fixed port, no `/tmp`, no `pkill`, and stdin is `/dev/null`. |
| Commit message | OK: `Add shell testcase for …`. |
| Known wrong results | None. |
| Note | `cubrid master start` starts the master unpinned on purpose (description line 8), and cleanup leaves it running, as most TCs do. Not a breach. |

## Coverage and verification

Coverage table: [code-review-coverage.md](code-review-coverage.md).

Checks run by the coordinator at the pinned head:

| Check | Command | Result |
|---|---|---|
| Unit-test build | `cmake --preset debug_gcc -B <run>/build -DUNIT_TESTS=ON -DUNIT_TEST_SYSTEM_PARAMETER=ON`, then `cmake --build <run>/build --target test_system_parameter` | Passed (configure and build both exit 0) |
| ctest | `ctest -R test_system_parameter` | Passed (1/1) |
| New test cases | `test_system_parameter "[request_parameters]"` | Passed: 51 assertions in 7 test cases. The whole binary passes 208 assertions in 24 test cases. |
| Range and startup probe | R2's probe recompiled against the pinned-head `libcubrid.so`, run under `taskset -c 0-7` with confs `(1,1)`, `(worker=2)`, `(79,5)` | S5 and S6 above |
| TC rules checker | shown above | PASS, exit 0, on both repos |

Reviewer checks (not replayed by the coordinator):

- R2 ran GNU `indent` 2.2.11 and `astyle` on scratch copies of the four touched source files: zero diff.
- R2's syntax-only compile of the new test with `-O2 -DNDEBUG -Werror -Wall -Wextra` was clean.

### Coverage limits

- **No live server run.** No `cub_server` was started for this review. The run-time path (SET → daemon raise → pool) is covered at L3 only, by both reviewers independently. TC-1 asks the TC to cover it.
- **No release build of this checkout.** It was not built in release mode. The PR body reports a release run of the TC (14/14 OK).
- **Container CPU limits not tested.** Only `taskset` was used, as in the PR.
- **Unit tests never gate CI.** No CI workflow runs unit tests, so the new unit test gates nothing automatically.
- **CI status out of scope.** CI results are not part of this review.

### Shared question

**SQ1:** "Is there any path, at startup or at run time, where a value below the core count reaches a consumer before it is raised?"

R1 (opus) and R2 (sonnet) answered it independently. Both answered **no**, with the same supporting facts S1 to S3. They also independently found the same hosts-above-4000-cores edge, which is pre-existing and unreachable.

## Dropped and downgraded candidates

| Reviewer | Candidate | Disposition |
|---|---|---|
| R2 | F1, proposed as P2: the primary change has no regression test | Downgraded to suggestion M4. A missing test is missing evidence, not a defect. The shell TC covers the range (B, E) and the startup raise (C, D). |
| R2 | F2, F3: test strength | Merged into M5 |
| R2, R1 | F4: hosts above 4000 cores | Pre-existing, not reachable. Recorded under the safety facts. |
| R2, R1 | F5, F6, and R1 F3: hardening, silent raise, missing range test | Merged into M4 and M6 |
| R1 | F1: re-propagation on a repeated SET | Accepted as M1 (P3). Confirmed from source (L3). |
| R1 | F2: duplicated rule | Accepted as M3 |
| R1, R2 | Lost-update race in the daemon | Pre-existing. Recorded, not attributed. |

## Budget accounting

- **Mode:** bounded default. No explicit limit was given, and no hard cap was enforced.
- **Agents:** 2 reviewer agents and the coordinator.
  - R1 (opus), systems and concurrency: about 110k tokens, 44 tool calls, about 5 minutes.
  - R2 (sonnet), consumer and ordering challenger: about 210k tokens, 88 tool calls, about 11 minutes.
- **Coordinator usage:** not measured.
- **Retries:** none.
- **Not applicable:** storage, recovery and HA roles. The change writes no page, log or replication record (see S8).

## Verdict

- **Verdict:** `changes-required`
- **Findings:** P0 0, P1 0, P2 1 (TC-1), P3 2 (M1, M2), plus 4 non-blocking suggestions (M3 to M6)
- **Blocking:** 1
- **Follow-up review required:** no. After TC-1 is fixed, check only the new `tc/pr-9314` head of `cubrid-testcases-private-ex`. It also needs a new CI run, because a push to `tc/pr-9314` makes earlier CI evidence stale.
