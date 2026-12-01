# CBRD-28550: answer S_DOESNT_FIT for an OOS expansion before reading its chunks

Measurement and verification record, 2026-12-01. Raw logs named `evidence/...` below are kept only in the
local `cbrd-28550/evidence/` directory, which Git ignores; the figures here summarize them. The scripts in
[`bench/`](bench/) reproduce the measurement.

Engine commit: `475cec71b2` on branch `CBRD-28550` (worktree `/home/vimkim/gh/cb/CBRD-28550`, base
`95d0fdc4cc`; pushed to `vimkim/cubrid` `CBRD-28550`). Build: `debug_gcc` preset.

## Change

`heap_record_replace_oos_oids ()` (`src/storage/heap_oos.cpp`) used to read every OOS chain of a record and only
then, in `heap_oos_build_record ()`, compare the expanded length with the caller's area and answer
`S_DOESNT_FIT`. A client fetch that expands OOS into its copy area grows the area and retries, so it read each
chain twice.

Now:

1. `heap_oos_parse_stubs ()` parses the inline stubs (chain reference and full length; no chunk read).
2. `heap_oos_compute_layout ()` sizes the expanded record from the stub lengths.
3. `heap_oos_expansion_doesnt_fit ()` — the single S_DOESNT_FIT condition, equivalent to the two former
   branches in `heap_oos_build_record ()` — runs before any chunk read. `heap_oos_build_record ()` only
   asserts it.
4. `heap_oos_read_values ()` reads the chains (one `oos_read_many`) only when the record fits.

The expanded bytes and the protocol (negative `recdes.length` with the needed size) are unchanged.

## Results

### Unit tests (`unit_tests/oos/sql/test_oos_sql_visible_version.cpp`)

Same test source run against the original `heap_oos.cpp` (baseline) and against the fix:

| Test | Baseline | Fix |
|---|---|---|
| ExpandRetryPreservesCallerBufferAndStoredReference (new counter checks) | FAILED: S_DOESNT_FIT calls read chains (1), retry total 2 | OK |
| DoesntFitIsAnsweredBeforeAnyChunkRead (new) | FAILED: `read_many_calls` 1/2/3 where 0/0/1 expected | OK |
| ClientFetchOfRowLargerThanCopyAreaReadsChainOnce (new, `db_get` → `xlocator_fetch`) | FAILED: `read_many_calls` 2 | OK (1) |

Logs: `evidence/ctest-vv-before.log`, `evidence/ctest-vv-after.log`.

Full configured ctest (80 tests: 63 OOS tests, 15 OOS DB fixtures, one page-buffer and one byte-span test): 100% passed,
`evidence/ctest-all-after.log`.

### End-to-end measurement (CS mode, scratch DB `oosbench`)

Table `t_oos_fetch`: 100 rows, `payload BIT VARYING` of 64 KB each (OOS), copy area starts at one 16 KB page.
Scripts: `bench/load.sh`, `bench/prepare_trigger.sql`, `bench/unload.sh`, `bench/client_update.sql`,
`bench/pagefetch_bench.sh` (server `Num_data_page_fetches` delta, statdump watcher), `bench/gdb_count.sh`
(server breakpoint hit counts).

| Workload | Metric | Baseline | Fix |
|---|---|---|---|
| `cubrid unloaddb -C` (`xlocator_fetch_all`) | `oos_read_many` calls | 104 | 100 |
| | `heap_oos_build_record` calls | 104 | 100 |
| | data page fetches (3 runs) | 3900 / 3900 / 3900 | 3836 / 3828 / 3828 |
| | unloaded object file md5 | `9aa807e9…` | `9aa807e9…` (identical) |
| Client-side UPDATE, table with UPDATE trigger (`xlocator_fetch`) | `oos_read_many` calls | 400 | 200 |
| | `heap_oos_build_record` calls | 400 | 200 |
| | data page fetches (3 runs) | 41882 / 41833 / 41814 | 41328* / 37237 / 37218 |

`heap_record_replace_oos_oids` calls are unchanged (178 unload, 820 update): the same number of fetch attempts,
but the S_DOESNT_FIT attempts no longer read chains. *First run after server start; runs 2–3 are steady state
(about −11%).

The UPDATE still reads 2 chains per row after the fix: the client fetches each instance twice in that
workload, and each fetch now reads its chain once (not investigated further).

Evidence: `evidence/bench/*.tsv`, `evidence/bench/gdb-*.result`, `evidence/bench/gdb-*.log`.

### Regression (native cubrid-testkit, contained, engine 475cec7)

- SQL `sql/_36_guava/cbrd_26659` (28 OOS cases, cubrid-testcases origin/develop `96fe5e0d2`): 28/28 success,
  verify rc 0. Attempt `/home/vimkim/tk/c28550-sql1`, log `evidence/sql-attempt1.log`.
- Shell OOS cases cbrd_26527, cbrd_27780, cbrd_28072, cbrd_28073, cbrd_28166, cbrd_28255
  (cubrid-testcases-private-ex origin/develop `5291f410a`): 6/6 success, verify rc 0. Attempt
  `/home/vimkim/tk/c28550-sh1`, log `evidence/shell-attempt1.log`.

Other checks: `cubrid-static-check 95d0fdc4cc..475cec71b2` reported no new cppcheck, clang-tidy or
duplicate-code finding and no complexity flag (`evidence/static-check.log`); release-style compile of `heap_oos.cpp` (`-O2 -DNDEBUG -Wall -Werror`)
`evidence/release-syntax-check.log`; codestyle (astyle) unchanged for both files (lefthook pre-commit).

## Remaining risks

- A chain read error (corrupt chain) on a record that does not fit now surfaces on the retry rather than on
  the first attempt. Both return `S_ERROR` to the caller in the end.
- The early answer allocates nothing for payloads; previously the S_DOESNT_FIT attempt also allocated and
  zero-filled every payload buffer. No behavior depends on that.
- Not run: full SQL/medium/shell suites (CI), isolation suite (`isolation/*/cbrd_26517_oos`), release build of
  the whole tree.
