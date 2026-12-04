# CBRD-28550 CI analysis: PR #8889, run 46935939492 (head 5ce783e7e6)

## Summary

- **Result:** `test_shell` has 4 failures. None of them is caused by the PR. Every other suite passes: `build (debug)`, `build (release)`, `test_medium`, `test_sql` and `test_sql_by_cci`.
- **`cbrd_26860.sh`** (flagged `likely_new` by `cubrid-tc-health`): the server asserted on an unknown PL callback code. This is the symptom of the request-ID collision that CBRD-26860 addresses, and the case has a record of instability. The PR's code does not run in this test. PR relation: unlikely. Confidence: medium-high.
- **The other 3 failures** are a testcase that fails on every branch, a flaky testcase and a known rule. See the inventory below.
- **Limit:** the `test_sql` bundle failed the collector integrity check (shard 01 JUnit omits 19 passing PL/CSQL cases). The same omission occurs on `develop`. The `test_sql` commit status is SUCCESS.
- **Next action:** the self-review gate passed for this head. The Draft -> Open step needs a decision by the user (see "Draft -> Open readiness").

## CI snapshot

| Suite | State | Counts |
| --- | --- | --- |
| build (debug), build (release) | success | - |
| `test_medium` | success | validated |
| `test_sql` | success | collector integrity error (pre-existing, also on `develop`) |
| `test_sql_by_cci` | success | validated |
| `test_shell` | failure | 3767 tests: 3733 passed, 3 failures, 1 error, 30 skipped |

Run: https://github.com/CUBRID/cubrid/actions/runs/46935939492. Collector `cubrid-ci 0.2.0`. Private testcase branch `tc/pr-8889` was synced with `develop` before the run.

## Failure inventory

| Testcase | Observed | Evidence | PR relation |
| --- | --- | --- | --- |
| `shell/_06_issues/_26_1h/cbrd_26860/cases/cbrd_26860.sh` | error: `cub_server` core, `assert (false)` at `src/sp/pl_executor.cpp:614` | see below | unlikely (medium-high) |
| `shell/_06_issues/_26_2h/cbrd_27139/cases/cbrd_27139.sh` | gdb finds no `qo_plan_cmp` | `cubrid-tc-health`: 120 failures, 0 passes, 60 PRs | unlikely (high) |
| `shell/_40_guava/cbrd_26403/cases/cbrd_26403.sh` | cost/count check | `cubrid-tc-health`: 46 failures on 32 PRs, 10 flaky groups | unlikely (high) |
| `shell/_40_guava/cbrd_28270/cases/cbrd_28270.sh` | connection-worker check | `cubrid-tcr` rule `cbrd-28580-cbrd28270-s2-never-uneven` (verdict `unknown`, signature added); 111 failures on 70 PRs | unlikely (high) |

## cbrd_26860

Observed:

- Stack: `spl_call` -> `cubpl::executor::execute` -> `response_invoke_command` -> `response_callback_command`. The `switch` on the callback code reached its `default:` branch, which is `assert (false)`. `csql` then reported "Server no longer responding".
- The testcase targets CBRD-26860: a server request ID that coincides with the request ID of a nested PL/CSQL method call makes the server read a reply as a method callback. The test runs 300K nested PL/CSQL calls to make the request-ID counter wrap about 4.5 times. A misread reply gives an unknown callback code, which is this assert.
- Testcase history: added by CBRD-26860 (#3489), moved to the unstable set by CUBRIDQA-1412 (2026-07-13), moved back by CUBRIDQA-1136 (2026-10-16) because it passed in CI.
- Chronicle has earlier failures on engine `5566537938` (`tc/pr-7834`) and `5aab0d7684` (`tc/pr-7566`). Their failure text is not indexed, so the symptom match is unverified.
- `cubrid-tc-health` reports `likely_new` from its window that starts on 2026-11-23: 1 failure (this run), 1567 passes.

Why the PR code does not take part:

- The PR changes `heap_record_replace_oos_oids` (OOS expansion) and the size of a grown copy area after `S_DOESNT_FIT` in `xlocator_fetch`, `xlocator_fetch_lockset` and `xlocator_fetch_lockhint_classes`.
- The test table holds `INT` rows and the functions are short, so no record has OOS values: the expansion returns before the changed code. No fetched object exceeds one copy area, so the grown-area sizing does not run.
- The crash is in the protocol between `cub_server` and the PL server (request and callback IDs), which the PR does not change.

Inference: a recurrence of the CBRD-26860 request-ID race, which is timing dependent. Falsifier: the case fails repeatedly on this head and passes on its merge base `09a34bf50c` under the same conditions. Next action: no PR change; if it recurs on other PRs, report it against CBRD-26860 (or a new issue) with this stack.

## Draft -> Open readiness

| Condition | State |
| --- | --- |
| Self-review gate for head `5ce783e7e6` | passed (`passed_with_minors`, `no-confirmed-findings`, blocking 0), attempt 2 |
| Unresolved review threads | none |
| Greptile | `timeout` in `cubrid-pr-flow` state |
| `/run all` on the same head | completed; only `test_shell` red, all 4 failures PR-unrelated per this analysis |
| `cubrid-pr-flow` run record | `ci_request_id: null`, `ci_state: pending`, `analyze_state: none`, `pr_opened: 0` |

The CI run was triggered outside `cubrid-pr-flow` (the head was registered with `start --skip-ci` to avoid a second `/run`), so the flow does not link `cubrid-ci-watch` request 185 and its AND-join will not fire by itself. Both gate inputs hold on evidence. The Draft -> Open step (`gh pr ready`) needs explicit user approval.

## Recorded in `cubrid-tcr`

- `check --ci-attempt --record` on the shell attempt: 3 `no_match` (`added`/`no_single_match`), 1 `unknown` (rule `cbrd-28580-cbrd28270-s2-never-uneven`, signature added).
- Note on `cbrd_26860.sh` with the stack, the CBRD-26860 link and the unstable-set history.
- No rule proposed.
