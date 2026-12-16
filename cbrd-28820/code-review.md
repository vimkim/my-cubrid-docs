# CBRD-28820 PR #9275 code review (93de184f0a)

- PR: https://github.com/CUBRID/cubrid/pull/9275 (vimkim, `CBRD-28820` → `develop`, draft)
- Head: `93de184f0ab5a18923eb21a873f91ffe1854a242`
- Base and merge base: `075eb7beb7b5dcd783d8fe1c84b5d7bac547896b`
- Comparison: `git diff 075eb7beb7b5dcd783d8fe1c84b5d7bac547896b 93de184f0ab5a18923eb21a873f91ffe1854a242`. 6 files, +359/-23. Patch SHA-256 `a32aa4f59267823c0124ffba3db1e9ee7028a7348224a802ea47b29e10884b62`.
- Shell TC: [cubrid-testcases-private-ex#5884](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/5884) at `b0d56fb2b3ad4c3ce3e1df1640fcdf580b21bbaf`, 1 file, +275.
- SQL TC: [cubrid-testcases#5132](https://github.com/CUBRID/cubrid-testcases/pull/5132) at `a050ba401cb487d1ac7e148b7b8fb63761b588d9`, no changed file.
- Gate: cubrid-pr-flow review attempt 1, 2026-12-16
- Coverage: [code-review-coverage.md](code-review-coverage.md)

## Verdict

**Changes required** (`changes-required`). Blocking count: 2. Follow-up review required: no. A new head needs only a check of the changed lines.

- **The engine change is sound.** It does not change product behavior, and the new unit test does its job. It passed every run on the pinned build and failed every run when I reverted the CBRD-27858 ordering.
- **The two blocking items are in the shell TC.** Both are breaches of the testcase repository's rulebook. The review gate counts any confirmed breach as blocking, whatever its impact. Neither makes the TC give a wrong result today.
- **Three items do not block.** Two are timing assumptions that can make the unit test fail on a correct engine. One is a wrong numbering in the TC description.

| ID | Priority | Blocking | Finding |
| --- | --- | --- | --- |
| [T-1](#t-1) | P3 | Yes (rulebook) | The relocated-row ROLLBACK scenario runs only in client-server mode |
| [T-2](#t-2) | P3 | Yes (rulebook) | Two `[ ]` tests take a command substitution directly, and one count uses a range without a reason |
| [E-1](#e-1) | P3 | No | The unit test stops waiting when the last chunk is gone, then expects the whole chain to be gone |
| [E-2](#e-2) | P3 | No | The unit test reports a lost home record if its thread stalls for more than 1 second |
| [T-3](#t-3) | P3 | No | Items 5 to 10 of the TC description do not match verdicts 5 to 10 |

## Blocking findings

### T-1

**The relocated-row ROLLBACK scenario runs only in client-server mode.**

- **Location:** [`cbrd_28820.sh` lines 217-221](https://github.com/CUBRID/cubrid-testcases-private-ex/blob/b0d56fb2b3ad4c3ce3e1df1640fcdf580b21bbaf/shell/_40_guava/cbrd_28820/cases/cbrd_28820.sh#L217-L221). `relocated_update` always connects to the running server.
- **Rule:** [test perspectives](https://github.com/CUBRID/cubrid-testcases-private-ex/blob/b0d56fb2b3ad4c3ce3e1df1640fcdf580b21bbaf/shell/rules/test-perspectives.md), "When the feature works in client-server mode and in standalone mode, run the scenario in both. The two modes run different engine code."
- **Why it matters here:** the engine code does differ. For a relocated row, an MVCC update calls `heap_oos_log_update_drop` and leaves the old value to vacuum. A standalone update calls `heap_oos_delete_unreferenced` and removes it at COMMIT ([`heap_file.c` lines 33140-33161](https://github.com/CUBRID/cubrid/blob/93de184f0ab5a18923eb21a873f91ffe1854a242/src/storage/heap_file.c#L33140-L33161)). A ROLLBACK must discard both. No scenario runs the standalone branch for a relocated row. The TC covers standalone mode only for the failed UPDATE (scenario 2), and the TC PR body does not say why scenario 3 leaves it out.
- **Not an engine defect:** I ran the three ROLLBACK cases in standalone mode on the pinned debug build. Each gave the right result:

  | Case | OOS records before / in transaction / after ROLLBACK | Relocated rows | Old row value found |
  | --- | --- | --- | --- |
  | `r_same` | 1 / 2 / 1 | 1 / 1 / 1 | yes |
  | `r_home` | 1 / 2 / 1 | 1 / 0 / 1 | yes |
  | `r_move` | 1 / 2 / 1 | 1 / 1 / 1 | yes |

  `cubrid checkdb -S` returned 0.
- **Fix:** give `create_relocated`, `forward_page`, and `relocated_update` a csql mode argument, as `create_rows` and `update_rows` have, and run the cases with `-S` after the server stops. In standalone mode the commit control ends with 1 OOS record without vacuum.

### T-2

**Two `[ ]` tests take a command substitution directly, and one count uses a range without a reason.**

- **Locations:** [line 146](https://github.com/CUBRID/cubrid-testcases-private-ex/blob/b0d56fb2b3ad4c3ce3e1df1640fcdf580b21bbaf/shell/_40_guava/cbrd_28820/cases/cbrd_28820.sh#L146), [line 195](https://github.com/CUBRID/cubrid-testcases-private-ex/blob/b0d56fb2b3ad4c3ce3e1df1640fcdf580b21bbaf/shell/_40_guava/cbrd_28820/cases/cbrd_28820.sh#L195), and [line 207](https://github.com/CUBRID/cubrid-testcases-private-ex/blob/b0d56fb2b3ad4c3ce3e1df1640fcdf580b21bbaf/shell/_40_guava/cbrd_28820/cases/cbrd_28820.sh#L207).
- **Rules:** [writing rules](https://github.com/CUBRID/cubrid-testcases-private-ex/blob/b0d56fb2b3ad4c3ce3e1df1640fcdf580b21bbaf/shell/rules/writing-rules.md):
  - "Put a command substitution into a variable before you test it with `[ ]`, and quote the variable with a default value inside the test."
  - "Compare a count with `-eq`, and use a range only for a count that a restart, a retry, or timing can change, with the reason in a comment."
- **Impact:** form only. Lines 146 and 195 quote the substitution and compare strings, so an empty result takes the abort path. Line 207 accepts any growth of `Oos_num_user_pages`.
- **Evidence:** the page count went from 3 to 4 in both the debug and the release run, so an exact comparison is possible.
- **Fix:**
  - `recs=$(oos_stat $1 Oos_num_recs)`, then `[ "${recs:-0}" -eq 1 ]`. Do the same on line 195 with 4.
  - Compare the page counts exactly, or keep the range and state in a comment what can change the count.

The format checker does not look at these rules. It reports 0 errors (see [TC rule check](#tc-rule-check)).

## Non-blocking findings

### E-1

**The unit test stops waiting when the last chunk is gone, then expects the whole chain to be gone.**

- **Location:** [`test_oos_real_vacuum_server.cpp` lines 3159-3166](https://github.com/CUBRID/cubrid/blob/93de184f0ab5a18923eb21a873f91ffe1854a242/unit_tests/oos/test_oos_real_vacuum_server.cpp#L3159-L3166).
- **Cause:**
  1. `oos_delete_chain` deletes from the last chunk to the head and holds no latch between chunks ([`oos_file.cpp` line 4448](https://github.com/CUBRID/cubrid/blob/93de184f0ab5a18923eb21a873f91ffe1854a242/src/storage/oos_file.cpp#L4448)).
  2. `oos_unreadable` reads the whole chain, so it returns true as soon as the last of the 4 chunks is gone.
  3. The home slot is already removed by then, because vacuum releases the heap pages before the reclaim.
  4. The wait ends, and `EXPECT_EQ (oos_live_recs (), 0)` can count the chunks that are still there.
- **Reproduction:** I added only a 300 ms sleep between chunk deletes and changed no logic. The test failed 5 of 5 runs:

  ```text
  test_oos_real_vacuum_server.cpp:3166: Failure
  Expected equality of these values:
    oos_live_recs ()
      Which is: 3
    0
  the rerun left chunks of the chain
  ```
- **Likelihood:** low. The unmodified test passed all of my runs. The 100 ms poll must land inside a very short delete. The message would wrongly point to a leak.
- **Fix:** wait for the head chunk. It is deleted last, so a missing head means that the chain is gone. With `oos_chunk_exists` on the head in place of `oos_unreadable`, the test passed 5 of 5 runs on the same slowed engine.
- **Older code:** `OosRealVacuumReclaimHold` has the same pattern at [lines 2729-2731](https://github.com/CUBRID/cubrid/blob/93de184f0ab5a18923eb21a873f91ffe1854a242/unit_tests/oos/test_oos_real_vacuum_server.cpp#L2729-L2731). This PR did not add it.

### E-2

**The unit test reports a lost home record if its thread stalls for more than 1 second.**

- **Location:** [lines 3134-3138](https://github.com/CUBRID/cubrid/blob/93de184f0ab5a18923eb21a873f91ffe1854a242/unit_tests/oos/test_oos_real_vacuum_server.cpp#L3134-L3138).
- **Cause:** the comment says that the forward page latch "also keeps the rerun of the log block away from the row". It prevents the removal, but not a latch on the home page. The rerun starts 1 second after the interrupted run. It latches the home page and then waits for the forward page, which the test holds. `slot_contents (heap_oid, true)` tries for 2 seconds and returns type -1.
- **Reproduction:** with a 1.5 second sleep right after the `pgbuf_ordered_fix` of the forward page, the test failed 5 of 5 runs at line 3138 with `(-1, "")` and "the abort did not restore the home record".
- **Likelihood:** low. It needs a stall of about 1 second between two adjacent statements.
- **Fix:** report type -1 as "the home page stayed busy" so that the message is not misleading, and correct the comment.

### T-3

**Items 5 to 10 of the TC description do not match verdicts 5 to 10.**

- **Location:** [description lines 17-25](https://github.com/CUBRID/cubrid-testcases-private-ex/blob/b0d56fb2b3ad4c3ce3e1df1640fcdf580b21bbaf/shell/_40_guava/cbrd_28820/cases/cbrd_28820.sh#L17-L25) against the [call order at lines 217-236](https://github.com/CUBRID/cubrid-testcases-private-ex/blob/b0d56fb2b3ad4c3ce3e1df1640fcdf580b21bbaf/shell/_40_guava/cbrd_28820/cases/cbrd_28820.sh#L217-L236).
- **Evidence:** the script runs scenario 3 before scenario 2. In the trace of my run, verdicts 5 to 8 are `r_same`, `r_home`, `r_move`, and `r_ok`, and verdicts 9 and 10 are `g_bad` and `g_ok`. The description gives 5 and 6 to `g_bad` and `g_ok`, and 7 to 10 to the `r_` tables.
- **Impact:** CI prints only `cbrd_28820-5 : NOK` and the message. A reader who looks up item 5 in the description goes to the wrong scenario.
- **Fix:** renumber the scenarios in the order they run. The fix for T-1 changes this list anyway.

## What I verified

### The unit test catches the defect it targets

The ticket requires that the test fail on a build that reverts the CBRD-27858 fix. I unfixed the forward page right after its vacuum record is logged and before the reclaim intent, and changed nothing else.

| Build | Result | What the test reported |
| --- | --- | --- |
| Pinned head, ctest environment | 30 of 30 passed | — |
| Forward page released early (CBRD-27858 reverted) | 5 of 5 failed | Line 3135: "the forward page was free while the removal of the row could still be rolled back" |
| Correct engine, 300 ms between chunk deletes | 5 of 5 failed | E-1 |
| Correct engine, 1.5 s stall in the test thread | 5 of 5 failed | E-2 |
| 300 ms between chunk deletes, with the E-1 fix | 5 of 5 passed | — |

The changed builds were side copies. The submitted source was not edited.

### The shell TC reaches its paths

- It passed with 13 of 13 OK verdicts on both the debug and the release build of the pinned head, in about 20 seconds each. I checked the result artifacts, not only the exit status.
- The record counts inside the transaction (7 and 2) prove that new OOS values were written. The counts after the failure or ROLLBACK (4 and 1) prove that the new values were removed and the old ones kept.
- The forward page and relocated-row checks show the same-page, home, and moved cases separately.
- Placement is right: the ticket is a Sub-task with the planned version `guava`, which maps to `_40_guava`.

### Product behavior does not change

- In a release build, `FI_TEST` is the constant `NO_ERROR` and `FI_SET` is empty. The hook exists only with `CUBRID_UNIT_TEST_ENABLED`.
- In a debug build, the failure needs code 800001 in `fault_injection_ids`. The code is in no fault injection group.
- The release build with `-Werror` succeeded, and so did the release unit-test build of this test. There is no warning in the changed files.
- The injected error takes the existing out-of-memory path: the sysop aborts with both pages latched, the caller unfixes them, and the log block is marked interrupted and runs again.
- HA is not affected. No log record, replication item, or reader changes.

### TC rule check

```text
$ cubrid-tc-rules-check --repo <cubrid-testcases>/develop --pr 9275 --base origin/develop --fetch
cubrid-tc-rules-check origin/tc/pr-9275 (a050ba401c) vs origin/develop (merge-base a2127e4227)
PASS: 0 error(s), 0 warning(s), 0 waived, 0 TC file(s) checked, 0 skipped
Format only: label truth, the bug path, placement, and known wrong results need a reviewer.
exit=0

$ cubrid-tc-rules-check --repo <cubrid-testcases-private-ex>/develop --pr 9275 --base origin/develop --fetch
cubrid-tc-rules-check origin/tc/pr-9275 (b0d56fb2b3) vs origin/develop (merge-base 07b7889594)
PASS: 0 error(s), 0 warning(s), 0 waived, 1 TC file(s) checked, 0 skipped
Format only: label truth, the bug path, placement, and known wrong results need a reviewer.
exit=0
```

## Limits

- **Slot-undo model:** the TLA+ check for vacuum slot reuse did not run. Its script reports `OUT OF SYNC` for this head and also for the base, so this PR did not cause it. The PR does not move any latch release or log record in vacuum.
- **Crash restart:** the new test covers a runtime abort, not a crash during it. The ticket does not ask for that.
- **CI:** the PR's `/run all` result is outside this review. No CI workflow runs these unit tests.
- **An early mistake in my own runs:** my first repeated runs missed an environment variable that ctest sets. Error stack dumps then added about 5 seconds and hid E-1. The table above uses only runs with the ctest environment.

## Dispositions

| Candidate | Source | Result |
| --- | --- | --- |
| The worker reads `resume_status` without the entry lock | Greptile, engine reviewer | Not counted as a finding. It is formally a data race on an enum field in test code. The loop sleeps between reads, and a missed value only delays the next check. Reading it under the entry lock is a reasonable cleanup. The Greptile thread stays with the author. |
| Failing runs can exceed the 60 s ctest timeout | Engine reviewer | Not counted. It affects only runs that already fail, and other cases in this file are the same. |
| A short wait for another page ends the hold early | Testcase reviewer | Rejected. The INSERT thread sets `progress` and requests the forward page in the next statement. It waits for no other page in between. |
| `values_sql.log` is built with `echo`, not a heredoc | Testcase reviewer | Rejected. The file is made at run time, which is what the rule is for. |
| The `NEWHOME` patterns are not anchored | Testcase reviewer | Rejected. The word appears only in the slot listing that the check reads. |
| Verdict 3 does not prove that several rows were updated | Testcase reviewer | Not counted. The verdict claims only that new values were written, and that is true. |

## Review effort

- Two reviewers ran: an engine reviewer (Opus) for systems, concurrency, storage, and recovery, and a testcase reviewer (Sonnet). The change is small and test-only, so the five usual roles were combined.
- Both answered one shared question: can the unit test pass without the bad order, or fail on a correct engine? The engine reviewer found E-1 and E-2. The testcase reviewer found no false failure. The runs above settled the difference.
- Budget mode: bounded, with no enforced hard cap. The two reviewers used about 393,000 tokens together. Coordinator usage was not measured.
