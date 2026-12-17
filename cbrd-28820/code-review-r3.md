# CBRD-28820 PR #9275 code review, round 3 (bbc320accd)

- PR: https://github.com/CUBRID/cubrid/pull/9275 (vimkim, `CBRD-28820` → `develop`, draft)
- Head: `bbc320accdddf805af7932fe3006f99b17ef228f`
- Base: `a121b471cc39812e3fa97768223e949a0306d9d5`. Merge base: `5c72a93aeeed1fe71a15cfe12c815349552c0ae7`, the same as round 2.
- Comparison: `git diff 5c72a93aeeed1fe71a15cfe12c815349552c0ae7 bbc320accdddf805af7932fe3006f99b17ef228f`. 6 files, +383/-32. Patch SHA-256 `c773fe2847345220037f95a29bab08b6f6e66efa6e7b7de84f22b7630e79783a`.
- Round-3 delta: `git diff 8eadfd059f0d94a074ff3c5fcae9440c639ed7bd bbc320accdddf805af7932fe3006f99b17ef228f`. The commit was amended on the same merge base, so the tree diff is the whole delta. 1 file, +6/-2.
- Shell TC: [cubrid-testcases-private-ex#5884](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/5884) at `c62093b34b1bd86fe7c1facfbe158c089a9d7c03` (round 2: `a7cc80b6c8`). 1 file, +5/-2 in this round.
- SQL TC: [cubrid-testcases#5132](https://github.com/CUBRID/cubrid-testcases/pull/5132) at `8fbbc4bd63681febc12d66dd32755f1cc0953edb`, no changed file.
- Previous rounds: [code-review.md](code-review.md) (round 1, `93de184f0a`) and [code-review-r2.md](code-review-r2.md) (round 2, `8eadfd059f`).
- Gate: cubrid-pr-flow review attempt 3, 2026-12-17
- Coverage: [code-review-r3-coverage.md](code-review-r3-coverage.md)

## Verdict

**No confirmed findings** (`no-confirmed-findings`). Blocking count: 0. Follow-up review required: no.

- **The two test changes in this round do what they claim.**
  - E-2r: the unit test no longer fails on a correct engine when its thread stalls. With a 1.5-second stall added, it passed 5 of 5 runs. Each run skipped only the home-record check and said so.
  - C-2: the standalone failed UPDATE now also checks that the OOS file grew from 3 to 4 pages.
- **The test still catches the defect it targets.** With the CBRD-27858 ordering reverted, it failed 5 of 5 runs at line 3165.
- **Nothing regressed.**
  - The new unit test passed 20 of 20 runs, and all `test_oos_real_vacuum*` tests passed.
  - The shell TC gave 17 of 17 OK verdicts on debug and on release.
  - `cubrid-tc-rules-check` reports 0 errors.
- **Two minor items remain from round 2.** Both live PR descriptions on GitHub are still out of date (D-1, D-2).

| ID | Priority | Blocking | Item |
| --- | --- | --- | --- |
| [D-1](#d-1) | P3 | No | The live engine PR body says fault injection 800001; the code uses 800002 |
| [D-2](#d-2) | P3 | No | The live TC PR body says 3 scenarios and 13 verdicts; the TC has 4 scenarios and 17 verdicts |

## Round-2 items

| ID | Round-2 status | Now | Evidence |
| --- | --- | --- | --- |
| E-2r | P3 | Fixed | Probe below. When `slot_contents (heap_oid, true)` returns type -1, the case prints "the home page stayed busy: its restored record is not checked in this run" and goes on ([lines 3162-3177](https://github.com/CUBRID/cubrid/blob/bbc320accdddf805af7932fe3006f99b17ef228f/unit_tests/oos/test_oos_real_vacuum_server.cpp#L3162-L3177)). |
| C-1 | P3 | Fixed for later commits | The new TC commit `c62093b34b` starts with `Revise testcase for cbrd_28820:` and gives its reason. The checker still warns about the older commit `e62a2e8d9a`, which must not be rewritten. |
| C-2 | P3 | Fixed | `g_bad` now checks `"4 4 4 / 3 4 4"` (records / pages) in one verdict, the same way `f_bad` checks pages. Description item 9 says so. Verdict 9 was OK on debug and release, so the standalone failed UPDATE did write new OOS pages. |
| D-1 | P3 | Open | See [D-1](#d-1). |
| D-2 | P3 | Open | See [D-2](#d-2). |

## The round-3 changes

### The unit test

```diff
-  EXPECT_NE (restored_home.first, -1) << "the home page stayed busy, so its record could not be checked";
   if (restored_home.first != -1)
     {
       EXPECT_EQ (restored_home, deleted_home) << "the abort did not restore the home record";
     }
+  else
+    {
+      std::cout << "the home page stayed busy: its restored record is not checked in this run" << std::endl;
+    }
```

**Does the skip hide a defect?** In a run where the test thread stalls for over a second, the home-record check is skipped. I accept that, for three reasons:

1. The check that the test exists for comes earlier and is unchanged: `EXPECT_TRUE (hold_ended)` at line 3165. That check failed every run of the reverted build.
2. The forward-record check and the OOS-value check still run in every run.
3. The skip needs a stall of over a second between two adjacent statements. In the runs I made without the probe, it never happened, so the home-record check ran each time.

**Header:** the file uses `std::cout` without including `<iostream>` itself. It builds because gtest brings in the header. This is not a finding.

### The shell TC

```diff
-  check_values "4 4 4" "$(column update_g_bad.log Oos_num_recs)" "scenario 3 g_bad: OOS records" update_g_bad.log
+  recs=$(column update_g_bad.log Oos_num_recs)
+  pages=$(column update_g_bad.log Oos_num_user_pages)
+  check_values "4 4 4 / 3 4 4" "$recs / $pages" "scenario 3 g_bad: OOS records / OOS pages" update_g_bad.log
```

- **Verdict count.** The verdict count stays 17, and description items 1 to 17 still match the verdicts in execution order. Only item 9 gained the page claim.
- **Writing rules.** The two command substitutions go into variables, and the comparison is exact. This follows the writing rule "Compare a count with `-eq`, and use a range only for a count that a restart, a retry, or timing can change". `check_values` compares strings exactly.
- **Bug-path rule.** The added page check puts evidence of the bug path into verdict 9. This follows the test perspective "Put evidence that the TC reached the *bug path* into a *verdict*".

## Non-blocking items

### D-1

**The live engine PR body still says fault injection 800001; the code uses 800002** (`fault_injection.h`, `CMakeLists.txt`). The corrected draft `cbrd-28820/pr-body.md` in my-cubrid-docs says 800002 but is not uploaded. Upload it before the PR leaves draft.

### D-2

**The live TC PR body still describes 3 scenarios and "판정 13개가 모두 OK".**

- The shell rulebook (`shell/AGENTS.md`, "Before the PR") asks for the debug and release results in the PR.
- The TC now has 4 scenarios and 17 verdicts. This review confirms 17 of 17 OK on both builds at `c62093b34b`.
- The TC PR is still the bot-opened draft, and the TC content follows the rulebook, so this does not block.
- Upload the corrected `cbrd-28820/tc-pr-body.md` before the TC PR is marked ready for review.
- The same body still names standalone mode only for the failed UPDATE. The draft should also list scenario 4 (relocated rows, standalone).

## What I verified

### The unit test

| Build | Result | What the test reported |
| --- | --- | --- |
| Pinned head, debug with unit tests | 20 of 20 passed | — |
| Pinned head, all `test_oos_real_vacuum*` ctests | 16 of 16 passed (14 tests plus setup and cleanup) | — |
| Pinned head plus a 1.5 s sleep right after the test fixes the forward page | 5 of 5 passed | Each run printed "the home page stayed busy: its restored record is not checked in this run" |
| Pinned head with the forward page released before the intent (CBRD-27858 reverted) | 5 of 5 failed | Line 3165: `hold_ended` false, "the forward page was free while the removal of the row could still be rolled back" |

- The probe and the reverted ordering were built in a disposable worktree of the pinned head, which was deleted afterwards. The submitted source was not edited.
- The probe adds `std::this_thread::sleep_for (std::chrono::milliseconds (1500))` after `pgbuf_ordered_fix`.
- The revert unfixes `helper->forward_page` after `pgbuf_set_dirty` when the record has OOS, as in round 2.

### The shell TC

| Build | Result |
| --- | --- |
| Debug with unit tests (`debug_gcc_unit`), engine `bbc320accd` | 17 of 17 OK. `testkit-focused.py verify`: total 1, success 1, fail 0. |
| Release (`release_gcc`), engine `bbc320accd` | 17 of 17 OK. `testkit-focused.py verify`: total 1, success 1, fail 0. |

- Both runs used native `cubrid-testkit`, contained, with the TC corpus read-only at `c62093b34b`. The preflight confirmed that each install matched the source head.
- A user shell holds the worktree runtime, so the release preflight ran with an attempt-local `CUBRID_DATABASES`, as in round 2.

### Rulebook

- **Files read.** I read `shell/AGENTS.md`, `shell/rules/test-perspectives.md` and `shell/rules/writing-rules.md` at `c62093b34b`.
- **Round-3 lines.** The changed lines follow the rules on command substitutions, exact counts, verdict evidence, and commit messages.
- **Rest of the TC.** The round-2 judgments still hold: label truth, both modes, positive controls, placement in `_40_guava`, one file, premises, and no known wrong results. The rest of the TC did not change.

### TC rule check

```text
$ cubrid-tc-rules-check --repo <cubrid-testcases>/develop --pr 9275 --base origin/develop --fetch
cubrid-tc-rules-check origin/tc/pr-9275 (8fbbc4bd63) vs origin/develop (merge-base b9936eb400)
PASS: 0 error(s), 0 warning(s), 0 waived, 0 TC file(s) checked, 0 skipped
Format only: label truth, the bug path, placement, and known wrong results need a reviewer.
exit=0
$ cubrid-tc-rules-check --repo <cubrid-testcases-private-ex>/develop --pr 9275 --base origin/develop --fetch
cubrid-tc-rules-check origin/tc/pr-9275 (c62093b34b) vs origin/develop (merge-base d8220f4d7a)
commit e62a2e8d9a [warning] rule=shell/AGENTS.md#the-pr commit-subject: 'Run the relocated row scenario of cbrd_28820 in standalone mode too, and compare its count' does not start with `Add shell testcase for` or `Revise testcase for`; use that form for the next commit (do not rewrite pushed history)
PASS: 0 error(s), 1 warning(s), 0 waived, 1 TC file(s) checked, 0 skipped
Format only: label truth, the bug path, placement, and known wrong results need a reviewer.
exit=0
```

## Limits

- **Product code.** The product code did not change in this round. The round-2 findings on the engine change still apply: no release-build effect, no HA effect, a lock order without a cycle, and no new static-analysis finding.
- **Slot-undo model.** The TLA+ check was not run, as in earlier rounds. The PR moves no latch release or log record in vacuum.
- **CI.** CI results at this head are outside this review.

## Dispositions

| Candidate | Result |
| --- | --- |
| The skipped home check hides a failed restore | Rejected as a defect. The skip happens only in a stalled run, and the check that the test exists for is unchanged and still fails on the reverted build. |
| The new `std::cout` lacks `<iostream>` | Not a finding. It builds in debug and release through gtest's includes. |
| The standalone page count may not be 3 → 4 | Rejected. Verdict 9 was OK on both builds. |

## Review effort

- **Reviewers.** The coordinator (Opus) did the whole round. The delta is 8 lines across two files, and round 2 already ran a full rulebook review of the TC. No subagent ran.
- **Budget.** Bounded mode, with no hard cap enforced. Coordinator usage was not measured.
