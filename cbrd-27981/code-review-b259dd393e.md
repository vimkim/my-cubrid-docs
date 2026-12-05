# Code review: CUBRID/cubrid#8954 (CBRD-27981) at head `b259dd393e`, attempt 2

**Goal.** Review PR [#8954](https://github.com/CUBRID/cubrid/pull/8954), "[CBRD-27981] Check the link stamp of every OOS continuation chunk", at the pinned head `b259dd393e` for `cubrid-pr-flow`. The previous round reviewed head `970e7ac0ce` and found no confirmed defect ([code-review-970e7ac0ce.md](code-review-970e7ac0ce.md)). This round first inspects the incremental change `970e7ac0ce..b259dd393e`, then checks the rebase against the new develop base and replays the build and the OOS unit tests at the new head.

**Result.** No confirmed defect. The new head is a **rebase only**:

- `git range-diff` marks both PR commits `=`.
- The PR patch at `b259dd393e` is byte-identical to the patch reviewed at `970e7ac0ce`. Both have SHA-256 `cf241b33…dd4e9`.
- The four develop commits under the rebase (`64f49d2054..7c02f03bcb`) touch no OOS, heap-OOS, page-buffer, slotted-page, disk-manager, recovery or vacuum code. They also touch no header that `oos_file.cpp` includes.

The coordinator replayed the tests at the new head. `test_oos_identity_stamp` passes **41/41**, including all 8 `OosReadDuringReclaimTest` cases. One unrelated unit test failed once: `OosUpdateReuse.TransactionRollbackKeepsTheChains`. It then passed in 6 of 6 reruns. The evidence points to a pre-existing timing race with vacuum in that unchanged test, not to this PR ([below](#one-intermittent-unit-test-failure-not-attributed-to-this-pr)).

| Item | Value |
|---|---|
| Verdict | `no-confirmed-findings` |
| Follow-up review required | **no**. The patch is unchanged from a fully covered review, the rebase delta has no interaction, and no material unverified risk remains. |
| Confirmed findings | P0 0 / P1 0 / P2 0 / P3 0 |
| Non-blocking items | M1–M3 from the previous round are still present, because the patch is unchanged. No new items. |
| Prior blocking defects | None existed (the previous verdict was `no-confirmed-findings`), so there was nothing to fix. No regression was introduced. |
| TC PRs | Both have 0 changed files. `cubrid-tc-rules-check` exits 0 in both repositories. |
| Formal approval | Not submitted: the PR author (`vimkim`) is the authenticated account. |

## Snapshot

| Field | Value |
|---|---|
| Repository | `CUBRID/cubrid` |
| PR | [#8954](https://github.com/CUBRID/cubrid/pull/8954), Draft, author `vimkim`, `CBRD-27981` → `develop` |
| Base (develop, PR `baseRefOid`) | `7c02f03bcbb62165edde8970b5f4dce16ea41f6a` |
| Head | `b259dd393e823dd81760fd3410c6c038dbaee14c` |
| Merge base | `7c02f03bcbb62165edde8970b5f4dce16ea41f6a` |
| Comparison | `git diff 7c02f03bcbb62165edde8970b5f4dce16ea41f6a b259dd393e823dd81760fd3410c6c038dbaee14c` |
| Patch SHA-256 | `cf241b337e63ebc2dd26df5fff10cd2677813a56dc7367fe32741eabd22dd4e9` (identical to the previous round) |
| Changed paths | `src/storage/oos_file.cpp` (+125/−102), `src/storage/oos_file.hpp` (+16/−8, comments only), `unit_tests/oos/test_oos_identity_stamp.cpp` (+305). There are no renames, deletions, submodules or binary files. |
| Previous round | Head `970e7ac0cef0818e9ec605588cb7d3502f773423`, merge base `64f49d205457b91858c125c99513f1e372ef15ef` |
| Snapshot time | 2026-12-05 (KST). Base and head were rechecked as unchanged before publication. |
| Testcase PRs | [CUBRID/cubrid-testcases#4732](https://github.com/CUBRID/cubrid-testcases/pull/4732) (head `70c65341ef`) and [CUBRID/cubrid-testcases-private-ex#5461](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/5461) (head `69bfe61a0f`). Both are Draft, based on `develop`, with 0 changed files. |

## Incremental review: `970e7ac0ce..b259dd393e`

| Check | Command | Result |
|---|---|---|
| Is the old head an ancestor? | `git merge-base --is-ancestor 970e7ac0ce b259dd393e` | No. The branch was rebased. |
| Commit-by-commit identity | `git range-diff 7c02f03bcb..b259dd393e 64f49d2054..970e7ac0ce` | `1: 79fc881bf9 = 1: 2096884a17` and `2: b259dd393e = 2: 970e7ac0ce`. Both commits are identical. |
| Patch identity | `git diff 64f49d2054 970e7ac0ce` compared with `git diff 7c02f03bcb b259dd393e`, `index` lines removed | Identical. Same SHA-256. |
| File identity | `git diff --quiet 970e7ac0ce b259dd393e -- src/storage/oos_file.cpp src/storage/oos_file.hpp unit_tests/oos/` | Identical. Every line link in the previous report still holds at the new head. |

So the previous round's analysis carries over unchanged. That includes the safety facts, the reader–reclaim interleaving table, and the rejected hypotheses: [code-review-970e7ac0ce.md § Safety facts](code-review-970e7ac0ce.md#safety-facts-and-effects-outside-the-diff). This round re-raises no style preference.

### The develop delta under the rebase

`64f49d2054..7c02f03bcb` contains four commits and 63 files:

- `a76b0c0f68` CBRD-28289: revert the disk compatibility level, in `release_string.c`.
- `eb4b7a676a` CBRD-28520: move class statistics fields, in the catalog, statistics, `system_catalog`, `storage_common.h` and upgrade files.
- `8af5558c64` CBRD-28482: CAS statement cache, in broker, compat and `lock_manager`.
- `7c02f03bcb` CBRD-28177: ROWNUM range filter, in the parser and the optimizer.

Interaction check:

- `git diff 64f49d2054 7c02f03bcb | grep -E '^[+-].*\b(oos_|OOS|pgbuf_fix|spage_|heap_oos|ER_HEAP_OOS|identity_stamp|log_append|heap_alloc_new_pages)'` matches nothing.
- The only shared headers that changed are `storage_common.h` and `lock_manager.h`. The first gains two `OPERATOR_TYPE` enumerators and the second gains one function declaration. `oos_file.cpp` includes neither header directly, and neither change alters any type or symbol that the PR code uses.
- None of the PR's callers (`heap_file.c`, `heap_oos.cpp`), the reclaimer or vacuum (`vacuum.c`), or the HA rebuild (`log_applier.c`) changed.

**Result:** no semantic merge interaction.

## Confirmed findings

None.

## Non-blocking items (carried over, unchanged)

The patch is identical, so the three non-blocking items of the previous round still apply as written there: [code-review-970e7ac0ce.md § Non-blocking items](code-review-970e7ac0ce.md#non-blocking-items).

1. **M1 (test strength).** `ReadOfAThreeChunkChainPassesTheIntactPrefixAndFailsAtTheDeletedTail` uses a uniform `'A'` payload. It therefore does not prove that the read accepted the intact middle chunk.
2. **M2 (comment consistency).** The comment on `oos_try_reclaim_page_internal` ([`oos_file.cpp:1588-1590`](https://github.com/CUBRID/cubrid/blob/b259dd393e823dd81760fd3410c6c038dbaee14c/src/storage/oos_file.cpp#L1588-L1590)) still says "no reader can legally be walking them". This is the premise that the PR corrects elsewhere.
3. **M3 (PR description).** The PR body still says `OosReadDuringReclaimTest` has 5 tests and that the binary passed 38/38. Rechecked at this head: the class has 8 tests, and the binary passes 41/41.

N5 and N6 remain as recorded in [p3-disposition.md](p3-disposition.md).

## Verification at the new head

All checks were run by the coordinator in `/home/vimkim/gh/cb/CBRD-27981-pr-8954`, which is clean at `b259dd393e`, with preset `debug_gcc` (GCC, ccache).

| Check | Result |
|---|---|
| `just prepare-build`, then `just configure-build`, then `ninja -C build_preset_debug_gcc -k 0` | Two targets fail: `test_oos_vacuum_server.cpp.o` and `test_oos_real_vacuum_server.cpp.o`. Both report "too few arguments to function `heap_alloc_new_pages`". The PR does not change these files (`git diff --quiet 7c02f03bcb b259dd393e -- <both>`). The new base still lacks the fix (CBRD-28605, #8895), so this is the same pre-existing break as in both earlier rounds. Every other target builds. |
| `cmake --install`, `cub-workenv init --no-db`, reconfigure, then `ctest -R oos -E vacuum_server --output-on-failure` | **71/78 passed.** Six tests are `Not Run` because their binary, `test_oos_real_vacuum_server`, could not be built (the break above). One test failed: `test_oos_update_reuse_rollback` ([analysis below](#one-intermittent-unit-test-failure-not-attributed-to-this-pr)). `test_oos`, `test_oos_boundaries`, `test_oos_delete`, `test_oos_reclaim` and the `test_oos_sql_*` and `test_oos_workspace_*` tests passed. |
| `ctest -R test_oos_identity_stamp -V` | **41/41 passed** in 3 suites. All 8 `OosReadDuringReclaimTest` cases passed: deleted continuation, reused slot, deallocated page, page reused as file metadata, intact 4-chunk chain, wrong position or length, 3-chunk prefix, and grouped read. |
| `ctest -R test_oos_update_reuse_rollback`, run 6 times | 6 of 6 passed. |
| `cubrid-static-check 7c02f03bcb b259dd393e` | 0 new cppcheck, clang-tidy (bugprone) or CPD findings, exit 0. Lizard flags no function: `oos_read_chunk_in_page` +4 lines, and `oos_read_across_pages` CCN 6 → 4. This matches the previous round. |
| `cubrid-tc-rules-check --repo <cubrid-testcases develop checkout> --pr 8954 --base origin/develop --fetch` | `PASS: 0 error(s), 0 warning(s), 0 waived, 0 TC file(s) checked, 0 skipped`, exit 0 (`tc/pr-8954` `70c65341ef` against `origin/develop` `c0e3b6aa90`) |
| The same checker on `cubrid-testcases-private-ex` | `PASS: 0 error(s), 1 warning(s), 0 waived, 0 TC file(s) checked, 0 skipped`, exit 0 (`69bfe61a0f` against `57e5665dbe`). The warning is `rulebook-missing`: this shell repository has no `sql/rules/writing-rules.md`, which is expected. |

Not run in this round: a release build; a run of the new tests against the base `oos_file.cpp`; a real two-thread schedule; a measurement of N6. The patch is unchanged, so the reasons in the previous report still apply. That review replayed the run against the base at `2096884a17`.

### One intermittent unit-test failure, not attributed to this PR

On the first run, `OosUpdateReuse.TransactionRollbackKeepsTheChains` failed at [`test_oos_update_reuse_server.cpp:755`](https://github.com/CUBRID/cubrid/blob/b259dd393e823dd81760fd3410c6c038dbaee14c/unit_tests/oos/test_oos_update_reuse_server.cpp#L755). That line runs `EXPECT_EQ (latest_record (oid), original)` right after `xtran_server_abort`.

The two heap record images differ in only two places:

- the first header byte is `0xA8` instead of `0xA9`, so the low flag bit is clear;
- the 8-byte insert MVCCID `0x33` is missing.

The OOS OIDs and the rest of the record are identical. This is the change vacuum makes when it removes the insert MVCCID of an insert that is visible to all transactions. `original` is captured right after the insert commits. The earlier tests in the same binary keep waking the vacuum master (`wait_for_vacuum`). So the test compares against an image that vacuum may legitimately rewrite before line 755.

Why this is not attributed to the PR:

1. The PR changes only `oos_read`, `oos_read_many` and their helpers, which are read-only paths, plus comments and a new test file. None of them writes a heap record header. Vacuum does not call these readers (see the previous round's safety-fact table).
2. The test file has not changed since the OOS feature landed (#7990). The PR does not touch it, and none of the develop delta touches vacuum.
3. The same binary passed 6 of 6 reruns at the same head.

This is a level 3 source argument with a level 4 rerun. No run against the base build was made, because a second full build of an identical engine apart from `oos_file.cpp` was judged not decisive for a timing race. It is a **pre-existing test-premise race**, outside this PR's scope. The cheapest fix direction is to capture `original` after a vacuum quiesce point, or to compare the records without the MVCC header. Evidence: `ctest-oos.log` and `reuse-rerun-{1..6}.log` in the run directory.

## Testcase PRs

The rulebooks were read at each repository's `origin/develop`:

- `cubrid-testcases`: `sql/AGENTS.md`, `sql/rules/test-perspectives.md`, `sql/rules/writing-rules.md`.
- `cubrid-testcases-private-ex`: `shell/AGENTS.md`, `shell/rules/test-perspectives.md`, `shell/rules/writing-rules.md`.

Neither TC PR changes a file. So there is no label, `Coverage` line, placement, file split, premise comment or answer file to judge.

The previous round's judgment stands, because the engine patch is unchanged. The bug is a race between a snapshot-less reader and the reclaimer's partial state:

- `sql/rules/test-perspectives.md` ("What sql TCs cannot check") sends concurrency checks to isolation TCs.
- A shell TC cannot stop the reclaimer between two chunk deletes. The shell rulebook requires a concurrency TC to prove the two operations overlapped.
- The engine unit tests drive the real reclaimer through `oos_test_fail_reclaim_after_chunk_deletes` and reach every failure branch (41/41 above).

So the missing TC is not a rulebook breach.

Both rulebooks say to close an unchanged Draft TC PR. The user's policy overrides this: keep both TC PRs open until the final merge handoff (`/cubrid-pr-merge`).

## Coverage

| Path or invariant | Owner | Evidence | Result | Remaining action |
|---|---|---|---|---|
| `src/storage/oos_file.cpp`, `oos_file.hpp`, `unit_tests/oos/test_oos_identity_stamp.cpp`: the whole PR patch | The previous round's three specialists (systems-storage Opus, concurrency-recovery Sonnet, callers-ha-tests Sonnet); this round's coordinator for identity | Byte-identical patch and files (above). Previous coverage: [code-review-970e7ac0ce-coverage.md](code-review-970e7ac0ce-coverage.md) | Complete | None |
| Rebase interaction with develop `64f49d2054..7c02f03bcb` | Coordinator | Symbol grep, header diff, list of changed callers | No interaction | None |
| Build and tests at the new head | Coordinator | The build, ctest, the 41/41 replay and the reruns above | Pass, apart from the pre-existing break and the unattributed flake | None for this PR |
| TC PRs | Coordinator | Rulebooks and checker output | 0 changed files; checker exit 0 in both | None |

This round launched no specialist reviewers, for two reasons. The PR comparison is byte-identical to one that three independent specialists reviewed in full in the previous round. The incremental PR comparison is empty, and the skill says to continue without reviewers in that case. Re-running a full panel on an identical patch would only risk oscillating between style preferences. Last round's shared question Q1 (does the link stamp always equal the stored stamp?) depends only on the unchanged patch and the unchanged insert path, so it is not repeated.

## Unverified risks and dropped candidates

No material unverified risk. The optional items of the previous round still apply unchanged: the page LSA after a reallocation at the same OID, the N6 cost, and a grouped read that shares a head page. Each has the next check named in that report.

Dropped candidates: none were raised. The intermittent `test_oos_update_reuse_rollback` failure is recorded above as pre-existing and not attributed to this PR.

## Budget

| Field | Value |
|---|---|
| Mode | Bounded (the user gave no absolute budget). **No hard cap was enforced.** |
| Agents | 0 specialist reviewers, no retries (see Coverage). |
| Coordinator | Rebase identity check, develop-delta check, full `debug_gcc` build, install, workenv setup, `ctest -R oos` (about 6 min), 6 reruns, static check, TC checks, publication. Usage was not measured. No allowance telemetry was available. |
