# Code Review Report: CUBRID/cubrid#9655 (CBRD-27266)

> **Superseded for the testcase PR.** The [second report](code-review-2.md) reviews the revised testcase, adds two findings and withdraws M-3. The engine analysis below still applies.

**Goal:** find defects that PR #9655 introduces or exposes, and review its linked testcase (TC) PR against the shell rulebook.

**Result:** the engine change has no confirmed defect. The shell TC in [cubrid-testcases-private-ex#6394](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/6394) breaks rulebook rules in three places, and these block the PR. The fixes belong in the TC script and its PR body. No engine change is needed.

| Item | Value |
| --- | --- |
| Verdict | `changes-required` (TC PR only) |
| Follow-up review required | `no`. A re-check of the TC fix is enough. |
| Confirmed findings | P0 0, P1 0, P2 1, P3 2. All 3 are blocking, because a confirmed rulebook breach blocks. |
| Base (also the merge base) | `8b2422b25c0af3f3ea77cc80012cbf27345e3d69` |
| Head | `3ccc8131302a486464eb90d77eb0a116f695c7d2` |
| Patch SHA-256 (`git diff` base to head) | `5817adebae987735f60013e2227dbd74a95be97d78a41035fd1589b0f167789b` |
| TC PR heads | private-ex#6394 `2a73bc6931170446bcaf4d67f1147be45d6ee38a` (1 file), cubrid-testcases#5593 `17db276f20` (0 files) |
| Reviewed | 2026-12-30 |

**Previous head.** The review started at `cff0c1244cd6ab98cc3744e471c366929b11fe96` and stopped without a verdict when the PR moved, so there were no earlier blocking findings to re-check. The new head is a pure rebase: `git range-diff` shows the commit as equal, and both diffs have patch-id `bdf11fa61bba4eb3379d3e988c5e584f16589640`. Of the six develop commits in between, only CBRD-29108 touches a changed file (`page_buffer.c`). It does not interact with this change, and neither do CBRD-29102 and CBRD-29103, which change server shutdown.

## Confirmed findings

### T-1 (P2, rulebook): the TC PR body claims a check that the TC does not have

- **Where:** [private-ex#6394](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/6394) body, "New cases" bullet. It ends with "and DWB-hit `Num_data_page_ioreads`".
- **Evidence:** `git show 2a73bc693:shell/_40_guava/cbrd_27266/cases/cbrd_27266.sh | grep -ci ioreads` prints `0`. Only the engine unit test `test_pgbuf_stats_server.cpp` covers a DWB (double write buffer) hit.
- **Impact:** the bullet is inside the squash-message block, so the false claim becomes the commit message on `develop`. A reader would believe that the `ioreads` change has a shell regression test.
- **The same body also omits what the rulebook asks for:**
  - [Test perspectives](https://github.com/CUBRID/cubrid-testcases-private-ex/blob/59a85ff8634ea63e3f4b927915c82433f02f1f64/shell/rules/test-perspectives.md): "Cover every scenario and acceptance criterion of the issue, and write in the TC PR why you leave any of them out." The temporary-volume path, the hit ratio and failed reads or writes are not in the TC, and the body does not say so.
  - [shell/AGENTS.md](https://github.com/CUBRID/cubrid-testcases-private-ex/blob/59a85ff8634ea63e3f4b927915c82433f02f1f64/shell/AGENTS.md): run a bug-fix TC on a build without the fix as well, and "write both results in the TC PR". The body gives only the PASS results, while the TC description says "Before fix: ...".
- **Fix:** remove the `ioreads` phrase or add the check. Say which items only the unit tests cover. Add the result without the fix, which this review measured: NOK for verdicts 1, 3, 5 and 17, OK for the other 24.

### T-2 (P3, rulebook): four scenarios share one table

- **Where:** [lines 92-93](https://github.com/CUBRID/cubrid-testcases-private-ex/blob/2a73bc6931170446bcaf4d67f1147be45d6ee38a/shell/_40_guava/cbrd_27266/cases/cbrd_27266.sh#L92-L93) (scenarios 1 to 3) and [line 270](https://github.com/CUBRID/cubrid-testcases-private-ex/blob/2a73bc6931170446bcaf4d67f1147be45d6ee38a/shell/_40_guava/cbrd_27266/cases/cbrd_27266.sh#L270) (scenario 5).
- **Rule:** [writing rules](https://github.com/CUBRID/cubrid-testcases-private-ex/blob/59a85ff8634ea63e3f4b927915c82433f02f1f64/shell/rules/writing-rules.md), "Give each scenario of a TC its own object names and settings." The rule's example forbids using one table `t` in two scenarios.
- **Impact:** scenario 5 reads the table that scenario 3 left behind. A change to scenario 3's load changes what scenario 5 tests, and scenario 5 cannot be understood or run alone.
- **Fix:** use one table per scenario, for example by passing the name to `run_write_load_with_statdump`, and load scenario 5's own data.

### T-3 (P3, rulebook): three smaller rule breaches in the script

| Lines | Rule | Current code | Fix |
| --- | --- | --- | --- |
| [151](https://github.com/CUBRID/cubrid-testcases-private-ex/blob/2a73bc6931170446bcaf4d67f1147be45d6ee38a/shell/_40_guava/cbrd_27266/cases/cbrd_27266.sh#L151) | Create the database with `--db-volume-size=20M --log-volume-size=20M` unless the TC tests a size | 64M and 32M, with no reason given | Use 20M and 20M. A copy with only this change passed 28 of 28 verdicts in this review. |
| [166](https://github.com/CUBRID/cubrid-testcases-private-ex/blob/2a73bc6931170446bcaf4d67f1147be45d6ee38a/shell/_40_guava/cbrd_27266/cases/cbrd_27266.sh#L166), [186](https://github.com/CUBRID/cubrid-testcases-private-ex/blob/2a73bc6931170446bcaf4d67f1147be45d6ee38a/shell/_40_guava/cbrd_27266/cases/cbrd_27266.sh#L186), [201](https://github.com/CUBRID/cubrid-testcases-private-ex/blob/2a73bc6931170446bcaf4d67f1147be45d6ee38a/shell/_40_guava/cbrd_27266/cases/cbrd_27266.sh#L201), [255](https://github.com/CUBRID/cubrid-testcases-private-ex/blob/2a73bc6931170446bcaf4d67f1147be45d6ee38a/shell/_40_guava/cbrd_27266/cases/cbrd_27266.sh#L255), [281](https://github.com/CUBRID/cubrid-testcases-private-ex/blob/2a73bc6931170446bcaf4d67f1147be45d6ee38a/shell/_40_guava/cbrd_27266/cases/cbrd_27266.sh#L281) | Use a range for a count only "with the reason in a comment" | `-gt 0`, `-ge` without a comment | Add one comment per check that says why the count varies |
| [105](https://github.com/CUBRID/cubrid-testcases-private-ex/blob/2a73bc6931170446bcaf4d67f1147be45d6ee38a/shell/_40_guava/cbrd_27266/cases/cbrd_27266.sh#L105), [246](https://github.com/CUBRID/cubrid-testcases-private-ex/blob/2a73bc6931170446bcaf4d67f1147be45d6ee38a/shell/_40_guava/cbrd_27266/cases/cbrd_27266.sh#L246) | "Put a command substitution into a variable before you test it with `[ ]`, and quote the variable" | `[ \$(grep -c ...) -gt N ]` unquoted inside `eval` | Quote it as in the rulebook's `wait_until` example: `eval '[ "$(grep -c ...)" -ge 2 ]'` |

None of these made a run fail in this review.

## Engine change: what makes it safe

| Changed behavior | Why it is safe | Evidence |
| --- | --- | --- |
| `Num_data_page_ioreads` now counts after the read and the TDE decryption ([page_buffer.c:9643](https://github.com/CUBRID/cubrid/blob/3ccc8131302a486464eb90d77eb0a116f695c7d2/src/storage/page_buffer.c#L9643)) | Failed reads and failed decryptions return earlier, and every completed load passes this line once. `Num_data_page_fetches` was already counted only on success, so a failed read no longer distorts the hit ratio. | Unit tests, run on both builds |
| `Num_data_page_iowrites` counts only after `fileio_write ()` succeeds ([page_buffer.c:12229](https://github.com/CUBRID/cubrid/blob/3ccc8131302a486464eb90d77eb0a116f695c7d2/src/storage/page_buffer.c#L12229)) | The retry through `start_copy_page` starts only when the DWB did not take the page, so nothing is counted twice | Unit test with a read-only volume |
| `dwb_write_block ()` adds the pages written before a failure ([double_write_buffer.cpp:2097](https://github.com/CUBRID/cubrid/blob/3ccc8131302a486464eb90d77eb0a116f695c7d2/src/storage/double_write_buffer.cpp#L2097)) | `count_writes` is reset after each earlier add, so the failure path adds only the remainder. The add does not touch the error state. | Source only, see [Limits](#limits) |
| `Num_data_page_writes` no longer needs the `PB_VICTIMIZATION` flag ([page_buffer.c:12278](https://github.com/CUBRID/cubrid/blob/3ccc8131302a486464eb90d77eb0a116f695c7d2/src/storage/page_buffer.c#L12278)) | It still counts only while someone watches statistics. The added cost is one counter add per flushed page. | Unit tests and shell TC, run on both builds |
| `SHOW PAGE BUFFER STATUS` uses the full victim mask ([page_buffer.c:19229](https://github.com/CUBRID/cubrid/blob/3ccc8131302a486464eb90d77eb0a116f695c7d2/src/storage/page_buffer.c#L19229)) | All three places that change the BCB flags adjust `count_vict_cand` with the same mask and zone test, so both numbers describe the same set when nothing changes | Unit test for three of the four mask flags |

**Consumers outside the diff.** Trace, slow-query logging, parallel and OOS statistics take a before/after difference in the thread that fixes the page, so the new position changes nothing for a successful read. Flush control and checkpoint do not read these counters.

**Recovery and HA: not applicable.** The change does not touch WAL order, dirty or flushing state, `oldest_unflush_lsa`, DWB write order or any log record. Nothing under `src/transaction` reads these counters.

## Execution evidence

"Reverted" is the head with only the counter and victim-mask changes taken back, so the new tests run against the old behavior. All builds are GCC debug with unit tests, on x86-64 Linux.

| Check | Reverted | Head |
| --- | --- | --- |
| `test_pgbuf_stats` | Fails | Pass |
| `test_pgbuf_stats_server_dwb` | Fails | Pass |
| `test_pgbuf_stats_server_nodwb` | Fails | Pass |
| Shell TC `cbrd_27266` | NOK in verdicts 1, 3, 5, 17 | 4 of 4 runs pass, 28 of 28 verdicts each |
| `test_pgbuf_conditional_latch_server`, `test_pgbuf_ordered_refix_server`, `test_pgbuf_oldest_unflush_lsa_server` | Not run | Pass, 3 runs |
| Shell TCs `cbrd_22803`, `cbrd_20145_1` | Not run | Pass |
| Shell TC `cbrd_20145_2` | Not run | Pass, 7 of 7 verdicts. See the note below. |

At the previous head, which has the same patch, the three new unit tests passed 15 more runs and the shell TC 6 more. `test_pgbuf_stats_server_dwb` also passed 12 consecutive runs in a session with two vacuum tests, because one reviewer suspected that vacuum could disturb its exact comparison.

**Note on `cbrd_20145_2`.** The first nine runs were NOK in verdict 2 only (0 of 10 JDBC threads ended). The cause was the test setup: the review build had no JDBC driver, and the first driver copied in (11.4.0.0078) was too old for this server. With driver 11.4.0.0116 all verdicts pass. Verdict 1, the only one that this change can affect, passed in all 10 runs.

**`writes` against `iowrites` with the DWB off.** Both reviewers were asked independently whether these can differ without a failed write. Both said yes, by the number of flushes in flight at the moment of the sample, because they are two separate counters. This is not an engine defect. The coordinator took 136 `statdump` samples while pages were being flushed, plus 12 one-second samples, with scenario 2's settings. None showed a difference.

## Static analysis

`cubrid-static-check 8b2422b25c 3ccc813130` exited 0. All changed files under `src/` were fully analyzed.

| Check | New |
| --- | --- |
| cppcheck (high-signal rules) | 0 |
| clang-tidy (`bugprone-*`) | 0 |
| Duplicated code (100+ tokens) | 0 |
| Function complexity (flag: +5, or a new function at 15 or more) | 0. The largest growth is `dwb_write_block`, 30 to 32. |

## TC rulebook check

```text
== cubrid-testcases
cubrid-tc-rules-check origin/tc/pr-9655 (17db276f20) vs origin/develop (merge-base ed935a3a5a)
PASS: 0 error(s), 0 warning(s), 0 waived, 0 TC file(s) checked, 0 skipped
Format only: label truth, the bug path, placement, and known wrong results need a reviewer.
exit 0
== cubrid-testcases-private-ex
cubrid-tc-rules-check origin/tc/pr-9655 (2a73bc6931) vs origin/develop (merge-base 59a85ff863)
PASS: 0 error(s), 0 warning(s), 0 waived, 1 TC file(s) checked, 0 skipped
Format only: label truth, the bug path, placement, and known wrong results need a reviewer.
exit 0
```

The checker covers format only. These points were judged by hand:

- **Bug path:** reached. Four verdicts turn NOK without the fix. Verdict 4 (statistics flag 31) passes on both builds and serves as the positive control.
- **Labels:** every verdict label matches its condition. One description item overstates its check, see M-2.
- **Placement:** no finding. The rule uses the Fix Version first and the Planned Version only without one. CBRD-27266 has no Fix Version yet and is planned for `huckleberry`, so today the letter of the rule points to `_41_huckleberry/`. One reviewer reported this as a breach. The coordinator disagrees: the PR merges into `develop`, which is `guava`, and [the PR that added the rule](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/4839) explains that the Fix Version decides because it records where the change went in. `_40_guava/` is right as long as the issue gets the Fix Version `guava` at merge.
- **Known wrong results:** none. The TC has no answer file.

## Minor notes (not blocking)

- **M-1:** scenario 2 requires `writes == iowrites` from the last sample without waiting for background flushing to stop, so a rare false NOK is possible. No run or sample showed it. Waiting with `wait_until` for a sample where the two are equal would remove the risk.
- **M-2:** description item 5 says that `Victim_candidate_pages` is "matching" the statdump value, but the check only requires both to be above 0. The runs show 961 against 962. Say "both above 0". The unit test checks equality.
- **M-3:** withdrawn. This note said that the commit subject must be "Add shell testcase for ...". That was wrong: the rulebook asks for "Add testcase for ...", which the commit has. See the [second report](code-review-2.md).
- **M-4:** the manual follow-up named in the PR should also move `Num_data_page_writes` out of the list for `extended_statistics_activation` flag 16 (`en` and `ko` `admin/admin_utils.rst`). The counter no longer needs that flag.
- **M-5:** `cbrd_20145_2` expects `Num_data_page_writes = 0` on an idle server, which the old flag guaranteed. A flush during that one `statdump` would now fail it. Its idle-server verdict passed in every run here. If it ever fails, mask that line.
- **M-6:** three cleanups in the script. Lines 216-218 and 247-249 repeat the steps of lines 86-89 and 107-109, so a function could hold them. The `< /dev/null` on lines 91, 220 and 269 has no effect, because the here-document replaces it. The `*.sql` in the `rm` on line 38 matches no file.

## Limits

- The new failure branch in `dwb_write_block ()` was not executed. It ends in `assert (false)`, so a debug build stops there. The reading of the source is straightforward and the effect is limited to a statistic.
- Release builds were not tested here. The PR reports passing runs on both build types.
- `gha-ci` was still pending for this head and is not part of this verdict.
- The issue's acceptance criteria also ask for a definition table of the metrics. The PR leaves that to the manual follow-up.

## Coverage and method

| Path | Reviewer | Result |
| --- | --- | --- |
| `page_buffer.c`, `double_write_buffer.cpp`, `show_meta.c` | Engine reviewer (Opus): systems, concurrency, recovery, HA | No finding |
| Counter cost, other testcases that read these counters | Tests reviewer (Sonnet): storage and performance | No finding |
| `unit_tests/oos` (3 files) | Tests reviewer | No finding. Its prediction of which assertions fail on the old code matched the reverted build. |
| Shell TC and TC PR body | Tests reviewer and coordinator | T-1 to T-3, M-1 to M-3, M-6 |
| `writes` against `iowrites` (shared question) | Both, independently | Same answer |

- **Candidates dropped:** 3, all from the tests reviewer. The placement breach, for the reason given above. "Scenario 1 also passes with the DWB off": the TC does not claim to tell the two modes apart there. "Only the SHOW checks run in standalone mode": the other scenarios test server statistics through `statdump`, which needs a server.
- **Merged:** the missing no-fix result and omission note went into T-1. The scenario 2 timing risk was reported as P3 and is kept as M-1, because no run reproduced it.
- **Budget:** two reviewers with a target of about 15 minutes each and no hard cap. Both finished. Neither was restarted.
