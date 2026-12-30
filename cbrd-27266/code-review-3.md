# Code Review Report 3: CUBRID/cubrid#9655 (CBRD-27266)

**Goal:** review PR #9655 again at the same engine commit, after the second revision of its testcase (TC) PR.

**Result:** the engine change still has no confirmed defect, and both findings of the [second report](code-review-2.md) are fixed. One new finding blocks the PR: the TC does not notice when its SQL fails. With the data load of scenario 5 broken on purpose, all 28 verdicts were still OK. The fix is one extra check on six lines of the TC. No engine change is needed.

| Item | Value |
| --- | --- |
| Verdict | `changes-required` (TC PR only) |
| Follow-up review required | `no`. A re-check of this fix is enough. |
| Confirmed findings | P0 0, P1 0, P2 1, P3 0. It is blocking. |
| Base (also the merge base) | `8b2422b25c0af3f3ea77cc80012cbf27345e3d69` |
| Head | `3ccc8131302a486464eb90d77eb0a116f695c7d2`, the same commit as in the first two reports |
| TC PR heads | [private-ex#6394](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/6394) `bc366bd0123795f573790a7f072ada458a09b76b` (1 file, was `17ce291223`), cubrid-testcases#5593 `17db276f20` (0 files) |
| Reviewed | 2026-12-30 |

## Confirmed finding

### T-6 (P2, rulebook): the TC passes even when its SQL fails

- **Where:** the six exit-code checks after a `csql` here-document, on lines [149](https://github.com/CUBRID/cubrid-testcases-private-ex/blob/bc366bd0123795f573790a7f072ada458a09b76b/shell/_40_guava/cbrd_27266/cases/cbrd_27266.sh#L149), [164](https://github.com/CUBRID/cubrid-testcases-private-ex/blob/bc366bd0123795f573790a7f072ada458a09b76b/shell/_40_guava/cbrd_27266/cases/cbrd_27266.sh#L164), [302](https://github.com/CUBRID/cubrid-testcases-private-ex/blob/bc366bd0123795f573790a7f072ada458a09b76b/shell/_40_guava/cbrd_27266/cases/cbrd_27266.sh#L302), [322](https://github.com/CUBRID/cubrid-testcases-private-ex/blob/bc366bd0123795f573790a7f072ada458a09b76b/shell/_40_guava/cbrd_27266/cases/cbrd_27266.sh#L322), [342](https://github.com/CUBRID/cubrid-testcases-private-ex/blob/bc366bd0123795f573790a7f072ada458a09b76b/shell/_40_guava/cbrd_27266/cases/cbrd_27266.sh#L342) and [352](https://github.com/CUBRID/cubrid-testcases-private-ex/blob/bc366bd0123795f573790a7f072ada458a09b76b/shell/_40_guava/cbrd_27266/cases/cbrd_27266.sh#L352).
- **Cause:** `csql` returned 0 after a failed statement when it read the SQL from a here-document. `[ $? -eq 0 ] || abort_test` therefore does not catch SQL errors.
- **Rule:** [test perspectives](https://github.com/CUBRID/cubrid-testcases-private-ex/blob/59a85ff8634ea63e3f4b927915c82433f02f1f64/shell/rules/test-perspectives.md), "Check that each setup step succeeded before the main check. When creating a user or a database, starting a server, or loading data fails, the main check can still pass by chance and report a feature that the TC never tested."
- **Evidence:** copies of the TC with one kind of SQL statement broken on purpose, on the debug build of the head.

| Broken statement | TC as submitted | With the fix below |
| --- | --- | --- |
| `INSERT` of scenario 5 | **28 of 28 OK.** `Victim_candidate_pages` was 55, where a real scan gives about 961. | Aborts in scenario 5 and shows the SQL error |
| `UPDATE` of scenarios 1 to 3 | **28 of 28 OK** | Aborts in scenario 1 |
| `INSERT` of scenario 2 | NOK in verdict 3, but `csql` returned 0 and the setup check did not fire | Not run |
| All `UPDATE`s of scenario 4 | NOK, "checkpoint did not finish in s4", which hides the real cause | Not run |

- **Impact:** scenario 5 can report OK for a cold scan of a table that has no rows. If a later change breaks this SQL, the TC stays green and no longer tests what it describes. The SQL works today, so current results are valid.
- **Fix:** also look for an error in the log, at all six places:

```bash
[ $? -eq 0 ] && ! grep -q "^ERROR" "${sql_log}" || abort_test "${sql_log}"
```

  `shell/_40_guava/cbrd_27417` already uses this pattern. With this change the TC passed 2 debug and 2 release runs, and it was still NOK in verdicts 1, 3, 5 and 17 without the engine fix.
- **Note:** the earlier revisions had the same problem, and the first two reports missed it. Their reviewers had concluded from the source that `csql` reports the error. Running it showed that it does not.

## Status of earlier findings

| Finding | Status |
| --- | --- |
| T-4: background `statdump` survives | Fixed. In 4 runs with extra logging no `statdump` was left after the stop, and the log of scenario 2 did not grow in the next 4 seconds. |
| T-5: body claims a TDE decryption test | Fixed. The body now says "verified by code inspection only", and is exact about the mask flags and the hit ratio. |
| M-7 to M-10: title, `flushed > 0`, `log_buffer_size`, wording | Fixed. `Num_data_page_flushed` in scenario 1 was above 5,000 in every run, so the new check has a wide margin. |
| T-1, T-2, T-3 | Fixed in the previous revision |

## Minor notes (not blocking)

- **M-11:** the squash message says that the TC checks `Num_data_page_flushed > 0` "with DWB ON/OFF". Only scenario 1 (DWB ON) checks it. Say "with DWB ON".
- **M-12:** verdict 1 accepts `iowrites >= writes`, so it would also pass with the DWB off. Scenario 2 shows the effect of the setting by requiring equal counts. `iowrites > writes` in scenario 1 would show it directly. The runs give about 8,400 against 5,500.
- **M-13:** scenario 2 still reads the log once more after `statdump` is killed. If the kill lands while a sample is being written, the two values could come from different samples. The window is very short and no run showed it. Keeping the values that satisfied the wait would close it.
- **M-14:** scenario 4 stops `statdump` as soon as a checkpoint is counted, without waiting for a sample after the load. A victim flush in the last second would be missed by the `flushed == 0` check. Scenarios 1 to 3 already have such a wait.
- **Placement:** unchanged from the [second report](code-review-2.md#placement-needs-a-check-at-merge). `_40_guava/` is right only if CBRD-27266 gets the Fix Version `guava` at merge. Today it has no Fix Version and is planned for `huckleberry`.

## Execution evidence

All runs are on x86-64 Linux with GCC builds. The build without the fix is `6e5c5aea89`, six commits before the base.

| Check | Without the fix | Head, debug | Head, release |
| --- | --- | --- | --- |
| Shell TC `cbrd_27266` at `bc366bd012` | NOK in verdicts 1, 3, 5, 17. The other 24 are OK. | 6 of 6 runs pass | 6 of 6 runs pass |
| `cbrd_22803`, `cbrd_20145_1`, `cbrd_20145_2` | Not run | Pass (first report) | Pass (second report) |
| Unit tests `test_pgbuf_stats*` (3) | Fail with the counter changes reverted (first report) | Pass (first report) | Not run |

Two of the six runs on each build used the copy with extra logging. The results match the TC PR body. The engine commit did not change, so the engine analysis of the [first report](code-review.md#engine-change-what-makes-it-safe) still applies.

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
cubrid-tc-rules-check origin/tc/pr-9655 (bc366bd012) vs origin/develop (merge-base 59a85ff863)
PASS: 0 error(s), 0 warning(s), 0 waived, 1 TC file(s) checked, 0 skipped
Format only: label truth, the bug path, placement, and known wrong results need a reviewer.
exit 0
```

Judged by hand: the TC takes the bug path, every verdict label matches its condition, there is no answer file, and there is no known wrong result.

## Limits

- Two engine failure paths were checked by reading only: the decryption failure in `pgbuf_claim_bcb_for_fix ()`, and the write failure in `dwb_write_block ()`.
- `gha-ci: test_shell` was still running for this head. The builds and the other suites had passed. CI is not part of this verdict.

## Coverage and method

| Scope | Reviewer | Result |
| --- | --- | --- |
| Engine and unit tests | Not repeated, because the commit is the same | First report applies |
| Whole TC script and TC PR body | New independent reviewer (Opus), and the coordinator | T-6, M-11 to M-14 |

- **Changed from the reviewer's rating:** M-12 was reported as a P2 rulebook breach. The rule asks for "a verdict" that shows the difference a setting makes, and verdict 3 does that for the DWB setting.
- **Budget:** one reviewer with a target of 6 minutes and no hard cap. It finished.
