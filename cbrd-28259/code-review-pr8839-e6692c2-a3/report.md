# Code review: CUBRID PR #8839 at `e6692c2d05` (CBRD-28259), attempt 3

**Goal.** This is the third round of the cubrid-pr-flow self-review gate for [CUBRID/cubrid#8839](https://github.com/CUBRID/cubrid/pull/8839), "Load partitions with batch inserts in server-side loaddb". It verifies the fix commit for F2 [P2] and checks the PR at the new head for regressions.

**Most consequential result.** F2 is fixed, and no new defect was found.
- `flush_records ()` now inserts one row at a time whenever the error control file lists any error. A filtered error raised during insert therefore skips only its own row.
- F2 replay on head: the partition and the ordinary table each keep 99 of 100 rows. At the previous head the partition kept 0; on base the ordinary table kept 0.
- The fix has a deliberate cost. Ordinary-table loads given an error control file now take the per-row path. Develop used the batch path for these loads unless the file listed `-670`, and that batch path could silently lose whole batches.
- In a debug timing on a busy host, those loads took about 1.24× as long as develop. Loads without an error control file are unchanged.
- This cost is recorded as a non-blocking item for the PR description.

## Verdict and follow-up

- **Verdict:** `no-confirmed-findings`.
- **Follow-up review required:** no.
  - The fix has execution evidence on head.
  - Both reviewers' source chains agree.
  - The remaining items are non-blocking notes and source-only risks that predate this PR.
- **Findings:** P0 0, P1 0, P2 0, P3 0 confirmed.
- **Non-blocking items:** M1, M5, N1 and N2 below.
- **F2 [P2] from the previous round:** fixed and verified.

## Snapshot

| Item | Value |
|---|---|
| Repository | CUBRID/cubrid, PR #8839 (draft, open), `CBRD-28259` → `develop` |
| Base = merge base | `7bfcaf7c8c817e663b0e110f45d3857b0c3bf0f5` |
| Previous reviewed head | `3480a79914409749eaa9c6e1e9f022042d638fa3` ([report](https://github.com/vimkim/my-cubrid-docs/blob/main/cbrd-28259/code-review-pr8839-3480a79-minor/report.md)) |
| Head | `e6692c2d0542d0594a584a7bc6568d4d794bb0d4` (child of `3480a79914`) |
| Full comparison | `git diff 7bfcaf7c8c817e663b0e110f45d3857b0c3bf0f5 e6692c2d0542d0594a584a7bc6568d4d794bb0d4`. Touches `load_server_loader.cpp`, `load_server_loader.hpp`, `locator_sr.c` and `locator_sr.h` (+19/−47). Patch sha256 `e8b54d0a…24f8`. |
| Incremental comparison | `git diff 3480a79914409749eaa9c6e1e9f022042d638fa3 e6692c2d0542d0594a584a7bc6568d4d794bb0d4`. Touches `load_server_loader.cpp:1004-1008`, and removes `has_errors_filtered_for_insert ()` from `locator_sr.c` and `.h` (+5/−17). Patch sha256 `b9a42378…099f`. |
| Snapshot time | 2026-12-01T00:18+09:00. Base and head were rechecked before publication. |

## What the fix changes

[`load_server_loader.cpp:1004-1008`](https://github.com/CUBRID/cubrid/blob/e6692c2d0542d0594a584a7bc6568d4d794bb0d4/src/loaddb/load_server_loader.cpp#L1004-L1008):

```cpp
insert_errors_filtered = !m_session.get_args ().m_ignored_errors.empty ();
```

This replaces the `-670`/`-886` allow-list. With `insert_errors_filtered` true, the per-row branch (`:1011`) inserts each row in its own system operation with `SINGLE_ROW_INSERT`.

## When `m_ignored_errors` is non-empty

Both reviewers established this from the source (level 3).
- **Only writer:** `load_db.c:741`, inside `if (!args.error_file.empty ())`.
- **With any error control file, the list is never empty:**
  - `er_filter_fileset ()` first runs `init_load_err_filter ()`, which pre-sets the default notification codes: 0, `-24`..`-33`, `-125` and `-614` (`load_object.c:1004-1015`).
  - `+DEFAULT` leaves `-614` set (`:1022-1032`).
  - So any error control file, even an empty or comment-only one, routes the load per-row.
- **Without an error control file:** the list is empty. Nothing can be filtered, because `is_error_filtered ()` does an exact lookup (`load_error_handler.cpp:162-170`). HA-off loads keep the batch path, and a batch failure fails the session.
- Every load in which a filtered error can arise during insert is therefore on the per-row path. Every load without an error control file is unchanged.

## Verification on head

Builds: head debug `11.5.0.3143-e6692c2`, base debug `11.5.0.3139-7bfcaf7`.

**F2 replay** (`coordinator/probe-fidx/head`):
- Table: a partition with a `TO_DATE (s, 'YYYY-MM-DD')` function index, plus an ordinary table with the same index.
- Input: 100 rows, one with a bad date.
- Command: `cubrid loaddb -C -u dba -d <obj> --error-control-file=<file containing -784> <db>`.

| Table | base `7bfcaf7c8c` | previous head `3480a79914` | head `e6692c2d05` |
|---|---|---|---|
| Partition `tf__p__p0` | 99 | **0** ("0 failed") | **99** |
| Ordinary `tfo` | **0** ("0 failed") | 0 | **99** |
| Unfiltered control | fails on line 101 (`-784`) | same | same |

**Regression probe for unique statistics** (`coordinator/probe-670`): the attempt-2 `-670` set, rerun on head.
- Tables: partitions and ordinary tables, including partial-row failures, two rollback cases and a restart.
- Every unique-index header matches the actual rows: 1000/0/1000 for loaded tables, 0 for rolled-back ones, and unchanged after restart.
- `checkdb -S` and `-C` both exit 0.

**Timing** (`coordinator/perf/summary.txt`):
- Setup: debug builds, 200,000 rows, a PK plus one more unique index, five rounds.
- The host load average was 35-80. Round 4 is excluded from the medians because every head load in it took 3-4× as long as in the other rounds.
- "With control file" means a file listing only `-1109`, which is never raised at insert.

| Load | Base median | Head median | Head / base |
|---|---|---|---|
| Ordinary table, no control file | 3.57 s | 3.47 s | 0.97× |
| Ordinary table, with control file | 3.84 s | 4.76 s | **1.24×** |
| Partition, no control file | 5.93 s | 3.90 s | **0.66×** (the PR's goal) |
| Partition, with control file | 4.84 s | 4.49 s | 0.93× |

## Safety facts and effects outside the diff

| ID | Fact | Owner | Evidence | Status |
|---|---|---|---|---|
| SF-1 | The ignored-error list is non-empty exactly when an error control file is given. The one exception, `+DEFAULT` with `+614`, filters nothing. | Both | `load_db.c:720-742`, `load_object.c:1004-1166`; level 3 | Holds |
| SF-2 | With an empty list no error is filtered, so the batch path never drops a batch silently | Both | `load_error_handler.cpp:75-82, 162-190`; level 3 | Holds |
| SF-3 | A filtered error on the per-row path rolls back exactly one row's heap, index, unique-statistics and OOS writes | Both | `locator_sr.c:6836-7187`, `btree.c:33163-33172`, `heap_oos.cpp:892-905`. Level 3, and level 5 from the F2 replay and the `-670` probe. | Holds |
| SF-4 | The operation type is fixed for the session, so a scan cache never mixes unlogged and logged statistics | Locator/storage | `load_server_loader.cpp:1008, 1016`; level 3 | Holds |
| SF-5 | Loader workers take no locks on the per-row path, and partition pruning is not reached | Concurrency/HA | `lock_manager.c:7273-7305`, `load_server_loader.cpp:971`; level 2-3 | Holds |
| SF-6 | HA replication items and LSAs do not depend on `op_type`, and an HA-on load without a control file keeps `MULTI_ROW_INSERT` | Concurrency/HA | `replication.c:297-550, 814`, `log_manager.c:2349-2353`; level 3 | Holds (source only) |

## Minor and non-blocking items

- **M1, the PR description (carried over and extended).** The description still says that:
  - the per-row path uses `MULTI_ROW_INSERT`;
  - result data is unchanged;
  - ordinary tables are unaffected.
  
  At this head:
  - any error control file sends every class through the per-row `SINGLE_ROW_INSERT` path;
  - ordinary tables now keep every valid row and exact unique statistics, which fixes losses that already existed on develop;
  - `-886` is handled.
  
  The description should state this and the cost in M5.
- **M5, cost for ordinary tables with an error control file (trade-off accepted in the fix).**
  - Ordinary-table loads given an error control file that lists neither `-670` nor `-886` move from the batch path to the per-row path. That is about 1.24× in the debug timing above.
  - Develop already used the per-row path when `-670` was listed.
  - Develop's batch path silently lost whole batches whenever a listed error was raised during insert.
  - Optional refinement: do not count the default notification codes as insert filters, so that an empty, comment-only or `+DEFAULT` file keeps the batch path. Dropping code 0 from the defaults would also close N1.
  - A faster correct alternative, retrying a failed batch row by row, must restore each row's OOS stub before the retry. `heap_oos_finalize_record ()` overwrites it in the batch, and the abort deletes those chains. It must also restore the scan-cache statistics and unfix any page left fixed. See the locator-storage report.
- **N1 (P3, source only, older than this PR).** Code 0 is among the default filtered codes.
  - Suppose a release build returns an error without calling `er_set`. Then `er_errid () == 0` counts as filtered, and the row is skipped silently.
  - Debug builds stop at `ASSERT_ERROR ()`.
  - Base had the same exposure, and on its batch path a whole batch was lost.
- **N2 (note, source only, older than this PR).** CDC visibility of loaded rows depends on the path.
  - The per-row path writes `LOG_SUPPLEMENT_INSERT` records. The batch path writes none.
  - The concurrency/HA reviewer suspects the following, unverified: a row rolled back by a filtered error may leave its supplemental record, which the CDC extractor could report as a phantom INSERT.
  - This also applies on develop to `-670` loads and to every partition load.
  - Worth a separate issue if CDC with loaddb matters. The carried M4 is folded in here.
- **Regression test.** No testcase for F2 is in the engine diff. Testcases belong in the TC PRs. Suggested case: a partition load with a function index, one bad row, and the error filtered; `COUNT(*)` should equal the valid rows.

## Coverage and verification

See [coverage.md](coverage.md).

**Shared challenge question.** Both seats answered it independently: Locator/storage (opus) and Concurrency/HA (sonnet). Both answered yes by source:
- every load in which a filtered error can be raised during insert takes the per-row path;
- every load without an error control file stays on the batch path;
- no row loss, statistics corruption or partial state.

The coordinator's F2 replay, `-670` probe and timing provided the execution evidence.

**Checks run:**
- Head `just build-and-install` (debug_gcc): passed.
- F2 replay: passed.
- `-670` probe and `checkdb -S` / `-C`: passed.
- Timing, five rounds on head and base: table above.

**Not run:**
- HA replication.
- A release build, and release-build timing.
- Concurrent workers with duplicates spread across batches (concurrency/HA SR-B, which predates this PR).
- The CDC phantom-insert question (N2).
- An OOS-valued row failing with a filtered error. SF-3 covers it by source.

## Unverified risks and dropped candidates

- **Locator/storage:** 0 candidates. One source-only risk, SR-a, recorded as N1. Six hypotheses rejected with evidence.
- **Concurrency/HA:** 0 candidates. Four source-only notes, none caused by this commit:
  - SR-A became N1.
  - SR-B, the cross-worker transient duplicate, is theoretical and older than this PR.
  - SR-C became N2.
  - SR-D, the missing regression test, is listed above.
  
  Seven hypotheses rejected with evidence.
- No material unverified risk is attributable to the PR.

## Budget accounting

- **Mode:** bounded default. There is no explicit limit, and no hard cap was enforced.
- **Agents (2, no retries):**
  - Locator/storage (opus): about 32 tool calls, 118k tokens, about 4.5 minutes.
  - Concurrency/HA (sonnet): about 54 tool calls, 221k tokens, about 7.8 minutes.
  - Both stayed within their targets of about 50 calls and 20 minutes.
- **Coordinator:** one incremental build, two probe sets, ten timing databases, adjudication and publication. Usage was not measured separately.

## Artifacts

- **Local run directory:** `/home/vimkim/.local/state/cubrid-pr-flow/runs/review-8839-e6692c2d05-a3/`. It holds the manifest, patches, `build.log`, both reviewer reports, and `coordinator/probe-fidx`, `probe-670` and `perf` with raw outputs and `summary.txt`.
- **Published with this report:** `manifest.md`, `coverage.md`, `reviewers/locator-storage.md` and `reviewers/concurrency-ha.md`.
