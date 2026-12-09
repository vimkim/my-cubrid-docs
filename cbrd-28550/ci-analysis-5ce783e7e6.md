# CBRD-28550 CI analysis: PR #8889, run 46935939492 (head 5ce783e7e6)

This file holds the 2026-12-09 rerun result, the 2026-12-08 update for run 46935939492, and the 2026-12-04 analysis (unchanged), newest first.

## 2026-12-09 update: `/run rerun` result and force-merge readiness

- **Operation:** `/run rerun 46935939492` was posted with user approval ([comment](https://github.com/CUBRID/cubrid/pull/8889#issuecomment-7541282766), 2026-12-09T05:21:34Z). New run: [48235412276](https://github.com/CUBRID/cubrid/actions/runs/48235412276). Engine head `5ce783e7e6` and testcase SHA `90fa8cdeb3` (`tc/pr-8889`) are the same as in the source run. Builds were reused. `test_sql`, `test_medium`, and `test_sql_by_cci` carried forward `pass`.
- **Testcase baseline:** `cubrid-pr-tc-base-check` reported `tc/pr-8889` as stale against the current `develop` in both testcase repositories, because `develop` moved after the source run. The rerun deliberately used the unchanged snapshot. `cbrd_26860` did not change on `develop` after the `tc/pr-8889` base.
- **`test_shell` rerun (verified bundle, 1 `cubrid-arc-light` shard, 4 cases):**

| Testcase | Rerun result | Classification after the rerun |
|---|---|---|
| `shell/_06_issues/_26_1h/cbrd_26860/cases/cbrd_26860.sh` | **pass** (238 s) | no longer failing |
| `shell/_40_guava/cbrd_28270/cases/cbrd_28270.sh` | pass (527 s) | no longer failing |
| `shell/_06_issues/_26_2h/cbrd_27139/cases/cbrd_27139.sh` | failure | `known_blocker` (CBRD-28579) |
| `shell/_40_guava/cbrd_26403/cases/cbrd_26403.sh` | failure | `flaky` (CBRD-28419) |

- **Interpretation:** The `pl_executor.cpp:614` assert did not recur on the same head and testcase SHA. This agrees with the 2026-12-08 verdict (rare intermittent PL callback protocol failure, PR relation unlikely). One pass cannot exclude a low-rate PR effect. The open unknown in the 2026-12-08 section (whether PL catalog rows reach the changed OOS or copyarea path) stays open.
- **Gates after `cubrid-tcc sync-data` and `cubrid-tc-health refresh`:** `cubrid-tc-health pr 8889` reports `force_merge_eligible: true`, recommended action `FORCE_MERGE` (1 `known_blocker`, 1 `flaky`, 0 `likely_new`). `pr-final-merge-handoff force-merge-plan --pr 8889` reports `ready: true` with no blockers. Engine approval: hornetmj (PASS). Both TC PRs have 0 changed files.
- **Recommendation (not executed):** Run `/cubrid-pr-merge 8889`.
- **Records:** `cubrid-tcr` note on `cbrd_26860` (rerun pass). work-tracker #1229.

## 2026-12-08 update: exact merge-base comparison and force-merge decision

Analysis date: 2026-12-08 21:57 KST. Requested by Herdr Commander (Space `ci-analyze-8837-8889`): find the cause of the `likely_new` shell failure `cbrd_26860.sh` and decide whether a force merge is safe.

### Result

- **`cbrd_26860.sh` is not a PR regression.** It is a pre-existing, timing-dependent defect in the protocol between `cub_server` and the PL server. `cub_server` hit `assert (false)` in the `default:` branch of `cubpl::executor::response_callback_command` (`src/sp/pl_executor.cpp:614` at `5ce783e7e6`). An unknown PL callback code reached the server during 300K nested PL/CSQL calls. The PR changes OOS record expansion and the size of a grown fetch area. It does not change the PL request/callback protocol. The exact merge base `09a34bf50c` passed this case, but one pass does not show a regression for a race that fails in fewer than 1 of 500 runs. PR relation: **unlikely**. Confidence: **medium-high** (unchanged from 2026-12-04).
- New since 2026-12-04: the earlier Chronicle failures of this case (PR #7834, PR #7566) were **hangs** (` : NOK timeout` + `NOK blank result`), not this assert. This run is the first indexed occurrence of the assert shape. CBRD-26860 (request-ID collision) is **Closed/Fixed** (guava, 11.4 Patch 5 hotfix-1). No CBRD issue covers the assert. The possibly related open issue is CBRD-28558 (Confirmed: per-row stored function callbacks pile up on the client, and a large query loses its connection).
- `cbrd_26403.sh` (`additional_on_head`) is a Strict Flaky testcase (`cubrid-tc-health`: 10 mixed groups, 45 failures / 1857 passes, 32 PRs, CBRD-28419). `cbrd_27139` and `cbrd_28270` are `also_observed_on_base` and `known_blocker`.
- **Force merge is not possible now.** `pr-final-merge-handoff force-merge-plan --pr 8889` has one blocker: `likely_new failure(s) cannot be force-merged: cbrd_26860.sh`. The engine reviewer gate passes (hornetmj APPROVED). Both TC PRs change 0 files (action `close`).
- **Next action:** rerun the failed shell cases with `/run rerun 46935939492` through `cubrid-ci-trigger`. A pass of `cbrd_26860.sh` on the same head also tests the falsifier below. When only `known_blocker`/flaky failures remain, run `/cubrid-pr-merge 8889`. A code change is not needed. Separately, decide whether to file a CBRD issue for the PL callback assert (new-bug candidate). No `/run` or comment was posted by this analysis.

### Scope and evidence

| Item | Value |
|---|---|
| Head | `5ce783e7e6879cba73c064c122ae27ccca658ec6`, run [46935939492](https://github.com/CUBRID/cubrid/actions/runs/46935939492) attempt 1 |
| Requested suites | `test_shell` only. The default 4-suite collection again failed `test_sql` (immutable-evidence mismatch on `test_sql/raw/github/collect.log`, collect exit 4, `report_mode: warning`). `gha-ci: test_sql` is SUCCESS. |
| Collector | `cubrid-ci 0.2.0 (16d01291fab2, release)`. Shell-only collect exit 0, verify exit 0, `report_mode: full`, `comparison_scope: validated_cases_only` |
| Head observation | `pr-8889/5ce783e7e6.../observations/20261208T124639.943123705Z-3908533-0` |
| Exact merge base | `09a34bf50ca317cba348ee11144a18094b6ddddf` (= `develop` tip at selection), run [46915159131](https://github.com/CUBRID/cubrid/actions/runs/46915159131) attempt 1, `baseline: validated_exact`, observation `commits/09a34bf50c.../observations/20261208T124717.509500929Z-3910068-0` |
| Testcase revisions | head: private-ex `90fa8cdeb3` (`tc/pr-8889`); base: `0c6a7c0450` (`develop`). `shell/_06_issues/_26_1h/cbrd_26860/` is identical in both revisions. |

| Suite | Head counts | Base counts |
|---|---|---|
| `test_shell` | 3767 tests: 3733 passed, 3 failures, 1 error, 30 skipped | 3767 tests: 3735 passed, 2 failures, 0 errors, 30 skipped |

### Failure inventory (`test_shell`)

| Testcase | Shard | Result | Baseline | tc-health (cached 2026-12-08T12:56Z) | tcr verdict | PR relation | Confidence |
|---|---|---|---|---|---|---|---|
| `shell/_06_issues/_26_1h/cbrd_26860/cases/cbrd_26860.sh` | 38 | error (core, assert) | `additional_on_head` | `likely_new` | `no_match` (signature added) | unlikely | medium-high |
| `shell/_40_guava/cbrd_26403/cases/cbrd_26403.sh` | 43 | failure (`s_iscan` cost 1006/1007) | `additional_on_head` | `flaky` (strict) | `no_match` (signature `cbrd26403-s-iscan-cost-1006`) | unlikely | high |
| `shell/_06_issues/_26_2h/cbrd_27139/cases/cbrd_27139.sh` | — | failure | `also_observed_on_base` | `known_blocker` (CBRD-28579) | `known` | unlikely | high |
| `shell/_40_guava/cbrd_28270/cases/cbrd_28270.sh` | — | failure | `also_observed_on_base` | `known_blocker` (CBRD-28580) | `unknown` (fix presence unknown) | unlikely | high |

Reconciliation: head 4 = shared 2 + additional 2 + uncomparable 0. Base-only: 0.

### `cbrd_26860.sh`: what changed in the evidence

Observed:

- Head message: `cbrd_26860-1 : NOK rc=1 | ... ERROR: Server no longer responding.... Resource temporarily unavailable`, then `NOK found core file` with stack `spl_call` (`network_interface_sr.cpp:12390`) → `executor::execute` (`pl_executor.cpp:322`) → `response_invoke_command` (`:460`) → `response_callback_command` (`:614`) → `__assert_fail`. Case time 196 s.
- `pl_executor.cpp:614` at `5ce783e7e6` is `assert (false)` in the `default:` branch of the `switch` on the callback code. Every known code has its own `case`.
- Chronicle `history` (`SEEN_BEFORE`, 2117 occurrences): failures on run 38889243506 (PR #7834, engine `5566537938`, 2026-10-16) and run 43620494507 (PR #7566, engine `5aab0d7684`, 2026-11-14). The retained JUnit of both (`cubrid-tcc evidence --execution 7389` and `163033`) shows ` : NOK timeout` and ` : NOK blank result`, without a core.
- The exact merge base `09a34bf50c` ran the same testcase revision and passed it (not in base failures).
- Source scope of the PR (`git diff --stat 09a34bf50c 5ce783e7e6`): `src/storage/heap_oos.cpp` (S_DOESNT_FIT decided from inline stub lengths before any chunk is read), `src/transaction/locator_sr.c` (`locator_copyarea_length_for_one_object` adds room for `LC_COPYAREA_ONEOBJ` when a fetch area grows), one unit test. Neither file is in the PL executor or the network layer.

Inference: the assert is a pre-existing race in the PL callback protocol under heavy nested calls. It has the same shape as the CBRD-26860 collision (a reply read as a callback code), but the case can also fail by hanging. The PR only makes a grown fetch area larger by one descriptor and moves an S_DOESNT_FIT decision earlier. Neither changes which requests the server sends to or reads from the PL server.

- Unknown: whether a PL code catalog row reaches the OOS expansion or the grown-area path in this test. If it does, the PR changes only the buffer size and the time of the S_DOESNT_FIT answer, and the row content is the same. The 2026-12-04 statement "no fetched object exceeds one copy area" was not re-verified.
- Falsifier: `cbrd_26860.sh` fails again with the same assert on a rerun of this head, while it keeps passing on `develop` and on other PRs at the same testcase revision.
- Next action: `/run rerun 46935939492`. If the assert recurs anywhere, file a CBRD issue with this stack (candidates: a new issue, or CBRD-28558 if its callback pile-up is shown to cause it).

### History, duplicates, and registry writes

- `cubrid-tcc 0.3.0`: `sync-data --run 46935939492 --suite test_shell --revisit-limit 0` succeeded. `cubrid-tc-health` (14-day window): 1 failure / 1891 passes for `cbrd_26860.sh`. The 2 earlier failures fall outside that window, which is why it reports `likely_new`.
- `cubrid-jira-dup candidate-find`: no duplicate. Nearest: CBRD-28558 (Confirmed, related area), CBRD-27865 (Confirmed, SP object code lookup failure at first concurrent call; different stack), CBRD-28594 (Open, PL watcher assert at startup; different stack).
- `cubrid-tcr 0.2.1` writes (actor `claude-ci-analyze-8837-8889`):
  - signature `cbrd26860-pl-callback-unknown-code-assert` (`--frames cubpl::executor::response_callback_command,cubpl::executor::response_invoke_command`). The rerun `check --record` gives `added`.
  - note on `cbrd_26860.sh`: earlier symptoms verified as hangs, merge-base pass, CBRD-28558 as a possible relation.
  - link `cbrd_26860.sh` → CBRD-26860, relation `suspected`.
  - `cubrid-tc-health refresh --wait` completed. The classification stays `likely_new`.
- No rule proposed. The assert has one occurrence and no covering issue.

### Evidence files (temporary)

`/mnt/nvme/data-5/tmp/claude-1000/-home-vimkim-temp-ci-analyze-8837-8889/b713a2a7-0658-48bd-9c51-8bf934d4b9ef/scratchpad/`:
`pr8889-shell/{result,verify,assessment,base-result,base-verify}.json` (`status.json` is in `pr8889/`), `pr8889.diff`, `tcc-hist-cbrd_26860.json`, `tcr-8889-2.json`, `dup-26860.json`, `fmplan-8889.json`.

---

## 2026-12-04 analysis (preserved)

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
