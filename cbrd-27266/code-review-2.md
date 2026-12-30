# Code Review Report 2: CUBRID/cubrid#9655 (CBRD-27266)

**Goal:** review PR #9655 again at the same engine commit, after its testcase (TC) PR was revised.

**Result:** the engine change still has no confirmed defect. The revision of [cubrid-testcases-private-ex#6394](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/6394) fixes the three findings of the [first report](code-review.md), but two problems remain and block the PR. The test does not stop its background `statdump`, so it can fail by chance. The TC PR body also claims a unit test that does not exist. Both have small fixes, and neither needs an engine change.

| Item | Value |
| --- | --- |
| Verdict | `changes-required` (TC PR only) |
| Follow-up review required | `no`. A re-check of the two fixes is enough. |
| Confirmed findings | P0 0, P1 0, P2 1, P3 1. Both are blocking. |
| Base (also the merge base) | `8b2422b25c0af3f3ea77cc80012cbf27345e3d69` |
| Head | `3ccc8131302a486464eb90d77eb0a116f695c7d2`, the same commit as in the first report |
| TC PR heads | private-ex#6394 `17ce291223eb47242c09f1f93f60acca800808ad` (1 file, was `2a73bc6931`), cubrid-testcases#5593 `17db276f20` (0 files) |
| Reviewed | 2026-12-30 |

## Confirmed findings

### T-4 (P2): the background statdump survives, so scenario 2 can fail by chance

- **Where:** [`start_statdump`, line 118](https://github.com/CUBRID/cubrid-testcases-private-ex/blob/17ce291223eb47242c09f1f93f60acca800808ad/shell/_40_guava/cbrd_27266/cases/cbrd_27266.sh#L118), [`stop_statdump`, line 32](https://github.com/CUBRID/cubrid-testcases-private-ex/blob/17ce291223eb47242c09f1f93f60acca800808ad/shell/_40_guava/cbrd_27266/cases/cbrd_27266.sh#L32), and the two reads for verdict 3 on [lines 238-239](https://github.com/CUBRID/cubrid-testcases-private-ex/blob/17ce291223eb47242c09f1f93f60acca800808ad/shell/_40_guava/cbrd_27266/cases/cbrd_27266.sh#L238-L239).
- **Cause:** inside a shell TC, `cubrid` is a wrapper script of CTP, and it does not `exec` the real program. `$!` is therefore the PID of the wrapper. `xkill_pid` is `kill -9` on that one PID, so the wrapper ends and `statdump -i 1` keeps running until the server stops.
- **How it fails:**
  1. The script waits until `writes` equals `iowrites`, "stops" `statdump`, and drops the table. The drop causes more page flushes.
  2. The surviving `statdump` appends a new sample every second.
  3. Line 238 reads `writes` from the last sample. If a new sample arrives before line 239 reads `iowrites`, the two values come from different samples, and verdict 3 is NOK on a correct engine.
- **Evidence:** a copy of the TC with extra logging ran 4 times on debug and 4 times on release.

| Observation | TC as submitted (8 runs) | With the fix below (6 runs) |
| --- | --- | --- |
| `statdump -i 1` alive after `stop_statdump` | Every run, in scenarios 1, 2 and 3 | Never |
| Samples in `stat_s2.log` over the next 6 s or so | Grew from 3-4 to 9-10 | Did not grow |
| Unequal pairs when lines 238-239 are repeated for 6 s | 3 of 5,040, in 3 of the 8 runs, such as 6343 and 6632 | 0 of 4,438 |

- **Impact:** a rare false NOK in CI. All real verdicts passed in these runs, because the script reads the pair only once. The first report missed this. Its note M-1 suggested waiting for equal values, which the revision does, but that wait cannot help while the file is still growing.
- **Rule:** [writing rules](https://github.com/CUBRID/cubrid-testcases-private-ex/blob/59a85ff8634ea63e3f4b927915c82433f02f1f64/shell/rules/writing-rules.md), "Save the PID of each background command [...] and end that process with `wait $pid` or `xkill_pid $pid` before the TC ends."
- **Fix:** start the real program: `"$CUBRID/bin/cub_admin" statdump -i 1 -c "${db}" ...`. `shell/_06_issues/_18_2h/cbrd_21737` already does this, with the comment "Start cub_admin, not the cubrid wrapper, so that $! is statdump itself." On the build without the engine fix, the fixed copy is still NOK in verdicts 1, 3, 5 and 17.

### T-5 (P3, rulebook): the TC PR body claims a unit test for TDE decryption failure that does not exist

- **Where:** [private-ex#6394](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/6394) body, "Coverage & Exclusions". It says that the unit tests cover "read/TDE-decrypt failure exclusion from `Num_data_page_ioreads`".
- **Evidence:** neither `test_pgbuf_stats.cpp` nor `test_pgbuf_stats_server.cpp` mentions TDE (data encryption). Both inject only a read failure, which returns at [page_buffer.c:9584-9626](https://github.com/CUBRID/cubrid/blob/3ccc8131302a486464eb90d77eb0a116f695c7d2/src/storage/page_buffer.c#L9584-L9626), before the decryption code.
- **The same sentence overstates two smaller points:**
  - The flag test covers three of the four flags in `PGBUF_BCB_INVALID_VICTIM_CANDIDATE_MASK`. `PGBUF_BCB_INVALIDATE_DIRECT_VICTIM_FLAG` is missing.
  - No test reads the hit ratio. The tests check only the two counters it is computed from.
- **Rule:** [test perspectives](https://github.com/CUBRID/cubrid-testcases-private-ex/blob/59a85ff8634ea63e3f4b927915c82433f02f1f64/shell/rules/test-perspectives.md), "Cover every scenario and acceptance criterion of the issue, and write in the TC PR why you leave any of them out."
- **Impact:** a reader believes that the decryption failure path is tested. It was checked only by reading the code.
- **Fix:** say that the decryption failure path was verified by inspection, as the body already does for `dwb_write_block ()`, or add a unit test. Correct the two smaller points in the same edit.

## Status of the first report's findings

| Finding | Status |
| --- | --- |
| T-1: body claims a DWB-hit `ioreads` check, and lacks the exclusions and the result without the fix | Fixed. The new exclusion text has the separate problem T-5. |
| T-2: four scenarios share one table | Fixed. Each scenario has its own table, and scenario 5 loads its own data. |
| T-3: database size, reasons for range checks, unquoted command substitutions | Fixed |
| M-1: scenario 2 timing | Not fixed, see T-4 |
| M-2, M-6: wording of item 5, repeated steps, unused code | Fixed |
| M-3: commit title | **Withdrawn. The first report was wrong.** The rule asks for `Add testcase for ...`, which the first commit has. No rulebook file asks for "shell testcase". |
| M-4, M-5: manual follow-up, `cbrd_20145_2` | Unchanged and not blocking. The TC PR body now lists the manual item. |

## Placement: needs a check at merge

Both TC reviewers, in this round and in the first, reported `_40_guava/` as the wrong directory. [The rule](https://github.com/CUBRID/cubrid-testcases-private-ex/blob/59a85ff8634ea63e3f4b927915c82433f02f1f64/shell/rules/writing-rules.md) takes the code name from the Fix Version, and from the Planned Version only when there is no Fix Version. CBRD-27266 has no Fix Version and is planned for `huckleberry`, so today the letter of the rule gives `_41_huckleberry/`.

This report does not count it as a confirmed breach. The PR merges into `develop`, which is `guava`, and the rule says that the Fix Version "records where the change went in after it was made". The directory is right if the issue gets the Fix Version `guava` at merge. If it does not, the TC must move.

## Execution evidence

All runs are on x86-64 Linux with GCC builds. This round adds release builds, and a real build without the fix (`6e5c5aea89`, six commits before the base of this PR, with none of its changes).

| Check | Without the fix | Head, debug | Head, release |
| --- | --- | --- | --- |
| Shell TC `cbrd_27266` at `17ce291223` | NOK in verdicts 1, 3, 5, 17. The other 24 are OK. | 4 of 4 runs pass | 3 of 3 runs pass |
| `cbrd_22803`, `cbrd_20145_1`, `cbrd_20145_2` | Not run | Pass (first report) | Pass |
| Unit tests `test_pgbuf_stats*` (3) | Fail with the counter changes reverted (first report) | Pass (first report) | Not run |

The result without the fix matches the TC PR body. The engine commit did not change, so the engine analysis and the unit test results of the [first report](code-review.md#engine-change-what-makes-it-safe) still apply.

## Static analysis

`cubrid-static-check 8b2422b25c 3ccc813130` ran again and exited 0. All changed files under `src/` were fully analyzed.

| Check | New |
| --- | --- |
| cppcheck (high-signal rules) | 0 |
| clang-tidy (`bugprone-*`) | 0 |
| Duplicated code (100+ tokens) | 0 |
| Function complexity | 0 |

## TC rulebook check

```text
== cubrid-testcases
cubrid-tc-rules-check origin/tc/pr-9655 (17db276f20) vs origin/develop (merge-base ed935a3a5a)
PASS: 0 error(s), 0 warning(s), 0 waived, 0 TC file(s) checked, 0 skipped
Format only: label truth, the bug path, placement, and known wrong results need a reviewer.
exit 0
== cubrid-testcases-private-ex
cubrid-tc-rules-check origin/tc/pr-9655 (17ce291223) vs origin/develop (merge-base 59a85ff863)
PASS: 0 error(s), 0 warning(s), 0 waived, 1 TC file(s) checked, 0 skipped
Format only: label truth, the bug path, placement, and known wrong results need a reviewer.
exit 0
```

Judged by hand: the TC takes the bug path, every verdict label matches its condition, there is no answer file, and there is no known wrong result.

## Minor notes (not blocking)

- **M-7:** commit `17ce291223` starts with "Fix testcase". The rule says that a change after review starts with the word of the earlier commit, here "Add", and that each message says why. The squash message replaces both commit messages, so leave the pushed history alone. The usual title form is `[CBRD-27266] Add testcase for ...`, without "shell".
- **M-8:** no verdict requires `Num_data_page_flushed` to be above 0. Scenario 4 checks that it is 0, and `get_stat_val` also returns 0 for a missing name. Checking `flushed > 0` in scenario 1 would show that the counter works.
- **M-9:** scenario 5 keeps `log_buffer_size=2M` from scenario 4. It does not affect the checks. Setting it explicitly would make the scenario independent.
- **M-10:** description item 1 says that the "timers remain 0", but the script checks one page counter, `Num_flush_flush_per_page`.

## Limits

- Two engine failure paths were checked by reading only: the decryption failure in `pgbuf_claim_bcb_for_fix ()`, and the write failure in `dwb_write_block ()`, which ends in `assert (false)` on debug builds.
- `gha-ci` was still running for this head. Its builds and `test_medium` had passed. It is not part of this verdict.

## Coverage and method

| Scope | Reviewer | Result |
| --- | --- | --- |
| Engine and unit tests | Not repeated, because the commit is the same | First report applies |
| Revised TC and TC PR body | New independent reviewer (Sonnet), and the coordinator | T-4, T-5, M-7 to M-10 |

- **Candidates of the new reviewer that were not accepted:**
  - "Verdict 1 does not show that the DWB is on." Scenario 2 turns the DWB off and gets equal counts, where scenario 1 gets about 5,700 and 8,900. If the setting were ignored, verdict 3 would fail.
  - "Verdict 2 can pass without a victim flush." Scenario 3 runs the same load and requires the same counter to be above 0.
  - "Verdict 17 may pass without the fix if vacuum makes a page dirty." Not shown. It was NOK in each of the three runs without the fix, counting the first report.
- **Budget:** one reviewer with a target of 8 minutes and no hard cap. It finished.
