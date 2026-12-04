# Coverage: CUBRID/cubrid#8369 at 1c88c9da61

Pinned scope: `git diff a76b0c0f689b3148eb70d63901817872bfbdd3ce 1c88c9da614efc872aef03eac48c43f8a2e58639`. One changed path.

| Path / invariant | Primary owner | Secondary | Evidence | Result | Remaining action |
|---|---|---|---|---|---|
| `src/storage/heap_file.c` new `heap_attrvalue_copy_lob` (L15177-15237): same calls, order, arguments as both removed blocks | reviewer-systems (opus) | reviewer-lob (sonnet), coordinator replay | Token diff (level 4, mechanical): the only residual is the scope of the `HFID hfid; char lob_path_prefix[PATH_MAX];` declarations | Equivalent | none |
| Caller `heap_attrinfo_dbvalue_to_recdes` (L15238-15294): error-code mapping, `&class_oid` lifetime, NULL-ELO guard kept | reviewer-systems | reviewer-lob | Source (level 3), compile (level 4) | Equivalent | none |
| Caller `heap_attrinfo_transform_variable_to_disk` (L15787-15920): same | reviewer-systems | reviewer-lob | Source (level 3), compile (level 4) | Equivalent | none |
| `HEAP_WRITTEN_LOB_ATTRVALUE` double-copy guard across the `S_DOESNT_FIT` retry loop and OOS serialize paths | reviewer-lob | reviewer-systems | Source path argument (level 3). The state is set at the same point, before the error return. | Preserved | none |
| LOB file lifecycle (`db_elo_copy_with_prefix`, rollback cleanup through `tx_lob_locator_clear`) | reviewer-lob | — | Source (level 3) | Unchanged call. No new leak. | none |
| Concurrency (latches, shared state) | reviewer-lob | — | Source (level 3): the helper has no statics or globals, and the call order is the same | Not affected | none |
| Recovery / WAL / HA (log records, on-disk bytes, replication) | reviewer-systems | — | Source (level 3): no log record or RV index change; same dbvalue reaches `data_writeval` | Not affected | none |
| C/C++ compile, warnings (server `cubrid` and SA `cubridsa` targets) | coordinator | reviewer-lob (-O2 compile) | `just configure-build` debug_gcc: both `heap_file.c.o` targets compiled with no warnings (level 4) | Clean | none |
| Static analysis (cppcheck, clang-tidy, CPD, lizard) | coordinator | — | `cubrid-static-check`: 0 new findings. CCN fell by 3 in each caller. | Clean | none |
| Runtime unit test `test_oos_sql_deferred_write_*` | coordinator | — | Test binary built. Not run: no CUBRID install or `CUBRID_DATABASES`, and install is blocked by an unrelated develop unit-test build break | Not run | optional; gha-ci at the head covers LOB SQL regression |
| Linked TC PRs (testcases#3991, private-ex#4700) | coordinator | — | Both have 0 changed files; checker PASS on both | No TC change; none is needed for a refactor with no behavior change | none |

## Shared challenge

Question: is the refactor exactly behavior-preserving at both call sites, on every success and error path?

- reviewer-systems (opus): yes. Calls, frees, state transitions and returns are all identical. Evidence level up to 5 by its scale (complete source comparison).
- reviewer-lob (sonnet): yes. Its independent token comparison (`tok.py`) also shows declaration scope as the only residual.
- Coordinator: an independent token diff (evidence/token-diff.txt) gives the same result.

## Not-applicable domains

- HA-specific apply and replay: not affected. The change touches neither log production nor replication records.
- Crash recovery replay: not needed. The PR writes no log record, and the copy is an external LOB file operation that is the same call as before.
