# CI analysis (warning report): CUBRID/cubrid#8964 at 13caf84f89

> **Warning:** `cubrid-ci verify` did not validate `test_sql` (`collection_failed`, integrity error). Thus `report_mode.py` permits only a `warning` report (`regression_conclusions_allowed: false`). The exact merge-base baseline is `unavailable`: merge-base run 47364552499 is still `queued`. This snapshot does not support a regression or root-cause conclusion. Rows marked *raw* come from unvalidated retained files.

**Result:** Two testcases fail, and no failure points to this PR.

1. `sql/_13_issues/_26_2h/cases/cbrd_28239.sql` fails in `test_sql_by_cci` (validated) and in `test_sql` (*raw*). The `show trace` plan shape differs from the answer. The same answer drift occurs on 38 other develop-based PRs (Chronicle: 49 FAIL / 2 PASS since 2026-12-04). No JIRA issue tracks it. It is a new-bug candidate (testcase answer vs develop engine).
2. `sql/_36_guava/cbrd_27420/cases/cbrd_27420.sql` fails in `test_sql` shard 09 (*raw* only). A `created_time`/`updated_time` time-window check prints `0` instead of `1`. Chronicle shows 2 FAIL / 138 PASS. `cubrid-tc-health` classifies it as `lax_flaky` (cached). It is not verified flaky: the only other failure is on the pre-merge feature PR #8815.

This PR changes only vacuum, OOS, and `log_manager` system-operation code and OOS unit tests. `test_medium` and `test_shell` pass (validated).

**Next action:** File a `[TC][seems-broken]` issue for `cbrd_28239.sql` under the December CI TC health EPIC (CBRD-28582), and fix the answer or the engine. Watch `cbrd_27420.sql` for recurrence on other PRs. If it recurs, file a `[flaky]` sub-task. Do not rerun automatically: `cbrd_28239.sql` fails on almost every develop-based head and has no `known` rule. The `test_sql` evidence is not validated. The standing automatic-rerun cap is 0. Analyze again after merge-base run 47364552499 completes, or after the `cbrd_28239` fix reaches `develop` and `tc/pr-8964`.

