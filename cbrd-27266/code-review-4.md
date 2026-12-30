# Code Review Report 4: CUBRID/cubrid#9655 (CBRD-27266)

**Goal:** review PR #9655 again at the same engine commit, after the third revision of its testcase (TC) PR.

**Result:** no confirmed finding remains, in the engine change or in the TC. All findings of the earlier reports are fixed. This does not prove that the PR is safe to merge. One condition must be checked at merge: the Fix Version of the issue, see [Placement](#placement-check-the-fix-version-at-merge).

| Item | Value |
| --- | --- |
| Verdict | `no-confirmed-findings` |
| Follow-up review required | `no` |
| Confirmed findings | P0 0, P1 0, P2 0, P3 0. Blocking: 0. |
| Base (also the merge base) | `8b2422b25c0af3f3ea77cc80012cbf27345e3d69` |
| Head | `3ccc8131302a486464eb90d77eb0a116f695c7d2`, the same commit as in the first three reports |
| TC PR heads | [private-ex#6394](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/6394) `777369385591f9c62171e64d85aef653614ecba8` (1 file, was `bc366bd012`), cubrid-testcases#5593 `17db276f20` (0 files) |
| Reviewed | 2026-12-30 |

## Status of earlier findings

| Finding | Status |
| --- | --- |
| T-6: the TC passes even when its SQL fails | Fixed at all six places. Five kinds of broken SQL each stop the TC, see below. |
| M-11: squash message says "DWB ON/OFF" for `flushed > 0` | Fixed. The text now matches the script. |
| M-12: verdict 1 does not show that the DWB is on | Fixed. It now requires `iowrites > writes`. |
| M-13: scenario 2 reads the log again after the stop | Fixed. The verdict uses the pair of values that satisfied the wait. |
| M-14: scenario 4 does not wait for a sample after the load | Fixed |
| T-1 to T-5 | Fixed in earlier revisions |

## Do the TC's own checks work?

The third report found that a broken setup could pass. This round therefore broke the TC on purpose, one change per copy, on the debug build of the head. Every copy turned NOK where it should.

| Change to the TC | Result |
| --- | --- |
| `INSERT` of scenario 5 fails (28 of 28 OK in the previous revision) | Stops in scenario 5 |
| `SELECT` of scenario 5 fails | Stops in scenario 5 |
| `INSERT` of scenario 1 has a syntax error | Stops in scenario 1 |
| `UPDATE` of scenarios 1 to 3 fails (28 of 28 OK in the previous revision) | Stops in scenario 1 |
| Last `UPDATE` of scenario 4 fails | Stops in scenario 4 |
| DWB stays off in scenario 1 | Verdict 1 NOK, 5873 and 5873 |
| DWB stays on in scenario 2 | Verdict 3 NOK, 6399 and 10189 |
| `extended_statistics_activation=31` is not applied in scenario 3 | Verdict 4 NOK, `Num_flush_flush_per_page` is 0 |

## Execution evidence

All runs are on x86-64 Linux with GCC builds. The build without the fix is `6e5c5aea89`, six commits before the base.

| Check | Without the fix | Head, debug | Head, release |
| --- | --- | --- | --- |
| Shell TC `cbrd_27266` at `7773693855` | NOK in verdicts 1, 3, 5, 17. The other 24 are OK. | 4 of 4 runs pass | 4 of 4 runs pass |
| `cbrd_22803`, `cbrd_20145_1`, `cbrd_20145_2` | Not run | Pass ([first report](code-review.md)) | Pass ([second report](code-review-2.md)) |
| Unit tests `test_pgbuf_stats*` (3) | Fail with the counter changes reverted (first report) | Pass (first report) | Not run |

The results match the TC PR body. The engine commit did not change, so the [engine analysis of the first report](code-review.md#engine-change-what-makes-it-safe) still applies.

## Placement: check the Fix Version at merge

[The rule](https://github.com/CUBRID/cubrid-testcases-private-ex/blob/59a85ff8634ea63e3f4b927915c82433f02f1f64/shell/rules/writing-rules.md) takes the directory from the Fix Version of the issue, and from the Planned Version only when there is no Fix Version. CBRD-27266 has no Fix Version and is planned for `huckleberry`. Today the letter of the rule therefore gives `_41_huckleberry/`, and two earlier reviewers reported `_40_guava/` as a breach.

This report does not count it as one. The PR merges into `develop`, which is `guava`, and the rule says that the Fix Version "records where the change went in after it was made". **The directory is right only if the issue gets the Fix Version `guava` at merge.** Otherwise the TC must move.

## Minor notes (not blocking)

- **M-15:** the comment "Record number of writes in statistics" at [page_buffer.c:12210](https://github.com/CUBRID/cubrid/blob/3ccc8131302a486464eb90d77eb0a116f695c7d2/src/storage/page_buffer.c#L12210) now stands above code that only chooses the write mode. This PR moved the counter to the success branch below it. Drop that first line if the file changes again. It is not worth a new push alone.
- **M-4 (open, after merge):** the manual should move `Num_data_page_writes` out of the list for `extended_statistics_activation` flag 16. The TC PR body lists this as follow-up.
- **M-5 (watch):** `cbrd_20145_2` expects `Num_data_page_writes = 0` on an idle server. Mask that line if it ever fails.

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
cubrid-tc-rules-check origin/tc/pr-9655 (7773693855) vs origin/develop (merge-base 59a85ff863)
PASS: 0 error(s), 0 warning(s), 0 waived, 1 TC file(s) checked, 0 skipped
Format only: label truth, the bug path, placement, and known wrong results need a reviewer.
exit 0
```

Judged by hand: the TC takes the bug path, every verdict label and description item matches its check, the statements in the PR body match the script and the unit tests, there is no answer file, and there is no known wrong result.

## Limits

- Two engine failure paths were checked by reading only: the decryption failure in `pgbuf_claim_bcb_for_fix ()`, and the write failure in `dwb_write_block ()`. The TC PR body says so too.
- `gha-ci: test_shell` was still running for this head. The builds and the other suites had passed. CI is not part of this verdict.
- The coordinator alone reviewed this last TC change of about 30 lines. An independent reviewer had read the whole previous revision for the third report.
