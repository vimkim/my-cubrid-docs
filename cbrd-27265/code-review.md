# Code review: CUBRID/cubrid#9650 (CBRD-27265)

Goal: check that the PR makes the `CUBRID_DEBUG` diagnostic paths of `page_buffer.c` compile and work, that it corrects the TDE recovery log, and that it does not affect normal builds.

**Result: no blocking defect (P0 0, P1 0, P2 0). Seven P3 findings, all confined to `CUBRID_DEBUG` builds or to the new unit test.** Normal builds are unaffected: the Release code of `page_buffer.c` is identical before and after the change, and in Debug only `pgbuf_rv_dealloc_undo_compensate ()` differs.

The main caveat is a claim, not a regression. The PR description says the diagnostic paths now compile *and work* in `SERVER_MODE`. They compile. But a server built with `CUBRID_DEBUG` can still abort at default settings (F1), and aborts on a plain `INSERT` at `page_validation_level=all` (F2).

## Snapshot

| Item | Value |
|---|---|
| PR | https://github.com/CUBRID/cubrid/pull/9650 (draft), author `vimkim` |
| Base (`develop`), also the merge base | `a352115ccd24962720842bb8bbd7b80952689364` |
| Head | `d290f8ad1f13aa6055dec367c585130456bb5610` |
| Comparison | `git diff a352115ccd24962720842bb8bbd7b80952689364 d290f8ad1f13aa6055dec367c585130456bb5610` |
| Patch SHA-256 | `b18a1260e37e27dd122e8770d1bc59131319e02023ca68e3de5365a38ca29084` |
| Snapshot | 2026-12-30 KST |

**Previous round.** Attempt 1 targeted head `536445590e2bd34713914779f1ed7f75df6b12b3`. The PR was rebased before that review finished, so it published no report and there are no earlier blocking findings to recheck. The rebase did not change the patch: both heads have the stable patch-id `4e6c9228c1e1233eb978db38beec49181b4ab977`. All results below come from the new head.

## Verdict and follow-up

- **Verdict:** `no-confirmed-findings`, meaning no P0, P1 or P2. The P3 findings are listed below.
- **Follow-up review required:** no.
- **Decision required:** no.

**Why F1 to F5 are P3.** `CUBRID_DEBUG` has to be defined by hand. No CMake option, preset, `build.sh` mode or document in the repository sets it, and the PR notes that the whole engine still does not compile with it. Before this PR the file did not compile with the macro either, so no working configuration gets worse. These are older defects that become reachable now that the code compiles, plus one gap in a guard the PR adds (F3).

**Suggested handling.** Either fix F1 and F3 here, since both sit next to lines this PR edits, or file F1 to F5 as a follow-up and narrow the PR description to "compiles, and the guard and dump paths work".

## Findings

Line numbers refer to the reviewed head. "Debug server" means a Debug build in which `page_buffer.c` was compiled with `-DCUBRID_DEBUG`.

### F1 (P3): a debug server aborts at a checkpoint after an unlogged page write

