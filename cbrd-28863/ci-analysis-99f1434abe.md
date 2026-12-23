# CI analysis of PR #9447 at `99f1434abe`

Analysis date: 2026-12-24 (Asia/Seoul). **Corrected later the same day:** the first version said that no issue tracks the `cbrd_27950_cas.sh` failure. [CBRD-29136](https://jira.cubrid.org/browse/CBRD-29136) does. See [Follow-up reproduction](#follow-up-reproduction). The [earlier warning report](ci-analysis.md) covers the old head `1e57d7c5f9`.

## Result

- `test_shell` is the only red suite: 2 failures in 4,028 cases. `test_medium`, `test_sql` and `test_sql_by_cci` pass.
- **Neither failure looks caused by this PR.** Both occur with the same symptom on PRs that do not have this change.
- `_06_partition_extend.sh` is a tracked flaky testcase: [CUBRIDQA-1821](https://jira.cubrid.org/browse/CUBRIDQA-1821) (Open).
- `cbrd_27950_cas.sh` shows a **known broker defect**, [CBRD-29136](https://jira.cubrid.org/browse/CBRD-29136) (Develop). After the testcase kills the only CAS, the broker serves no client until it is restarted. The fix is [PR #9435](https://github.com/CUBRID/cubrid/pull/9435), not merged on 2026-12-24.
- Both testcases passed on the merge base and on the tested base. The baseline alone therefore does not clear the PR. The conclusion depends on the failures of other PRs and on the scope of the change.
- **Next action:** wait for PR #9435. Do not file a new issue for `cbrd_27950_cas.sh`. No fix is needed in this PR for these two failures.
- **Automatic rerun: no.** The broker fix is not merged, and `_06_partition_extend.sh` would probably fail again.

## CI snapshot

All suites belong to [run 51367289815](https://github.com/CUBRID/cubrid/actions/runs/51367289815), attempt 1. All are complete and validated.

| Suite | CI | Planned | Passed | Failed | Errors | Skipped |
|---|---|---|---|---|---|---|
| `test_medium` | success | 975 | 975 | 0 | 0 | 0 |
| `test_sql` | success | 18,315 | 18,315 | 0 | 0 | 0 |
| `test_sql_by_cci` | success | 18,315 | 18,315 | 0 | 0 | 0 |
| `test_shell` | failure | 4,028 | 3,996 | 2 | 0 | 30 |

## Evidence scope

| Item | Value |
|---|---|
| PR | [CUBRID/cubrid#9447](https://github.com/CUBRID/cubrid/pull/9447), CBRD-28863, `cubrid-ci-watch` request 370 |
| Head | `99f1434abe1be4f6d5e7ae98bc2b7c4533f997fd` |
| Tested engine | `cbbb44a6fb725a2b2ff61e137960f645e3618cec`, a temporary merge of the head and `6999c2b130b9918861aed0f12b6975954539a361` (tested base) |
| Shell testcases | `46ea41445919d24c955ce2c3fe60774391fc7fb0`, a merge of `8d4cf29b70` (`tc/pr-9447`) and `21cdbd8aca` |
| SQL and medium testcases | `ef158b15cc3866f182fda6dadfe77a31d91ae53a`, a merge of `e3dad36b71` (`tc/pr-9447`) and `1bb6188ea9` |
| Test tools | `df75ed59d03fbf3dfe59cd93401b011623a3f960`, the same in all three compared runs |
| Collector | `cubrid-ci 0.2.0 (86a083ee9cb2, release)`, collected 2026-12-23T16:57Z |
| Report mode | `full`, baseline `validated_exact`, comparison of validated cases only |

## Failure inventory

| | `_06_partition_extend.sh` | `cbrd_27950_cas.sh` |
|---|---|---|
| Path | `shell/_32_features_930/issue_12506_show_heap_header/_06_partition_extend/cases/_06_partition_extend.sh` | `shell/_06_issues/_26_2h/cbrd_27950/cbrd_27950_cas/cases/cbrd_27950_cas.sh` |
| Shard | 01 | 40 |
| Result | failure, check 1 of 1 | failure, 12 of 63 checks |
| Signature | One line differs: `Avg_rec_len` is 23, the answer is 24 | No client gets a row after the CAS kill of scenario 5 |
| Baseline class | `additional_on_head` | `additional_on_head` |
| `cubrid-tcr` verdict | `no_match` (no approved rule) | `no_match` (no approved rule) |
| Category | Known flaky testcase | Known broker defect, CBRD-29136 |
| PR relation | `unlikely`, confidence medium-high | `unlikely`, confidence high |

Reconciliation: 2 head failures = 0 also on the base + 2 additional + 0 uncomparable. One failure is `base_only`.

## Root causes

### 1. `_06_partition_extend.sh`: `Avg_rec_len` depends on vacuum progress

**Observed**

- The last `show heap capacity of dba.x1__p__p0` gives 23. All other lines match the answer.
- The logs of the 8 most recent failed runs on other PRs show the same 23 against 24.
- Chronicle results that completed from 2026-12-23T11:39Z to 17:01Z: 39 FAIL and 6 PASS on PR runs.
- The same engine commit can pass and fail. For example, `3104417cc1` (PR #8961) failed in run 51317687299 and passed in run 51341363318.

**Inference.** CUBRIDQA-1821 states the cause: vacuum removes the insert MVCCID from records, so the average length depends on how far vacuum has progressed. The testcase compares this value with a fixed number.

**Why the PR is still unlikely, although it changes vacuum**

- The new code acts differently only when the 1,024-block ring is full or an allocation fails. This testcase inserts 200 rows on a 20 MB database, which is far from that limit.
- Below that limit, the PR adds only a few atomic reads for each block and each vacuum master cycle. It does not change which records a job cleans.
- The failure is equally common on PRs without this change.

**Unknown.** Why PR runs fail much more often than `develop` runs since #8688 (`d3d26599d0`, CBRD-26787) was merged. A registry note from 2026-12-23 suspects #8688.

**Falsifier.** The testcase no longer depends on vacuum progress, but it still fails on this PR.

**Next action.** Continue under CUBRIDQA-1821.

### 2. `cbrd_27950_cas.sh`: the broker does not recover from a killed CAS

**Observed**

- The broker has one CAS (`MIN` and `MAX_NUM_APPL_SERVER=1`). Scenarios 1 to 4 kill it with SIGKILL several times, and each time it comes back.
- In scenario 5, all queries before the kill succeed. The query after the kill gets no row.
- All four clients of scenario 6 then get no row. Two of them fail on a query that comes *before* their own kill, so the CAS was already unusable.
- `csql`, which does not use the broker, drops user `u2` without an error at that time. The database server is alive.
- The testcase then runs `cubrid broker stop` and `start`. Every check of scenarios 7 to 11 passes.
- The testcase took 191 s. It took 40 s on the merge base and 41 s on the tested base.

**The same symptom on other PRs**

| Run | PR | Failed checks | Time |
|---|---|---|---|
| **51367289815** | **#9447 (this PR)** | **12: 24, 25, 28-32, 35, 36, 38-40** | **191 s** |
| 51332960328 | #9473 | 12: the identical set | 192 s |
| 51323301106 | #9469 | 19, from check 19 | 462 s |
| 51317456251 | #9389 | 20, from check 18 | 490 s |
| 51289938561 | #9450 | 28, from check 10 | 552 s |
| 51279764632 | #9341 | 28, from check 10 | 551 s |
| 51283616229 | #9083 | 4: 32, 35, 36, 38 | 104 s |
| 51237692173 | #9417 | 4: 32, 35, 36, 38 | 102 s |

The start point varies, but every case ends at the same broker restart. Engine `f4e2bbed7f` (PR #9389) failed in run 51317456251 and passed in run 51342282091.

**Inference.** The broker sometimes fails to replace a CAS that died from SIGKILL, or it keeps a CAS that it cannot reach. This is a timing defect in the broker or the CAS, not in vacuum. The PR does not change `src/broker` or `src/cci`.

**Unknown**

- The exact mechanism. CI does not keep the driver output (`s5.out`), the broker logs or `cubrid broker status`.
- Whether something changed recently. The index has 123 PASS and no FAIL from 2026-12-22 00:00Z to 2026-12-23 04:00Z. After that it has 7 FAIL and 111 PASS.

**Falsifier.** Many repeated runs of the tested base never show the symptom, but the same number of runs with this PR do.

**Next action.** Continue under CBRD-29136.

### Follow-up reproduction

On 2026-12-24 the testcase driver ran the cycle "connect, SIGKILL the CAS, reconnect" in a loop on a local debug build with one CAS. One round kills the CAS twice.

| Broker | Result |
|---|---|
| `develop` (`src/broker` of `6999c2b130`) | 3 of 4 runs stopped, at rounds 24, 9 and 6. The fourth run did 60 rounds without a stop. |
| `develop` + PR #9435 (`6d54a28441`) | 447 rounds in 3 runs, no stop |

- **Observed:** in the stopped state, the broker recorded the pid of a dead CAS with status `IDLE`. This is the state that CBRD-29136 describes.
- **Observed:** a CAS that the broker does not know stayed after `cubrid broker stop`. This is [CBRD-29311](https://jira.cubrid.org/browse/CBRD-29311). It also occurs with PR #9435 (50 leftover CASes in 447 rounds), so that PR does not fix it.
- **Inference from the code:** the monitor thread writes `IDLE` over the `BUSY` of the dispatch thread. The order of the writes was not traced.
- **Not confirmed:** that the CI failures took the same path. CI does not keep the broker state.

## Duplicate check for `cbrd_27950_cas.sh`

`cubrid-jira-dup candidate-find` completed, and a JQL search for the testcase name found only CBRD-27950 (Resolved, the feature itself) and CBRD-28373 (another subject). The first version of this report missed CBRD-29136. Nearest issues:

| Issue | Status | Relation |
|---|---|---|
| [CBRD-29136](https://jira.cubrid.org/browse/CBRD-29136) | Develop | **Duplicate.** The broker does not restart a dead CAS whose status is `IDLE`. The local reproduction ends in this state, and PR #9435 prevents it. |
| [CBRD-29311](https://jira.cubrid.org/browse/CBRD-29311) | Open | Related, not a duplicate. Two broker threads restart the same CAS and one CAS is left over. It occurs in the same reproduction and stays with PR #9435. |
| [CBRD-28648](https://jira.cubrid.org/browse/CBRD-28648) | Closed | The same visible effect: the only CAS is unusable until a broker restart. The trigger is `cubrid_broker restart`, not SIGKILL. Its fix `4dddaee93f` is in the tested build. |

## Baseline comparison

| | Merge base | Tested base |
|---|---|---|
| Engine | `6249fbd06d8e6f12bd8486a516f129c7050eed75` | `6999c2b130b9918861aed0f12b6975954539a361` |
| Run | [51367983122](https://github.com/CUBRID/cubrid/actions/runs/51367983122), attempt 1 | [51367973003](https://github.com/CUBRID/cubrid/actions/runs/51367973003), attempt 1 |
| Shell testcases | `aaf59384fc` | `21cdbd8aca` |
| `test_shell` | 4,027 planned, 1 failed | 4,028 planned, 0 failed |
| Other suites | pass | pass |
| `_06_partition_extend.sh` | pass | pass |
| `cbrd_27950_cas.sh` | pass | pass |

- **Target:** `develop` at `6999c2b130`, observed 2026-12-23T16:57Z. The search covered all statuses and check runs of the exact commit, not all workflow runs.
- **Testcase files:** both testcase directories are identical in `8d4cf29b70`, `21cdbd8aca` and `aaf59384fc` (trees `c2011a663b` and `07f99d2431`).
- **`base_only`:** `shell/_10_plcsql/cbrd_25817/cases/cbrd_25817.sh`, check 1, `Timeout waiting for marker 'Result'`. It passes on the head. [CBRD-29187](https://jira.cubrid.org/browse/CBRD-29187) describes this symptom.
- **Limit:** each base has one run. For testcases that fail intermittently, one pass is weak evidence.

## History limits

- Source: `cubrid-tcc 0.3.0`, `history <case> --suite test_shell`. The counts above are run/shard results with a known completion time.
- This run is not in the Chronicle index. Its sync was refused repeatedly because another writer held the lock. `cubrid-tcr check --record` therefore could not attach the two occurrences.
- `cubrid-tcr` suggested a window sync from 2026-12-11 to 2026-12-23. It was not run.
- The recent index entries have no testcase revision.
- `cubrid-tc-health` (cached snapshot, supplementary) labels both testcases `flaky` and `pr_unrelated`.
- Chronicle executions read for `cbrd_27950_cas.sh`: 486848, 487063, 485684, 483329, 481433, 481179, 473878 (same symptom); 441863, 442262, 442627, 442743 (PR #7837, other symptom); 264723, 57770, 82862 (`server start failed`).

## Actions

1. **Follow PR #9435 for `cbrd_27950_cas.sh`.** Its failure should stop after that PR is merged. No new issue is necessary.
2. **Rerun only by decision, not automatically.** No `/run rerun` disqualifier was found (`rerun_short=0`, `rerun_gone=0`; the `held` value was not read). `cbrd_27950_cas.sh` will probably pass, but `_06_partition_extend.sh` will probably fail.
3. **Decide on the rule proposals below.**

## Registry records

- Signature `cbrd-27950-cas-stuck-after-killcas` added. Its text is in all 8 failures of the table above and in none of the four PR #7837 failures.
- Link `CBRD-29311`, relation `suspected`, added to `cbrd_27950_cas.sh`.
- One note added to each testcase.
- **Proposed rule, not approved and not written:** `_06_partition_extend.sh`, signature `partition-extend-avg-rec-len`, issue CUBRIDQA-1821. It must cover only a difference in `Avg_rec_len`.
- Link `CBRD-29136`, relation `tracks`, added to `cbrd_27950_cas.sh` after the reproduction.
- **Rule for `cbrd_27950_cas.sh`:** none proposed yet. CBRD-29136 is the issue to use.

## Evidence files

Root: `~/.local/share/cubrid-ci-data/github-actions/CUBRID-cubrid/`

- Head: `pr-9447/99f1434abe1be4f6d5e7ae98bc2b7c4533f997fd/observations/20261223T165739.632325556Z-932483-0`
- Merge base: `commits/6249fbd06d8e6f12bd8486a516f129c7050eed75/observations/20261223T165945.996056896Z-941686-0`
- Tested base: `commits/6999c2b130b9918861aed0f12b6975954539a361/observations/20261223T170045.551564500Z-1049681-0`
- Failure texts: `providers/github-actions/runs/51367289815/attempts/1/test_shell/failures/` below the head directory