| Item | Value |
| --- | --- |
| PR | [CUBRID/cubrid#8964](https://github.com/CUBRID/cubrid/pull/8964) draft, `[CBRD-28022] Release vacuum heap pages before the OOS reclaim`, head `13caf84f897153a8956efa6995de523ec6f6955f`, branch `CBRD-28022`, base `develop` |
| Changed files | `src/query/vacuum.c`, `src/query/vacuum_oos.{cpp,hpp}`, `src/storage/oos_file.{cpp,hpp}`, `src/transaction/log_manager.{c,h}`, `unit_tests/oos/` (3 files) (`gh pr view --json files`) |
| Run | [47335748046](https://github.com/CUBRID/cubrid/actions/runs/47335748046) attempt 1; cubrid-ci-watch request 200 |
| Collector | `cubrid-ci 0.2.0 (fd05d75dc8ab, release)` (in `~/.cargo/bin`, which is not on the default agent `PATH`); `collect` exit 4, `verify` exit 3; observation `incomplete`, manifest `validated`, requested summaries `partial`, identity `established`; collected 2026-12-04T20:25:59Z (2026-12-05 05:25 Asia/Seoul) |
| Observation | `~/.local/share/cubrid-ci-data/github-actions/CUBRID-cubrid/pr-8964/13caf84f897153a8956efa6995de523ec6f6955f/observations/20261204T202553.400030570Z-3457396-0` |
| Testcases | `tc/pr-8964`: cubrid-testcases `4ddc5cb713` (medium, sql, sql_by_cci; PR #4742, draft, 0 changed files), cubrid-testcases-private-ex `5059ebbe85` (shell; PR #5471, draft, 0 changed files). Both failing testcases exist locally at `4ddc5cb713`. |
| Builds | debug `13caf84f89` (medium, shell, sql); release `13caf84f89` (sql_by_cci) |
| Baseline | target `develop` `a76b0c0f68` = merge base `a76b0c0f689b3148eb70d63901817872bfbdd3ce` (observed 2026-12-04T20:26:40Z); `collect-base` exit 3, `verify` exit 3, all four suites `running` in run [47364552499](https://github.com/CUBRID/cubrid/actions/runs/47364552499) (`gh run view`: `queued`, `workflow_dispatch`): `baseline: unavailable` |

## Suites

| Suite | CI | Evidence | Counts |
| --- | --- | --- | --- |
| build (debug, release) | SUCCESS | - | - |
| `test_medium` | SUCCESS | validated | 975 planned, 975 passed |
| `test_shell` | SUCCESS | validated | 3792 tests, 3762 passed, 0 failures, 0 errors, 30 skipped |
| `test_sql` | FAILURE | **collection_failed** | *raw* `collect/failed.list`: 2 cases (shard 03, shard 09); jobs `sql / shard sql 03` and `sql / shard sql 09` failure, other shards success; `sql / collect` failure; *raw* `summary_info`: shard 03 2990 total / 1 fail, shard 09 656 total / 1 fail |
| `test_sql_by_cci` (opt-in; the PR reports it) | FAILURE | validated | 17995 tests, 17994 passed, 1 failure, 0 errors |
| `github-actions: Check TC PRs` | FAILURE | not analyzed | TC merge gate. Both `tc/pr-8964` PRs are open drafts with 0 changed files. This is separate from the regression suites. Finalize it at the merge handoff (close the empty TC PRs). |

Acquisition ledger: all shards of all four suites are `retained` (medium 1, shell 50, sql 10, sql_by_cci 10). The `test_sql` failure is in validation, not in acquisition. Binary budget: 0 of 536870912 bytes consumed; no binary artifacts were needed.

`test_sql` diagnostic (`integrity`, `identity_or_integrity`): *shard 01 JUnit omits 19 testcases that summary_info reports (summary_info 3562/0/0, JUnit 3543/0/0 passed/failed/skipped)*. All 19 are PL/CSQL cases under `sql/_05_plcsql/_01_testspec/_05_bug_fix/` (`cbrd-27500`, `27556`, `27584`, `27633`, `27634`, `27742`, `27927`). The same shard 01 mismatch occurred in the PR #8954, #8955, #8956, #8958, #8369, and #8963 analyses. It is a CI result-recording problem, not a failure of this PR. The 19 cases have no validated verdict.

## Failure inventory

| Suite | Testcase | Result | Signature | Baseline | Category | PR relation | Confidence |
| --- | --- | --- | --- | --- | --- | --- | --- |
| `test_sql_by_cci` (shard 03) | `sql/_13_issues/_26_2h/cases/cbrd_28239.sql` | failure | 3× `show trace`: answer `SCAN (temp) > HASHJOIN > RUNTIME FILTER, BUILD/PROBE`; actual `SCAN (table: dba.t_hv_pk) > SCAN (hash_probe: #?) > SUBQUERY (uncorrelated) > HASH BUILD #?` (`cubrid-tcr` signature `trace-hashjoin-vs-hash-probe`) | uncomparable (no baseline) | new-bug candidate (answer drift) | unlikely | high |
| `test_sql` (shard 03, *raw*) | `sql/_13_issues/_26_2h/cases/cbrd_28239.sql` | failure (*raw* `failed.list`, `summary_info` `fail:1`) | same as the CCI row | uncomparable | new-bug candidate | unlikely | high |
| `test_sql` (shard 09, *raw*) | `sql/_36_guava/cbrd_27420/cases/cbrd_27420.sql` | failure (*raw* `failed.list`, `summary_info` `fail:1`, JUnit `unexpected result`) | Case 16: `updated_time between @create_start and @create_end` → `0` (answer `1`); later `created_time between @create_start and @create_end` → `0` (answer `1`); `updated_time between @replace_start and @replace_end` → `1` (as expected) | uncomparable | intermittent candidate (time-window check) | unlikely | medium |

Reconciliation: validated head failures 1 (sql_by_cci 1), errors 0; *raw* test_sql failures 2. Shared with base 0, additional on head 0, uncomparable 1 (+2 raw), base-only 0, because there is no baseline.

## Analysis by cause

### A. `cbrd_28239.sql`: `show trace` plan shape differs from the answer (new-bug candidate)

- **Observed:** `test_sql_by_cci` compares with `answers/cbrd_28239.answer` (the message names it). Each `show trace` statement expects a `HASHJOIN` with `BUILD`/`PROBE` under a temp scan. The actual trace has `SCAN (hash_probe: #?)` and `SUBQUERY (uncorrelated) > HASH BUILD #?`. The testcase was added by cubrid-testcases `2d18e802e` (#4673, CBRD-28239, 2026-12-04 07:13Z, for engine PR #8911). The case and answer blobs at `4ddc5cb713` (`95b248f8`, `fea5351a`) equal the local `origin/develop` ref (`8cb80a604`).
- **Observed (history):** `cubrid-tcc 0.3.0` `history sql/_13_issues/_26_2h/cases/cbrd_28239.sql --suite test_sql --json` returns `SEEN_BEFORE`: 51 occurrences, 49 FAIL / 2 PASS, failures on 39 PRs with different engine SHAs. This run is indexed: run 47335748046, shard 03, FAIL, engine `13caf84f89`, testcase `4ddc5cb713`, which matches the pinned revisions. The only 2 passes are engine PR #8911 runs on engine `ac281f1009` (earlier `cubrid-tcr` note 94).
- **Observed (registry):** `cubrid-tcr 0.2.1` `check --ci-attempt ... test_sql_by_cci --record`: `known_job` (rule `sql-by-cci-every-branch-20270108`, no tracking issue; its `not_covered` text does not describe this symptom). `check --case ... --suite test_sql --engine 13caf84f89`: `no_match`. Signature `trace-hashjoin-vs-hash-probe` and notes from 7 earlier analyses describe this drift. There are no links and no rules. `cubrid-jira-dup candidate-find --json` (index synced 2026-12-04T20:29:33Z, 8630 issues) found no matching issue. The closest are CBRD-27314, CBRD-26719, CBRD-28636, and CBRD-28112, which are about hash join behavior or CCI answers in general, not this answer. `cubrid-tc-health pr 8964 --no-fallback` (cached snapshot) classifies it as `untriaged_repeated` (40 FAIL / 2 PASS on 39 PRs in 14 days).
- **Inference:** The #4673 answer does not match the trace format of the current develop engine. This PR changes vacuum heap page release and the OOS reclaim system operation. It does not touch the optimizer, hash join, or trace output.
- **Unknown:** Whether the answer or the engine is wrong, and which commit made the difference (not bisected). No exact merge-base result exists yet.
- **Falsifier:** The case passes on `develop` `a76b0c0f68` with testcase `4ddc5cb713` (merge-base run 47364552499), or passes on a rerun of this head.
- **Action:** File a `[TC][seems-broken]` JIRA issue under CBRD-28582 and fix the answer or the engine (owner of cubrid-testcases #4673 / CBRD-28239). Approve or reject the proposed rule below.

### B. `cbrd_27420.sql`: sensitivity-label time outside the `sys_datetime` window (intermittent candidate, *raw*)

- **Observed (*raw*):** The shard 09 JUnit failure text compares with `answers/cbrd_27420.answer`. In Case 16 (testcase lines 333-348 at `4ddc5cb713`), the test sets `@create_start = sys_datetime`, runs `create sensitivity label on column t_by.a`, and sets `@create_end = sys_datetime`. Then `updated_time between @create_start and @create_end` prints `0`. After `sleep(1)` and `create or replace`, `created_time between @create_start and @create_end` prints `0`, and `updated_time between @replace_start and @replace_end` prints `1`. Thus the stored creation time is outside its own window, and the replace time is inside its window.
- **Observed (source, merge base `a76b0c0f68`):** The label row times come from `db_set_otmpl_timestamps()` (`src/compat/db_obj.c`), which calls `db_sys_datetime()` (`src/query/string_opfunc.c`): client `localtime` with milliseconds. The window values come from the SQL `sys_datetime` expression. The case and answer blobs at `4ddc5cb713` (`16a8b30b`, `fe6e8c2c`) equal `origin/develop` `8cb80a604`. The testcase entered develop with cubrid-testcases `18e66cdac` (CBRD-27358, 2026-12-03).
- **Observed (history):** `cubrid-tcc history ... --suite test_sql`: `SEEN_BEFORE`, 140 occurrences, 2 FAIL / 138 PASS. The other FAIL is run 46332806020 (PR #8815, branch `tc/pr-8815`, 2026-11-30, engine `d8858a64e0`, testcase `52186ab5a2`). Its retained evidence is `summary_info` only, with diagnostic `runner_error`, so its symptom is unknown. All other recent develop-based PRs pass, including #8963, #8960, and #8369 within the last hour. `cubrid-tcr check --case`: `no_match`; there were no notes, links, or signatures before this analysis. `cubrid-tc-health` (cached): `lax_flaky` (2 FAIL / 135 PASS, 1.5%, 2 PRs; `RERUN`). `cubrid-jira-dup candidate-find --json`: no duplicate. CBRD-28469 (Develop) is related: it reports that some catalogs record client clock times and that times in one statement differ.
- **Inference:** This is a timing-dependent assertion: the client clock time recorded for the label falls outside a window built from `sys_datetime`. The cause is probably the different clock sources or evaluation points. This PR's vacuum, OOS, and log system-operation changes do not touch catalog time stamping or `sys_datetime`.
- **Unknown:** The exact clock or evaluation-order cause. It was not reproduced. The `test_sql` verdict is not validated. One comparable failure is not enough to verify flaky history.
- **Falsifier:** The case fails again on this head, or it fails repeatedly on other heads that contain this PR's vacuum/OOS change and passes on heads without it.
- **Action:** Watch for recurrence. If it recurs on another PR, file a `[flaky]` sub-task under CBRD-28582 and propose a rule. A robust testcase would compare `created_time` with `updated_time` and order, instead of a wall-clock window from a different clock source.

### C. `test_sql` collection integrity (CI recording problem)

- **Observed:** See the `test_sql` diagnostic above. Job `sql / shard sql 01` succeeded.
- **Inference:** The shard 01 JUnit writer drops 19 PL/CSQL cases that `summary_info` reports as `ok`. This is independent of this PR.
- **Falsifier:** The 19 cases have a failure verdict in the shard 01 JUnit or logs.
- **Action:** Track it in the CI workflow (it blocks `cubrid-ci` validation of `test_sql` on every PR).

## Baseline comparison

Head pins: PR #8964, head `13caf84f89`. Target `develop` tip `a76b0c0f68` equals the merge base. Discovery used all paginated exact-commit statuses and check runs (`exact_commit_links`). Selected baseline run 47364552499 has all four suites `running` (GitHub: `queued`, created 2026-12-04T15:24:53Z). Baseline: **unavailable**. No head failure is classified `also_observed_on_base` or `additional_on_head`.

## Testcase history

`cubrid-tcc 0.3.0`. `sync-data --run 47335748046 --suite test_sql --revisit-limit 0` completed (0 new snapshots, 3 partial snapshots, 201 unavailable files); the run's test_sql shards 03 and 09 are indexed (occurrence ids 247538 for `cbrd_28239`, shard 03, and 247544 for `cbrd_27420`, shard 09). `test_sql_by_cci` has no Chronicle suite, so its history is unavailable. See the history bullets in sections A and B. History does not change the report mode or establish causality.

## `cubrid-tcr` writes and proposals

- `note` on `sql/_13_issues/_26_2h/cases/cbrd_28239.sql` (`test_sql`): PR #8964 occurrence, same drift, no JIRA match, merge base queued.
- `note` on `sql/_36_guava/cbrd_27420/cases/cbrd_27420.sql` (`test_sql`): symptom, clock-source observation, history, suspected flake.
- `link` `cbrd_27420.sql` → CBRD-28469, relation `suspected`.
- No signature was added: `cbrd_28239` already has `trace-hashjoin-vs-hash-probe`; `cbrd_27420` has only one comparable failure.
- `cubrid-tc-health refresh --wait`: completed.
- **Proposed rule (not approved):** a `cubrid-tcr rule add` that marks `sql/_13_issues/_26_2h/cases/cbrd_28239.sql` (suites `sql` and `sql_by_cci`, signature `trace-hashjoin-vs-hash-probe`) as a known issue, after a tracking JIRA issue exists. The user must approve it.

## Actions

1. File a `[TC][seems-broken]` issue for `cbrd_28239.sql` (CBRD-28582 EPIC), then fix the answer or the engine.
2. Decide on the proposed `cbrd_28239` rule.
3. Watch `cbrd_27420.sql`. If it recurs, file a `[flaky]` sub-task.
4. Analyze again after merge-base run 47364552499 completes. Rerun CI only with explicit approval.
5. Merge handoff: the failures are PR-unrelated. Once reviews pass, use `/cubrid-pr-merge 8964` (force-merge path with `cubrid-tc-health` evidence). Close the empty TC PRs (#4742, #5471) at the handoff.

## Evidence files

- Head bundle: `~/.local/share/cubrid-ci-data/github-actions/CUBRID-cubrid/pr-8964/13caf84f897153a8956efa6995de523ec6f6955f/` (`providers/github-actions/runs/47335748046/attempts/1/{test_medium,test_shell,test_sql_by_cci}/summary.json`; `test_sql/raw/collect/failed.list`, `test_sql/raw/shards/{03,09}/`)
- Baseline observation: `~/.local/share/cubrid-ci-data/` commit `a76b0c0f68` (running, no validated summary)
- Machine-readable summary: `~/.local/state/cubrid-pr-flow/runs/pr-8964-13caf84f89-req-200-analysis-summary.json`