- **Location:** [`pgbuf_unfix ()`, page_buffer.c:3239-3255](https://github.com/CUBRID/cubrid/blob/d290f8ad1f13aa6055dec367c585130456bb5610/src/storage/page_buffer.c#L3239-L3255). The PR edits this block.
- **Trigger:** default settings. After a restart, a page last logged before the restart is dirtied without logging, and a checkpoint has already moved the redo LSA forward.
- **Cause:** the branch sets the page LSA and `oldest_unflush_lsa` to the restart LSA. That is older than the previous checkpoint's redo LSA, so [`pgbuf_flush_checkpoint ()`, page_buffer.c:4975-4989](https://github.com/CUBRID/cubrid/blob/d290f8ad1f13aa6055dec367c585130456bb5610/src/storage/page_buffer.c#L4975-L4989) reaches `assert (false)`. `pgbuf_set_lsa ()` has a similar assert.
- **Unlogged writers in normal operation:** `heap_get_num_objects ()` and `heap_bsmap_write_estimates ()` both call `log_skip_logging ()` on the heap header.
- **Reproduction:** restart the server; twice, insert 40 rows and run `;checkpoint`; then run `cubrid unloaddb -C --enhanced-estimates`.

| Build | Result |
|---|---|
| Debug server | aborted in 3 of 4 restarts |
| Same build without `CUBRID_DEBUG`, matching database history | 0 aborts in 3 restarts |

- **Limits:** it depends on database history. Three databases loaded with `csql -S` never entered the branch and did not abort, and an earlier run entered it without aborting.
- **Attribution:** pre-existing logic, exposed by this PR. Removing the second `pgbuf_set_lsa ()` call, which used an uninitialized LSA, is correct.
- **Fix direction:** only warn, or do not move `oldest_unflush_lsa` behind the current checkpoint redo LSA.

### F2 (P3): a debug server aborts on `INSERT` at `page_validation_level=all`

- **Location:** [`pgbuf_unfix ()`, page_buffer.c:3345-3386](https://github.com/CUBRID/cubrid/blob/d290f8ad1f13aa6055dec367c585130456bb5610/src/storage/page_buffer.c#L3345-L3386), the branch for consistent pages. The PR does not change it.
- **Cause:** the branch calls `pgbuf_invalidate_bcb ()` on a page that still carries `PGBUF_BCB_TO_VACUUM_FLAG` (observed `flags = 0x4080000`). `pgbuf_put_bcb_into_invalid_list ()` then fails `assert ((bufptr->flags & PGBUF_BCB_FLAGS_MASK) == 0)` at line 10176.
- **Reproduction:** set `page_validation_level=all` and run `insert into e values (1)`. The debug server aborted in 3 of 3 runs, with both an encrypted and a plain table. The control build completed the same insert.
- **Backtrace:** `heap_insert_logical` → `pgbuf_ordered_unfix` → `pgbuf_unfix` → `pgbuf_invalidate_bcb` → `pgbuf_put_bcb_into_invalid_list`.
- **Attribution:** pre-existing, exposed. The parameter is hidden, and its Debug default is `fetch`.

### F3 (P3): the new NULL guard in `pgbuf_dump_if_any_fixed ()` covers only part of the failed-init case

- **Location:** [page_buffer.c:12690-12699](https://github.com/CUBRID/cubrid/blob/d290f8ad1f13aa6055dec367c585130456bb5610/src/storage/page_buffer.c#L12690-L12699), added by this PR.
- **Trigger:** `SERVER_MODE` with BCB mutex monitoring on (always in Debug), when `pgbuf_initialize ()` fails after the BCB table is allocated and before `monitor.bcb_locks` is.
- **Contract:** the comment on `pgbuf_finalize ()` says it must be safe on a partially initialized pool.
- **Reproduction:** gdb forced `pgbuf_initialize_hash_table ()` to return an error. The server received SIGSEGV in `pgbuf_bcbmon_lock ()` (line 18500), called from `pgbuf_dump_if_any_fixed ()`, with `bcb_locks = 0x0` and `BCB_table` non-NULL.
- **Impact:** boot fails in either case. The crash replaces the clean error message.
- **Fix direction:** in `SERVER_MODE`, also return when `pgbuf_Monitor_locks` is set and `monitor.bcb_locks` is NULL.

### F4 (P3): `deletedb` of a non-default page size database reports false overruns

- **Location:** `PGBUF_FIND_BUFFER_GUARD` (page_buffer.c:146), used from `pgbuf_finalize ()`.
- **Cause:** `deletedb` creates the pool with the default 16K page size, reads the real page size from the log, and only then finalizes the pool. The guard address uses the current `IO_PAGESIZE`, so it points into the page body.
- **Reproduction:** `createdb --db-page-size=4096 --log-page-size=4096`, then `deletedb`. The debug build logged 1,024 `has been OVER RUN` errors and dumped 1,024 buffers as `BAD`. The control build logged none. Both commands exited 0.
- **Attribution:** pre-existing; the old guard address depended on the page size in the same way.
- **Fix direction:** keep the page size that was used when the pool was created.

### F5 (P3): healthy encrypted pages are reported as `BAD`

- **Location:** `pgbuf_is_consistent ()`, page_buffer.c:12834-12857. The PR does not change this comparison.
- **Cause:** it compares the encrypted bytes on disk with the decrypted page in memory.
- **Reproduction:** create and load an `ENCRYPT` table with a debug `csql -S`, then only read it. Page `0|6529` is dumped as `BAD` at exit each time, although the query succeeds.
- **Related observation:** the volume header page `0|0` was also reported as `BAD` after every `createdb`. Its cause was not investigated.
- **Attribution:** pre-existing, exposed.

### F6 (P3): the stack-poisoning helper in the unit test has no effect

- **Location:** [test_page_buffer.cpp:150-162](https://github.com/CUBRID/cubrid/blob/d290f8ad1f13aa6055dec367c585130456bb5610/unit_tests/page_buffer/test_page_buffer.cpp#L150-L162), `invoke_compensate_with_poisoned_stack ()`.
- **Cause:** the `0x5a` bytes are in the helper's own live frame. The callee's frame is below it and never overlaps.
- **Evidence:** with only the `pgbuf_get_vpid ()` line removed, the test failed as it should, but the log showed `VPID = 0|7`. Effective poisoning would show `23130|1515870810`.
- **Impact:** low. The test does catch the VPID regression, but through leftover stack bytes and not for the reason in its comment.
- **Fix direction:** remove the helper and its comment, or dirty the stack in a separate non-inlined function that returns before the call.

### F7 (P3): the "uninitialized pool" check passes without the fix

- **Location:** [test_page_buffer.cpp:297-319](https://github.com/CUBRID/cubrid/blob/d290f8ad1f13aa6055dec367c585130456bb5610/unit_tests/page_buffer/test_page_buffer.cpp#L297-L319), the `pgbuf_dump_if_any_fixed ()` call.
- **Cause:** `num_buffers` is 0 in the test, so the loop does not run with or without the new guard.
- **Evidence:** with the `BCB_table == NULL` guard removed, all 4 cases still passed (30 assertions).
- **Fix direction:** drop that claim from the case name, or test a pool with `num_buffers > 0` and no BCB table. The guard-byte half of the case is useful.

## What was verified

| Claim | Check | Result |
|---|---|---|
| The base fails to compile with `CUBRID_DEBUG`; the head does not | GCC 11.5, `-Wall -fsyntax-only`, both modes | Base: 13 errors (`SERVER_MODE`) and 11 (`SA_MODE`). Head: 0 errors, 0 warnings, also with `-O2 -DNDEBUG` |
| Normal Release build is unchanged | Disassembly of base and head `page_buffer.c` at `-O2 -DNDEBUG`, with `__LINE__` held constant | Identical in both modes |
| Normal Debug build changes only the TDE log | Same comparison without `NDEBUG` (at `-O2`), ignoring the renamed `const` symbols and shifted addresses | Only `pgbuf_rv_dealloc_undo_compensate ()` differs |
| Release builds without warnings | `-O2 -DNDEBUG -Wall -Werror` on `page_buffer.c` | Pass in both modes |
| The TDE log shows the real page | `test_page_buffer`, normal Debug build | 3 cases, 21 assertions pass |
| The test detects the VPID defect | Same test with only the VPID line removed | Fails, as it should |
| The guard no longer overlaps the page watermark | `CUBRID_DEBUG` unit test | 4 cases, 30 assertions pass |
| `pgbuf_unfix ()` no longer deadlocks when it dumps | Debug server at `page_validation_level=all` with an encrypted table | The inconsistent page was found and the pool dumped; the server kept answering queries until F2 |
| A debug server runs | `createdb`, start, load, checkpoint, query, stop at default settings | Pass, apart from F1 |

`test_page_buffer` needs `$CUBRID` to be set; without it, `ctest` fails with "The root directory environment variable $CUBRID is not set." `docs/build.md` already tells developers to set it.

## Safety facts

- **Recovery:** `RVPGBUF_COMPENSATE_DEALLOC` is applied only during redo, on a page fixed with a write latch, so `pgbuf_get_vpid ()` reads a valid BCB. The restored page type, flags and contents are the same as before.
- **HA:** not affected. `log_applier.c` does not consume compensation records, and no log or disk format changes.
- **Guard placement:** the pool and the copy buffer both allocate `IO_PAGESIZE` plus 8 guard bytes, and all five guard users go through the macro.
- **Test helper:** `pgbuf_test_set_copy_buffer_vpid ()` exists only when a `UNIT_TEST*` option is on.

## Static analysis

`cubrid-static-check a352115ccd24962720842bb8bbd7b80952689364 d290f8ad1f13aa6055dec367c585130456bb5610`: exit 0, all files analyzed.

| Check | New findings |
|---|---|
| cppcheck (high-signal rules) | 0 |
| clang-tidy (`bugprone-*`) | 0 |
| Duplicated code (PMD CPD) | 0 |
| Function complexity (lizard) | 0 flagged of 11 changed functions; `pgbuf_dump ()` dropped from 11 to 7 |

## Testcase PRs

Neither linked TC PR changes any file, so there is no label, answer file or placement to judge.

| PR | Head | Changed files |
|---|---|---|
| [cubrid-testcases#5588](https://github.com/CUBRID/cubrid-testcases/pull/5588) | `d96e256871cedf6b1c077e8354b6231793bf12ad` | 0 |
| [cubrid-testcases-private-ex#6388](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/6388) | `e1807cd9d9211e67174cf7b2dd585cc38df0ab87` | 0 |

`cubrid-tc-rules-check --pr 9650 --base origin/develop --fetch` printed the same result for both:

```
PASS: 0 error(s), 0 warning(s), 0 waived, 0 TC file(s) checked, 0 skipped
```

Omitting SQL and shell tests is reasonable, because a normal build has no behavior that SQL could observe.

## Unverified risks

None is material to merging. Both apply only to `CUBRID_DEBUG` builds at `page_validation_level=all`, where F2 stops the server first.

- **Scramble race:** `pgbuf_unfix ()` invalidates a BCB, releases its mutex, locks it again and scrambles the page without checking whether another thread has reused it (lines 3366-3377). Source argument only.
- **Double write buffer:** `pgbuf_is_consistent ()` reads only the volume, so a page still held in the double write buffer may look inconsistent. Source argument only.

Minor and pre-existing: the TDE log line in `pgbuf_rv_dealloc_undo ()` (page_buffer.c:17065) still prints the function name `pgbuf_rv_dealloc_page()`, which does not exist.

## Coverage and limits

- See [code-review-coverage.md](code-review-coverage.md).
- `CUBRID_DEBUG` was applied to `page_buffer.c` and its unit test only. The whole engine was not built with it.
- The full Release engine was not built; only `page_buffer.c` was compiled in Release. The PR author reports a full Release build.
- Crash recovery that replays the compensation record was not run in a live database. The unit test calls the recovery function directly.
- SQL, medium and shell suites were not run.

## Budget

- **Mode:** bounded, with no hard cap enforced. Two reviewers were used because the change is one commit in one engine file plus one test.
- **Systems, concurrency and storage (opus):** about 26 tool calls against a target of 25.
- **Recovery, HA and tests (sonnet):** about 37 against 25; about 12 of them rechecked the rebase.
- **Coordinator:** all builds, probes and replays. Its usage was not measured.
- **Dropped candidates:** none. The reviewers' P4 proposals for F3 and F5 are listed as P3, the lowest level this report uses.
