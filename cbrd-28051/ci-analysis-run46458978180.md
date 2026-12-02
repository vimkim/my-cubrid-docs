# CI analysis: PR #8844 (CBRD-28051), run 46458978180, test_shell

**Result:** the only `test_shell` failure, `shell/_06_issues/_17_1h/cbrd_20145_1/cases/cbrd_20145_1.sh`, is caused by this PR (PR relation `direct`, confidence high). It is not flaky. The DDL-time fixed-part check calls the client RPC `HEAP_GET_MAXSLOTTED_RECLENGTH` on every `CREATE TABLE`. The test compares the `communication_histogram` request list with masked numbers, so the new request row makes `histogram.result` differ from `histogram.answer`. A `/run rerun` would fail again. A decision is needed (see Actions).

## Scope

| Item | Value |
|---|---|
| PR head | `fe04a2e1a40196a048a062b4a98bcfada99a3d64` |
| Run | [46458978180](https://github.com/CUBRID/cubrid/actions/runs/46458978180) attempt 1 |
| Suites | `test_shell` only (requested subset). `cubrid-ci verify` exit 0, report mode `full`. Other suites: medium, sql, sql_by_cci SUCCESS by status; not analyzed. |
| Shell counts | planned 3735, passed 3704, failures 1, errors 0, skipped 30 |
| Testcase revision | private `tc/pr-8844` `02fbbe0d3ba6d3f79b85ba05cf4b8ed21a8505ea` |
| Collector | cubrid-ci 0.2.0 (fd05d75dc8ab) |
| Baseline | not collected (the diff names the new request directly) |

A four-suite collection first returned `collection_failed` for `test_sql` (retained-evidence identity mismatch in `raw/github/collect.log`). `test_sql` status is SUCCESS; the subset collection avoids that issue.

## Failure

- Step `cbrd_20145_1-4` NOK: `diff histogram.result histogram.answer failed`.
- Observed: the result has one extra row, `HEAP_GET_MAXSLOTTED_RECLENGTH  0 X 0+ 0 ...`, between `HEAP_CREATE` and `BTREE_FIND_UNIQUE`. The other `|` lines in `diff.txt` differ only in column spacing.
- Source: scenario 2 runs `test2.sql` (CREATE, INSERT, UPDATE, DELETE, SELECT) with `communication_histogram=yes`, extracts the "Histogram of client requests" block, masks every digit to `0`, and compares it with `histogram.answer`. So the test checks the set of request names.
- Cause: `check_min_record_size` (`src/object/schema_manager.c`) calls `heap_get_maxslotted_reclength` when the minimum record size grows, which includes every `CREATE TABLE` (old size 0). In CS mode that is one `NET_SERVER_HEAP_GET_MAXSLOTTED_RECLENGTH` request.
- Falsifier: an engine build without the check that still prints this row for `test2.sql`.

## History

`cubrid-tcc history`: 71 failures and 1617 passes indexed (60-day window), signature `unknown`; the test fails whenever the client request set or statistics change. `cubrid-tcr check`: `no_match`. The history does not make this occurrence flaky, because the diff names the request this PR adds.

## Actions (decision needed)

1. **A (recommended):** accept the one extra request per growing DDL and add the `HEAP_GET_MAXSLOTTED_RECLENGTH` row to `histogram.answer` (and any debug variant) on private `tc/pr-8844`; then `/run rerun 46458978180`.
2. **B:** engine change so DDL makes no new request, for example compute the limit on the client from the page size, or fetch it once per client and cache it. Caching still shows the row once, so only a client-side computation keeps the histogram unchanged; it duplicates the server's slotted-page formula. Needs a new engine head and `/run all`.
