# CBRD-28820 PR #9275 code review, round 2 (8eadfd059f)

- PR: https://github.com/CUBRID/cubrid/pull/9275 (vimkim, `CBRD-28820` → `develop`, draft)
- Head: `8eadfd059f0d94a074ff3c5fcae9440c639ed7bd`
- Base: `68caeec73150ee3ad6e2d567cc999a3600333ff6`. Merge base: `5c72a93aeeed1fe71a15cfe12c815349552c0ae7`.
- Comparison: `git diff 5c72a93aeeed1fe71a15cfe12c815349552c0ae7 8eadfd059f0d94a074ff3c5fcae9440c639ed7bd`. 6 files, +379/-32. Patch SHA-256 `0e2275000572ff7a440bf7c7b9185488a45aa1e528e9697a2ffb8c19f5d5a13c`.
- Previous round: [code-review.md](code-review.md) at `93de184f0ab5a18923eb21a873f91ffe1854a242`. The branch was rebased onto a newer `develop`, so the round-2 delta is the `git range-diff` of the one PR commit, not a tree diff.
- Shell TC: [cubrid-testcases-private-ex#5884](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/5884) at `a7cc80b6c85b1d858cc5788b24113a1eac8a9d8f` (a sync merge of `develop` on top of `e62a2e8d9aa2cf1a23f19d6b1f956b0a5fbd2d97`; the TC file is byte-identical at both). 1 file, +284.
- SQL TC: [cubrid-testcases#5132](https://github.com/CUBRID/cubrid-testcases/pull/5132) at `8fbbc4bd63681febc12d66dd32755f1cc0953edb`, no changed file.
- Gate: cubrid-pr-flow review attempt 2, 2026-12-17
- Coverage: [code-review-r2-coverage.md](code-review-r2-coverage.md)

## Verdict

**No confirmed findings** (`no-confirmed-findings`). Blocking count: 0. Follow-up review required: no.

- **Both blocking items from round 1 are fixed.**
  - T-1: the relocated-row scenario now runs in standalone mode too.
  - T-2: the `[ ]` tests now use variables, and the page count is compared exactly.
- **The round-1 minor items are fixed too.**
  - E-1: the unit test now waits for the head chunk.
  - E-2: it now reports a busy home page as busy, not as a lost record.
  - T-3: the TC description is renumbered.
  - The Greptile point about reading `resume_status` without the lock is also fixed.
- **The change did not regress.**
  - The new unit test passed 20 of 20 runs, and all 14 real-vacuum ctests passed.
  - With the CBRD-27858 ordering reverted, the test still failed 5 of 5 runs.
  - The shell TC gave 17 of 17 OK verdicts on both debug and release builds.
- **Five minor items do not block.** Three of them are stale PR descriptions or a commit-subject warning. The other two are test-hardening suggestions.

| ID | Priority | Blocking | Item |
| --- | --- | --- | --- |
| [E-2r](#e-2r) | P3 | No | The unit test still fails on a correct engine if its thread stalls for over 1 second; only the message is fixed |
| [D-1](#d-1) | P3 | No | The live engine PR body says fault injection 800001; the code uses 800002 |
| [D-2](#d-2) | P3 | No | The live TC PR body still describes 3 scenarios and 13 verdicts; the TC now has 4 and 17 |
| [C-1](#c-1) | P3 | No | TC commit `e62a2e8d9a` subject does not start with `Revise testcase for` (checker warning) |
| [C-2](#c-2) | P3 | No | The standalone failed UPDATE (`g_bad`) does not check that new OOS pages were written, as `f_bad` does |

## Round-1 findings

| ID | Round-1 status | Now | Evidence at the pinned heads |
| --- | --- | --- | --- |
| T-1 | Blocking | Fixed | `create_relocated`, `forward_page` and `relocated_update` take a csql mode. `relocated_updates r -C` runs while the server is up, and `relocated_updates s -S` runs after `cubrid server stop`. A standalone COMMIT expects `2 1` OOS records with no vacuum. The `-S` path reaches `heap_oos_delete_unreferenced` for a relocated row, not `heap_oos_log_update_drop` ([`heap_file.c` lines 33204-33205](https://github.com/CUBRID/cubrid/blob/8eadfd059f0d94a074ff3c5fcae9440c639ed7bd/src/storage/heap_file.c#L33204-L33205)). Verdicts 11 to 14 were OK on debug and release. |
| T-2 | Blocking | Fixed | `recs=$(oos_stat ...)` comes before `[ "${recs:-0}" -eq 1 ]` and `-eq 4`. The page count is `check_values "3 4 4"`. No `[ ]` takes a command substitution, and no range comparison is left. An empty or multi-value `recs` makes `[` fail, which takes the `abort` branch. |
| T-3 | Minor | Fixed | Description items 1 to 17 map one to one onto the 17 verdicts in execution order. The full table is in the [TC reviewer report](#tc-review). |
| E-1 | Minor | Fixed | The wait is `!chunk_present (oos_oid) && row_removed (...)` ([line 3196](https://github.com/CUBRID/cubrid/blob/8eadfd059f0d94a074ff3c5fcae9440c639ed7bd/unit_tests/oos/test_oos_real_vacuum_server.cpp#L3196)). `oos_delete_chain` still deletes the head last ([`oos_file.cpp` line 4382](https://github.com/CUBRID/cubrid/blob/8eadfd059f0d94a074ff3c5fcae9440c639ed7bd/src/storage/oos_file.cpp#L4382)) on the new base, which reuses emptied OOS pages (#8493). `oos_chunk_exists` treats an empty slot on a kept page as gone. `chunk_present` moved from `OosRealVacuumReclaimFault` to the shared `OosRealVacuum` fixture. `test_oos_real_vacuum_reclaim_fault` still passes. |
| E-2 | Minor | Message fixed; see [E-2r](#e-2r) | Type -1 now gives "the home page stayed busy, so its record could not be checked" ([lines 3167-3172](https://github.com/CUBRID/cubrid/blob/8eadfd059f0d94a074ff3c5fcae9440c639ed7bd/unit_tests/oos/test_oos_real_vacuum_server.cpp#L3167-L3172)), and the comment now explains the 1-second rerun. |
| Greptile (`resume_status`) | Not counted | Fixed | The read is under `thread_lock_entry (insert_thread)` ([line 2978](https://github.com/CUBRID/cubrid/blob/8eadfd059f0d94a074ff3c5fcae9440c639ed7bd/unit_tests/oos/test_oos_real_vacuum_server.cpp#L2978)). See the lock-order check below. |

## Other changes in this round

- **Fault injection code 800001 became 800002.** `develop` added `FI_TEST_VACUUM_BOOT_FAIL_IN_NEXT_BLOCK = 800001`. The PR now uses 800002 in `fault_injection.h`, in `CMakeLists.txt` (`CUBRID_FAULT_INJECTION_IDS=800002`), and in the test comment. A search found no other use of 800002 in the source tree. `fi_code_item` searches `fi_Test_array` linearly, so the order of its entries does not matter.
- **The rebase changed the code around the hunk.** The PR adds the same hook and `FI_TEST` call to `vacuum_heap_oos_log_reclaim_intent` as before. The `REC_RELOCATION` order did not change. Vacuum logs the forward record, keeps the forward page fixed, logs the intent, and on failure calls `log_sysop_abort` and leaves the unfix to its caller ([`vacuum.c` lines 2737-2753](https://github.com/CUBRID/cubrid/blob/8eadfd059f0d94a074ff3c5fcae9440c639ed7bd/src/query/vacuum.c#L2737-L2753)). `vacuum_heap_commit_oos_sysop` lost its emptied-pages argument on `develop`. That does not touch the abort path.

## Non-blocking items

### E-2r

**The unit test still fails on a correct engine if its thread stalls for over 1 second.** Greptile raised the same point at this head and rated it P2.

- **Location:** [lines 3162-3172](https://github.com/CUBRID/cubrid/blob/8eadfd059f0d94a074ff3c5fcae9440c639ed7bd/unit_tests/oos/test_oos_real_vacuum_server.cpp#L3162-L3172).
- **What changed:** round 1 asked for a correct message and a corrected comment, and the PR did both. The timing still holds:
  1. The rerun of the log block starts 1 second after the abort.
  2. It latches the home page and waits for the forward page, which the test holds.
  3. `slot_contents (heap_oid, true)` then gives up after 2 seconds, and `EXPECT_NE (restored_home.first, -1)` fails.
- **Likelihood:** low. The stall must fall between two adjacent statements of the test thread. None of the 20 runs here and none of the 14 runs of the whole group showed it.
- **Why P3:** it can make CI fail, but it cannot hide an engine defect, and the message now names the cause. Round 1 rated it P3. Nothing in this round makes it more likely.
- **Optional fix:**
  - Check the home record before the test thread fixes the forward page. The abort has ended by then, because the hook has returned and `hold_ended` is set.
  - Or keep the rerun from starting while the test holds the page, as Greptile suggests.

### D-1

**The live engine PR body says fault injection 800001; the code uses 800002.**

- The PR body on GitHub still says `장애 주입 코드 800001`. The commit message and the code say 800002.
- The author's corrected draft, `cbrd-28820/pr-body.md` in my-cubrid-docs, already says 800002. It is not uploaded yet.
- **Fix:** upload the draft before the PR leaves draft.

### D-2

**The live TC PR body still describes 3 scenarios and 13 verdicts; the TC now has 4 and 17.**

- The shell rulebook (`shell/AGENTS.md`, "Before the PR") asks for the debug and release result in the PR.
- The posted result, "debug와 release 빌드에서 판정 13개가 모두 OK", describes the round-1 TC.
- The author's draft `cbrd-28820/tc-pr-body.md` says 17 verdicts. This review confirms that number: 17 of 17 OK on both builds at `a7cc80b6c8`.
- **Why it does not block:** the TC PR is still a draft that the sync bot opened. The PR body is metadata, not TC content. The content of the TC follows the rulebook.
- **Fix:** upload the draft before the TC PR is marked ready for review.

### C-1

**TC commit `e62a2e8d9a` does not start with `Revise testcase for`.**

- `cubrid-tc-rules-check` reports this as its only warning. The full output is below.
- The testcase lifecycle says that this warning applies to the next commit only, and that pushed history must not be rewritten.
- **Fix:** if more TC commits follow, begin them with `Revise testcase for cbrd_28820:` and say why the change is needed.

### C-2

**The standalone failed UPDATE (`g_bad`) does not check that new OOS pages were written, as `f_bad` does.**

- The path is reached by construction:
  - `heap_update_logical` runs before `locator_update_index`, so the UPDATE writes a new chain before the violation.
  - The `g_ok` control shows that the same UPDATE writes 7 records.
- So verdict 9 is not weak enough to pass on a broken engine. A page check like `f_bad`'s verdict 3 would make the evidence direct.
- **Fix:** optional.

## What I verified

### The unit test still catches the defect it targets

| Build | Result | What the test reported |
| --- | --- | --- |
| Pinned head, debug with unit tests, ctest environment | 20 of 20 passed | — |
| Pinned head, all `test_oos_real_vacuum*` ctests | 14 of 14 passed, plus fixture setup and cleanup | — |
| Forward page released before the intent (CBRD-27858 reverted), on the new base | 5 of 5 failed (SIGTRAP from gtest break-on-failure) | Line 3164: "the forward page was free while the removal of the row could still be rolled back" |

The reverted build was made in a disposable worktree of the pinned head and then deleted. It unfixes `helper->forward_page` right after `pgbuf_set_dirty`, only when the record has OOS. The submitted source was not edited.

### Lock order of the new `resume_status` read

- The INSERT thread waits in `pgbuf_timed_sleep`. There it takes its own entry lock while it holds the BCB mutex, releases the BCB mutex, and sleeps with `thread_suspend_timeout_wakeup_and_unlock_entry`, which releases the entry lock ([`page_buffer.c` lines 8106-8127](https://github.com/CUBRID/cubrid/blob/8eadfd059f0d94a074ff3c5fcae9440c639ed7bd/src/storage/page_buffer.c#L8106-L8127)).
- The hook runs in the vacuum worker. It holds page latches but no BCB mutex when it takes the INSERT thread's entry lock, so the two orders cannot form a cycle.
- The worker that wakes the waiter takes the BCB mutex and then the entry lock, which is the INSERT thread's own order.

### The shell TC reaches its paths

| Build | Attempt | Result |
| --- | --- | --- |
| Debug with unit tests (`debug_gcc_unit`), pinned engine head | 2 | 17 of 17 OK. `testkit-focused.py verify` gave total 1, success 1, fail 0. |
| Release (`release_gcc`), pinned engine head | 4 | 17 of 17 OK. `testkit-focused.py verify` gave total 1, success 1, fail 0. |

- Both runs used native `cubrid-testkit`, contained, with the TC corpus read-only at `a7cc80b6c8`, the same file as `e62a2e8d9a`.
- Attempt 1 could not run: the PATH I passed had no `/usr/sbin`, so `ip` was missing. Attempt 3 could not run: the worktree's runtime record named the debug preset. Neither attempt ran the TC, and both are kept.
- For attempt 4, a user shell held the worktree runtime, so I did not switch its preset record. Instead I ran the preflight with an attempt-local `CUBRID_DATABASES`. The preflight still confirmed that the installed commit matched the source.

### Product behavior does not change

- In a release build, `FI_TEST` is the constant `NO_ERROR`, and the hook exists only with `CUBRID_UNIT_TEST_ENABLED`.
- The release build passed with no warning in the changed files.
- `cubrid-static-check 5c72a93aee..8eadfd059f` reported 0 new cppcheck, clang-tidy, and duplicate-code findings. `vacuum_heap_oos_log_reclaim_intent` went from CCN 12 to 15, which is under the flag threshold.
- HA is not affected: no log record, replication item, or reader changes.

### TC rule check

```text
$ cubrid-tc-rules-check --repo <cubrid-testcases>/develop --pr 9275 --base origin/develop --fetch
cubrid-tc-rules-check origin/tc/pr-9275 (8fbbc4bd63) vs origin/develop (merge-base b9936eb400)
PASS: 0 error(s), 0 warning(s), 0 waived, 0 TC file(s) checked, 0 skipped
Format only: label truth, the bug path, placement, and known wrong results need a reviewer.
exit=0
$ cubrid-tc-rules-check --repo <cubrid-testcases-private-ex>/develop --pr 9275 --base origin/develop --fetch
cubrid-tc-rules-check origin/tc/pr-9275 (a7cc80b6c8) vs origin/develop (merge-base d8220f4d7a)
commit e62a2e8d9a [warning] rule=shell/AGENTS.md#the-pr commit-subject: 'Run the relocated row scenario of cbrd_28820 in standalone mode too, and compare its count' does not start with `Add shell testcase for` or `Revise testcase for`; use that form for the next commit (do not rewrite pushed history)
PASS: 0 error(s), 1 warning(s), 0 waived, 1 TC file(s) checked, 0 skipped
Format only: label truth, the bug path, placement, and known wrong results need a reviewer.
exit=0
```

### TC review

A testcase reviewer read `AGENTS.md`, `shell/AGENTS.md` and `shell/rules/*.md` at the pinned TC head, then judged the points that the checker cannot check:

- **Labels and description.** The 17 description items match the 17 verdicts in execution order. The scenario labels in the messages match the scenario numbers.
- **Bug path.** The TC reaches the failed-statement path in both modes and the relocated-row ROLLBACK path in both modes. In client-server mode that path is `heap_oos_log_update_drop`, and in standalone mode it is `heap_oos_delete_unreferenced`. Each error case has a COMMIT control.
- **Placement.** The TC is in `_40_guava`, because the ticket is a Sub-task with planned version `guava`. It is one file, because all scenarios share one database.
- **Premises.** The 4060-byte inline-target premise in a comment is confirmed by `test_oos_sql_boundary.cpp:405`.
- **Known wrong results.** There are none.
- **Breaches.** The reviewer found no rulebook breach in the script.

## Limits

- **Slot-undo model:** the TLA+ check did not run in this round either. The PR moves no latch release or log record in vacuum, and the mutation replay covers the order the test protects.
- **Crash restart:** the unit test covers a runtime abort, not a crash during it. The ticket does not ask for that.
- **CI:** the `/run all` that the author posted at this head is outside this review.

## Dispositions

| Candidate | Source | Result |
| --- | --- | --- |
| E-2 residual (Greptile P2 at this head) | Greptile, coordinator | Kept as P3 [E-2r](#e-2r). Same root cause and impact as round-1 E-2, and the requested part of its fix was made. |
| The hook's `thread_lock_entry` can deadlock with the page buffer | Coordinator | Rejected. See the lock-order check above. |
| Renumbering 800001 to 800002 collides with another code | Coordinator | Rejected. 800002 appears only in this change. |
| `chunk_present` can report a gone chain while chunks remain | Coordinator | Rejected. The head is deleted last, and no OOS insert follows the DELETE in this case. |
| `${recs:-0} -eq` passes on a multi-value count | TC reviewer | Rejected. `[` fails with "integer expected", which takes `abort`. |
| `[ $checkdb_rc -eq 0 ]` breaches the `[ ]` rule | TC reviewer | Rejected. That rule covers command substitutions only. |
| REC_BIGONE relocation is not covered | TC reviewer | Rejected. It is not an acceptance criterion of CBRD-28820. |

## Review effort

- **Reviewers.** The coordinator (Opus) reviewed the engine delta and ran every runtime check. One testcase reviewer (Sonnet) reviewed the TC against the rulebook without running it. The change is small and test-only, so the five usual roles were combined, as in round 1.
- **Shared question.** There was none this round. The round-1 shared question was settled by the mutation and stall runs, and the delta did not reopen it.
- **Budget.** Bounded mode, with no hard cap enforced. The TC reviewer used about 190,000 tokens. Coordinator usage was not measured.
