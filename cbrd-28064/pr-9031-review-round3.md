# Code review: CUBRID/cubrid#9031 (CBRD-28064) at `28a97b1a3b` (attempt 3)

- **PR:** [CUBRID/cubrid#9031](https://github.com/CUBRID/cubrid/pull/9031), "[CBRD-28064] Reuse OOS read buffers and reduce per-value read cost" (Ready for review, author `vimkim`, base `develop`)
- **JIRA:** [CBRD-28064](https://jira.cubrid.org/browse/CBRD-28064)
- **Review goal:** the `cubrid-pr-flow` self-review gate for the pinned head (attempt 3). The PR was rebased onto a newer develop after round 2, so this round checks the rebase and the PR's interaction with the develop code it now sits on.
- **Snapshot (2026-12-10 KST):**
  - base = merge-base `dd84074ab80659cbc9300d01b36803c032a7a06c` (develop)
  - head `28a97b1a3baf0615541ff76dbbcbfb34fe6dd442`
  - previous reviewed head `c3441ea94df31662345175c579220b9549e1f4d8`, on merge-base `e228a2a9d0342c4c0c04950932300f467a1d3a5c` ([round-2 report](pr-9031-review-round2.md), [round-1 report](pr-9031-review.md))
  - Full: `git diff dd84074ab80659cbc9300d01b36803c032a7a06c 28a97b1a3baf0615541ff76dbbcbfb34fe6dd442`. 8 files, +1115/-275, sha256 `49bbfefd…94acdaa`.
  - The base and head were rechecked just before publication and had not changed.
- **Reviewer:** `cubrid-code-review` (coordinator plus 2 specialist subagents)

## How the incremental diff was read

The requested incremental diff `c3441ea94d..28a97b1a3b` spans 254 files. Almost all of it is the 85 develop commits that the rebase brought in, not PR changes. The PR's own change was isolated with `git range-diff e228a2a9d0..c3441ea94d dd84074ab8..28a97b1a3b`:

| Old commit | New commit | Change |
|---|---|---|
| `576206120b` "Reuse OOS read buffers and reduce per-value read cost" | `c08136b8bd` | Only `src/storage/oos_file.cpp` differs. Develop's `oos_read_many` changed in the meantime, through [CBRD-27981] "Check the link stamp of every OOS continuation chunk" and the new `oos_read_chunk_in_page` / `oos_read_across_pages` signatures. The PR's `oos_read_many_impl` was rebased onto that version. |
| `c3441ea94d` "Address Greptile and self-review feedback" | `28a97b1a3b` | Identical |

The review therefore covered two questions:

1. Is the rebase of `oos_read_many` correct?
2. Does any of the 85 develop commits depend on OOS behavior the PR changes? The main question is whether new code relies on OOS values owning their memory, which the PR replaces with borrowing from `oos_buf`.

## Verdict

**`no-confirmed-findings`.** **Follow-up review required: no.**

The review found no confirmed P0, P1 or P2 defect within the inspected scope.

- **The rebase of `oos_read_many` is correct.** It keeps every check develop's OOS read path performs, including the CBRD-27981 link-stamp check on each continuation chunk. A differential execution of the extracted base and head code over 900k randomized cases found 0 behavior differences.
- **No develop interaction.** None of the 85 develop commits relies on OOS `DB_VALUE` ownership or OOS read behavior that the PR changes. The one new develop borrow that can point into `oos_buf` (the CBRD-28754 COLLATE cast) was exercised with SQL probes and gave correct results.
- **Tests and probes:** 46 OOS unit-test binaries (518 tests) pass at the head, including the reclaim and identity-stamp tests that cover the CBRD-27981 checks. All earlier SQL probes give output identical to round 2.
- **Minor findings:** the four non-blocking round-2 items are unchanged, because the second commit is identical.

A zero-finding result does not guarantee that the PR is safe to merge. CI and the TC Merge Gate are judged separately.

## Confirmed findings

None at P0, P1 or P2.

## Minor findings (non-blocking, carried from round 2 unchanged)

- **m-1 (P3, reproduced in round 2):** in [`heap_attrvalue_ensure_oos_buf`](https://github.com/CUBRID/cubrid/blob/28a97b1a3baf0615541ff76dbbcbfb34fe6dd442/src/storage/heap_file.c#L13021-L13031), when the doubled allocation fails, the allocator has already set `ER_OUT_OF_VIRTUAL_MEMORY`. If the exact-size retry then succeeds, the function returns `NO_ERROR` with that error still set.
  - Effect: an extra server-log line and possibly a wrong error code later. Results and memory are not affected.
  - Suggested fixes: drop the retry, wrap the first attempt in `er_stack_push ()`/`er_stack_pop ()`, or free the old buffer first.
- **m-2 (P3, design note, not measured):** each OOS column slot keeps its largest buffer until `heap_attrinfo_end`. When the buffer grows, the old and new buffers are both held for a moment.
- **m-3 (P3, test strength):**
  - `ReusedOosBufferCleansUpAfterError` does not assert `oos_buf_cap` or the grouped path.
  - `TruncatedAndOverflowVarbitSetsError` does not check slot state after the inline failure.
- **m-4 (P3, comment wording):**
  - The [`copy = false` comment](https://github.com/CUBRID/cubrid/blob/28a97b1a3baf0615541ff76dbbcbfb34fe6dd442/src/storage/heap_file.c#L13099) leaves out catalog default values.
  - The `heap_attrinfo_set_converted` header says "(including HEAP_ATTRVALUE::oos_buf) ... is copied first", which reads as if code copies `oos_buf` values.

Two non-defect differences were noted:

- **N1:** for 8 or fewer requests, the new grouped read allocates nothing. Base allocated a `std::vector`, so an out-of-memory failure on that path is gone.
- **N2:** error-log lines from inside the grouped loop now carry the function name `oos_read_many_impl` instead of `oos_read_many`. The message text is identical and nothing in `src` or `unit_tests` matches on that name.

## Safety facts checked in this round

### Rebase of `oos_read_many` (rebase-merge reviewer, opus)

- **Only `oos_read_many` differs** in `oos_file.cpp` between develop and head. The base file's lines 1–3252 and its tail match head byte for byte, so every helper called is develop's own code:
  - `oos_fix_page_if_oos`, `oos_stale_page_read_error`, `oos_read_chunk_in_page`
  - `oos_read_within_page`, `oos_read_across_pages`, `oos_check_chunk_header`, `oos_read`
- **The loop body is copied unchanged.** After four mechanical renames for the done-tracker and continuation-list types, develop's loop and head's [`oos_read_many_impl`](https://github.com/CUBRID/cubrid/blob/28a97b1a3baf0615541ff76dbbcbfb34fe6dd442/src/storage/oos_file.cpp#L3265) differ only in setup lines and braces. The loop body covers:
  - the head page fix, the stale-page error, and the `scope_exit` unfix
  - the counters
  - `oos_read_chunk_in_page (…, ref, 0, dest.size (), …)`
  - the continuation `{ next_chunk_oid, next_chunk_stamp }` (CBRD-27981) and `oos_read_across_pages (…, next_ref, …)`
  - both final-length-mismatch errors

  The [`oos_read_many`](https://github.com/CUBRID/cubrid/blob/28a97b1a3baf0615541ff76dbbcbfb34fe6dd442/src/storage/oos_file.cpp#L3451) wrapper keeps develop's order: counters, trace scope, invalid-request check, then dispatch to the small or the [`oos_read_many_large`](https://github.com/CUBRID/cubrid/blob/28a97b1a3baf0615541ff76dbbcbfb34fe6dd442/src/storage/oos_file.cpp#L3425) path.
- **Differential execution matches.** The base and head functions and their unchanged helpers were extracted verbatim from the pinned revisions and linked against logging stand-ins for the page buffer, slotted page and `er_set`.
  - 300k randomized cases × 3 seeds covered:
    - multi-chunk chains across pages
    - head and continuation stamp mismatches, bad chunk index or length, missing slots, empty continuations
    - deallocated, non-OOS and I/O-error pages; stale refs; invalid requests; duplicate heads
    - request counts 0, 8, 9 (the small/large boundary) and up to 14
  - Result: 0 mismatches in return code, the full fix/unfix and error trace, counters, maximum pages fixed at once (1 in both), and every destination byte. A 150k-case AddressSanitizer run was clean.
  - Mutation checks show the probe is sensitive. Carrying the identity stamp instead of the link stamp gives 14,835 mismatches in 30k cases; dropping the single-chunk length check gives 9.
- **The small path is bounds-safe.** The bit tracker shifts only for index < 8. The continuation list is cleared per group and gets at most one entry per request. Neither can throw. The large path keeps develop's `catch (std::bad_alloc &)` with the same error.
- **No caller contract changed.** These all keep their develop semantics:
  - CBRD-28550's client fetch retry path (`heap_oos_read_values`) is untouched by the PR. It takes the large path for more than 8 OOS attributes.
  - CBRD-28614's reused-chain copy reads through `read_into` into its own buffer.
  - CBRD-27874's new callers go through `heap_recdes_read_var_offsets`. The PR's `>> (offset_size >> 1)` bound equals the old division for offset sizes 1, 2 and 4 (exhaustive check up to 2²², 0 mismatches).

### Develop interaction (develop-interaction reviewer, sonnet)

- **Lifecycle functions unchanged.** No develop commit changes these, which rounds 1–2 relied on:
  - `heap_attrinfo_start`, `heap_attrinfo_start_with_index`, `heap_attrinfo_end`, `heap_attrinfo_clear_dbvalues`
  - `heap_attrinfo_set`, `heap_attrinfo_set_converted`, `heap_attrvalue_peek_lazy`
  - the ODKU path and the MVCC re-evaluation assignment path

  `git log -S` over the range is empty for the share functions.
- **Initializers and copies.** The only two `HEAP_ATTRVALUE` initializers still set `oos_buf = NULL, oos_buf_cap = 0`. Nothing in `src` struct-copies or `memcpy`s a `HEAP_CACHE_ATTRINFO` or `HEAP_ATTRVALUE`, so ownership of `oos_buf` cannot be duplicated.
- **No develop code relies on OOS values owning memory.** No develop-added code reads `need_clear` or `DB_NEED_CLEAR` for OOS values. Every consumer of those flags predates `e228a2a9d0`.
- **New develop consumers use copies or immediate-use pointers:**
  - CBRD-28312 per-thread scratch
  - CBRD-28614 partition UPDATE stub reuse, which inspects only UNINIT slots
  - CBRD-28560 / CBRD-27801 replication key recompute in `locator_update_index`, consumed by `repl_log_insert` while the attr cache is alive
  - CBRD-28550 fetch retry and CBRD-28240 unloaddb, both at RECDES level
- **No change in lifetimes:**
  - The scan-end and parallel-scan ordering commits (CBRD-28773, 28639, 28447, 28602, 28689) do not change attr-cache lifetime.
  - Parallel workers still allocate and free their own attr caches on their own thread.
- **The one new develop borrow is no worse than base.** The CBRD-28754 COLLATE cast ([`fetch_arith_ops.c:3284`](https://github.com/CUBRID/cubrid/blob/28a97b1a3baf0615541ff76dbbcbfb34fe6dd442/src/query/fetch_arith_ops.c#L3284), [`:3348`](https://github.com/CUBRID/cubrid/blob/28a97b1a3baf0615541ff76dbbcbfb34fe6dd442/src/query/fetch_arith_ops.c#L3348)) shares the operand string, so it can now point into `oos_buf`.
  - The event that ends the borrowed value's life is the same as in base: the next read into that slot.
  - No consumer was found that reads the arithmetic node's value after that read without re-evaluating the node.
  - The coordinator exercised the path with SQL probes P6 and P7 (below).

### Shared challenge

Both reviewers independently answered the same question: at `28a97b1a3b`, does the PR keep every check develop's OOS read path performs, and does any develop code added since `e228a2a9d0` rely on OOS `DB_VALUE` ownership or OOS read behavior that the PR changes?

- **Rebase-merge reviewer (opus): every check is kept.** Evidence: source comparison and differential execution. On ownership, no reliance was found among the call sites this seat examined.
- **Develop-interaction reviewer (sonnet): every check is kept** (by source comparison), and no develop code relies on the changed ownership or read behavior.

## Checks run

| Check | Result |
|---|---|
| Build (`debug_gcc_unit`, `just configure-build-and-install`) | Success with no failed target. The two OOS vacuum test targets that failed to compile in rounds 1–2 now build, because develop fixed their `heap_alloc_new_pages` arguments (CBRD-28605). |
| OOS unit tests, `OOS_DB` fixture (43 binaries) | 43/43 pass, 493 tests, including `test_oos_sql_crud` 19/19 (the PR's tests), `test_oos_identity_stamp` 41/41 (including `OosReadDuringReclaimTest.GroupedReadFailsWhenALaterRequestMeetsADeletedContinuation` and `ReadThatPassesTheHeadFailsAtTheDeletedContinuation`), `test_oos_server` 44/44, and all real-vacuum, deferred-write and visible-version suites. The four latch-timeout entries were rerun with their ctest environment (8 tests, all passing). |
| OOS UPDATE-reuse tests (`OOS_UPDATE_REUSE_TABLES` fixture) | 3/3 binaries pass, 25 tests |
| SQL probes P1, P3, P4, P5 (from rounds 1–2: ODKU sharing OOS values, OOS `SEQUENCE` join, VARBIT inline and OOS up to 4 Mbit, OOS UPDATE) | Output identical to round 2 apart from timings |
| New SQL probes P6, P7 (COLLATE `utf8_en_ci` over `FORCE_OUTLINE` VARCHAR values of 5 bytes to 900 KB, in a self-join, a correlated subquery, ORDER BY, MIN/MAX, COUNT DISTINCT, GROUP_CONCAT, LIKE, and comparisons across OOS columns) | All results match expectations: case-insensitive pairs (1,6) and (2,5) join; the order is 2,5,3,4,1,6; COUNT DISTINCT is 4; MAX is `SHORT`/`short`; MIN matches row 2; every `MD5(a COLLATE …) = MD5(a)` is 1 |
| `cubrid-static-check dd84074ab8 28a97b1a3b` | 0 new cppcheck, clang-tidy or clone findings. The 3 complexity flags are the same as rounds 1–2: `heap_attrvalue_resolve_plan` +6, `heap_oos_read_grouped_payloads` +6, and the new `heap_oos_grouped_decoder::decode_attr` at CCN 18. |

**Build environment note:** in the two days since round 2, the worktree's build directory had been removed. The preset had also been switched to `vimkim_debug_gcc`, which builds no unit tests, and the user presets now build `debug_gcc` without unit tests. This round used `debug_gcc_unit`, which is `debug_gcc` plus unit tests. The CCI submodule was synced to the commit develop now records (`979c91f`). The review checkout was moved to the head with `git reset --keep`; nothing was pushed.

## Testcase PRs

| TC PR | Head | Changed files | `cubrid-tc-rules-check` |
|---|---|---|---|
| [CUBRID/cubrid-testcases#4831](https://github.com/CUBRID/cubrid-testcases/pull/4831) (`tc/pr-9031` → `develop`) | `1d682749ff` | 0 | PASS: 0 errors, 0 warnings, 0 TC files (exit 0) |
| [CUBRID/cubrid-testcases-private-ex#5561](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/5561) (`tc/pr-9031` → `develop`) | `9c28fff64b` | 0 | PASS: 0 errors, 1 warning (`rulebook-missing`: this repo has a shell rulebook and no SQL rulebook), 0 TC files (exit 0) |

```
$ cubrid-tc-rules-check --repo /home/vimkim/gh/cubrid-testcases/develop --pr 9031 --base origin/develop --fetch
cubrid-tc-rules-check origin/tc/pr-9031 (1d682749ff) vs origin/develop (merge-base e2cc911dba)
PASS: 0 error(s), 0 warning(s), 0 waived, 0 TC file(s) checked, 0 skipped
Format only: label truth, the bug path, placement, and known wrong results need a reviewer.
exit=0

$ cubrid-tc-rules-check --repo /home/vimkim/gh/cubrid-testcases-private-ex/develop --pr 9031 --base origin/develop --fetch
cubrid-tc-rules-check origin/tc/pr-9031 (9c28fff64b) vs origin/develop (merge-base a418b83a83)
sql/rules/writing-rules.md [warning] rule=cubrid-tc-rules-check#rulebook-sync rulebook-missing: the base has no sql/rules/writing-rules.md; this checker follows that rulebook
PASS: 0 error(s), 1 warning(s), 0 waived, 0 TC file(s) checked, 0 skipped
Format only: label truth, the bug path, placement, and known wrong results need a reviewer.
exit=0
```

- **New heads.** Both TC branches have new heads since round 2, from syncing with develop. They still change no file.
- **Rulebooks read:** `sql/AGENTS.md` and `sql/rules/{test-perspectives,writing-rules}.md` of `cubrid-testcases`, and `shell/AGENTS.md` and `shell/rules/{test-perspectives,writing-rules}.md` of `cubrid-testcases-private-ex`. They have not changed since 2026-11-16 (`ebe52dcbb`, `ddc1e61bb`).
- **Nothing to judge beyond the checker.** With no changed files there is no label, Coverage line, bug path, placement, file split, comment premise or known wrong result to check.
- **No TC change is needed.** The engine change is a read-path refactor with no change in SQL-visible behavior.
- **TC PRs stay open.** Both rulebooks say to close an unchanged Draft TC PR, but the maintainer's policy keeps both open until the final merge handoff (`/cubrid-pr-merge`).
- **Titles before merge.** Both titles still read `[CBRD-28064] Draft: TC changes for PR CUBRID/cubrid#9031`. The rulebooks require replacing that title before a TC PR merges. That is a merge-handoff step, not a code-review finding.

## Coverage

| Path or invariant | Owner | Result |
|---|---|---|
| `src/storage/oos_file.cpp` rebase (`oos_read_many_impl`, `oos_read_many_large`, `oos_read_many`) | rebase-merge (opus) | Done. Equivalent to develop; 0 mismatches in differential execution. |
| Develop callers of `oos_read*` (CBRD-28550, 28614, 27874) | rebase-merge | Done. No contract change. |
| `heap_oos.cpp` grouped decoder and `heap_file.c` read paths against develop changes | rebase-merge, cross-checked by develop-interaction | Done. No semantic conflict. |
| Develop commits `e228a2a9d0..dd84074ab8` that consume attr-cache values, share values, or rely on `need_clear` | develop-interaction (sonnet) | Done. No reliance on the changed ownership. |
| CBRD-28754 COLLATE borrow into `oos_buf` | develop-interaction (source) and coordinator (P6/P7) | Done. Lifetime no worse than base; probes correct. |
| `heap_attrinfo.h`, VARBIT kernel, `ensure_oos_buf`, tests (unchanged since round 2) | round-2 reviewers | Carried from round 2. Rebuilt and retested here. |
| Recovery (WAL, undo/redo, vacuum) | Not applicable | The PR is read path only. Vacuum suites were run as regression checks. |
| HA (replication, log stream) | develop-interaction | `locator_update_index` key recompute checked. No log or record format change. |
| TC PRs #4831 and #5561 | coordinator | 0 changed files; checker PASS on both |

**Not covered:**

- Two-session MVCC re-evaluation probe. It needs a running server; source argument R-5 in the develop-interaction report.
- HA pair replay.
- Partition-move ODKU probe.
- Poison-fill debug run.
- Comparison of the OOS read statistics in the grouped path against CBRD-28074's trace bound. This affects statistics accuracy only.
- The `oos_read_many_large` out-of-memory path. Not executed; source argument only.
- These OOS unit tests, which need fixtures beyond `OOS_DB`:
  - `test_oos_sql_serial`, `test_oos_sql_serial_rollback`, `test_oos_sql_serial_keep_form`
  - crash-recovery: `test_oos_server_crash_recovery`, `test_oos_server_vacuum_crash_recovery`, `test_oos_sql_crash_recovery`
  - `test_oos_no_logging`, `test_oos_storage_format_guard`
  - `test_oos_concurrent_insert_1` to `_3`
- Performance was not re-measured.

## Budget

- **Mode:** bounded. The user set no absolute budget, so no hard cap was enforced, only targets.
- **Agents:** 2 reviewers, effort xhigh, each with a target of about 30 minutes.
  - Rebase-merge (opus): about 9 minutes, 59 tool uses.
  - Develop-interaction (sonnet): about 14 minutes, 114 tool uses.
  - No retries and no nested agents.
- **Telemetry:** per-agent usage was not attributable. The harness reported subagent token totals of about 202k and 122k.
- **Coordinator:** three builds, because two presets turned out to be unsuitable; test runs, probes, static check, TC check and publication.

## Approval

Not submitted. The authenticated account `vimkim` is the PR author.
