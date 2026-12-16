# Code review: CUBRID/cubrid#9031 (CBRD-28064) at `62eae1535f` (round 4)

- **PR:** [CUBRID/cubrid#9031](https://github.com/CUBRID/cubrid/pull/9031), "[CBRD-28064] Reuse OOS read buffers and reduce per-value read cost" (Ready for review, author `vimkim`, base `develop`)
- **JIRA:** [CBRD-28064](https://jira.cubrid.org/browse/CBRD-28064)
- **Review goal:** the `cubrid-pr-flow` self-review gate for the pinned head. The PR was rebased over 151 develop commits after round 3, with a conflict in `src/storage/heap_oos.cpp`. This round checks the rebase, the PR's interaction with the new develop code, and the merge with the current develop tip.
- **Snapshot (2026-12-16 KST):**
  - base (develop tip) `71fa3bcf8437261706c2dcfc94e7bcfd856803c0`
  - merge-base `bcd8e54448be160528850060edc971b031c31267`
  - head `62eae1535f97bbbc3992150183e3518ac3d354d4`
  - Diff: `git diff bcd8e54448be160528850060edc971b031c31267 62eae1535f97bbbc3992150183e3518ac3d354d4`. 8 files, +1115/-279, sha256 `cae521fd…08095ebd`.
  - Previous reviewed head: `28a97b1a3baf0615541ff76dbbcbfb34fe6dd442` on `dd84074ab8` ([round 3](pr-9031-review-round3.md), [round 2](pr-9031-review-round2.md), [round 1](pr-9031-review.md))
- **Reviewer:** `cubrid-code-review` (coordinator plus 2 specialist subagents)

OOS means Out-of-row Overflow Storage. An OOS *stub* is the 24-byte reference that a heap record keeps in place of the value.

## Verdict

**`no-confirmed-findings`.** **Follow-up review required: no.**

No P0, P1 or P2 defect was confirmed in the inspected scope.

- **The conflict resolution is correct.** It keeps develop's internal LOB handling and every stub check. The base and head read paths agreed on about 1.2 million randomized rows.
- **The PR also works on the current develop tip.** The base is one commit ahead of the merge-base: [CBRD-28281] (#8493), which reuses emptied OOS pages in place. The merged tree was built and tested.
- **No new develop code was found that keeps a borrowed OOS value too long.** The paths that hold several rows at once either exclude OOS records or clone the values.
- **One new non-blocking item (m-5):** the PR's fast `BIT VARYING` reader does not know a marker form that develop added. No way to store such a value was found.

**Before CI:** both TC branches are behind the engine's new base (see [Testcase PRs](#testcase-prs)). CI on this head would fail on testcases whose answers changed with internal LOB, for reasons unrelated to this PR.

A zero-finding result does not guarantee that the PR is safe to merge. CI and the TC Merge Gate are judged separately.

## What changed since round 3

`git range-diff dd84074ab8..28a97b1a3b bcd8e54448..62eae1535f` isolates the PR's own change:

| Old commit | New commit | Change |
|---|---|---|
| `c08136b8bd` | `33b897ce65` | Adapted to internal LOB (CBRD-26929) in `heap_file.c` and `heap_oos.cpp`: the LOB locator parameters, the two "not a LOB" asserts, and a LOB skip in `decode_attr`. `oos_file.cpp` takes develop's `INT64` length arguments and comment wording. |
| `28a97b1a3b` | `62eae1535f` | Same change, with the new LOB parameters in the signatures |

## Confirmed findings

None at P0, P1 or P2.

## Minor findings (non-blocking)

### m-5 (P3, new, latent): the fast VARBIT reader rejects develop's stream-marked form

- **Where:** [`heap_attr_readval_varbit`](https://github.com/CUBRID/cubrid/blob/62eae1535f97bbbc3992150183e3518ac3d354d4/src/storage/heap_file.c#L13598).
- **What differs:** CBRD-26929 (#8884) added a branch to the generic VARBIT reader for a "stream marker", a special image whose length field holds a negative marker. csql uses it to fetch `BLOB_TO_BIT ()` output. The PR's reader treats that field as a bit length and returns `ER_TF_BUFFER_UNDERFLOW`.
- **Evidence:** running both readers on the same marked image gives `rc=0` with the merge-base code and `rc=-313` with the head code. Ordinary images decode identically.
- **Why it is not a defect today:** a marked image is never meant to be stored in a heap row, and no path that stores one was found.
  - [`heap_attrinfo_start_set`](https://github.com/CUBRID/cubrid/blob/62eae1535f97bbbc3992150183e3518ac3d354d4/src/storage/heap_file.c#L15321) rejects such values.
  - The coordinator stored `BLOB_TO_BIT ()` results through `INSERT … VALUES (subquery)`, `INSERT … SELECT`, `UNION ALL`, `UPDATE`, host variables, and a table with triggers (which inserts through the client workspace). All 7 rows held the real 24,000-bit content.
- **If it ever became reachable:** the read would fail with an error. It would not return wrong data.
- **Suggested fix (optional):** pass a negative length to the generic reader, or state in the comment that a marked image is never stored in a heap row.

### Carried from rounds 2 and 3, unchanged

- **m-1 (P3):** in [`heap_attrvalue_ensure_oos_buf`](https://github.com/CUBRID/cubrid/blob/62eae1535f97bbbc3992150183e3518ac3d354d4/src/storage/heap_file.c#L13325), if the doubled allocation fails and the exact-size retry succeeds, `NO_ERROR` is returned while `ER_OUT_OF_VIRTUAL_MEMORY` is still set.
- **m-2 (design note, not measured):** each OOS column slot keeps its largest buffer until `heap_attrinfo_end`.
- **m-3 (test strength):** `ReusedOosBufferCleansUpAfterError` does not assert `oos_buf_cap` or the grouped path. `TruncatedAndOverflowVarbitSetsError` does not check slot state after the inline failure. No PR test mixes LOB and OOS columns in one record; this review covered that with its own probes.
- **m-4 (comment wording):** the `copy = false` comment leaves out catalog default values, and the `heap_attrinfo_set_converted` header reads as if code copies `oos_buf` values.

## Safety facts checked in this round

### Internal LOB boundary

Internal LOB columns now keep an OOS stub as a *locator*, tagged with a kind in bits 61–62 of the stub's length field. The PR's `decode_attr` parses stubs by hand, so this was the main rebase risk.

| Fact | Evidence | Level |
|---|---|---|
| A LOB or reserved-kind stub in an ordinary column is rejected as in develop. | The kind bits make the raw length exceed `DB_MAX_STRING_LENGTH`, so the fast path is skipped and develop's own `decode_stub` raises `ER_HEAP_OOS_BAD_INLINE_HEADER`. | 4 |
| LOB columns never enter the grouped read and never use `oos_buf`. | `heap_oos_attr_is_internal_lob` skips them. They go through develop's unchanged locator path. | 4 |
| A slot that held a LOB locator is always cleared. | `heap_attrvalue_can_skip_clear` returns false for BLOB and CLOB. The differential probe asserted this on every LOB value. | 4 |
| LOB and OOS columns in one record read correctly. | SQL: 24 rows with 2 CLOB, 1 BLOB and 20 OOS columns and alternating NULLs. The MD5s checked (one CLOB and two OOS columns per row) match values computed outside the database. | 5 |

### Values that live across rows

The PR makes an OOS `DB_VALUE` point into a buffer that the next row overwrites. Develop gained several paths that hold more than one row.

| Develop change | Result |
|---|---|
| Page batch: MIN/MAX (CBRD-28355), IN list (CBRD-28753) | A chunk with an OOS record falls back to row-by-row execution (`expr_batch.c:4937`), before any column is read. |
| Batched nested-loop join (CBRD-28887) | Outer values are deep-cloned. |
| GROUP BY without sort (CBRD-27187) | Works on list-file tuples, not on attribute slots. |
| Predicate columns read again after the row lock (CBRD-28824) | The value list is pointed at the fresh values after the re-read. Tested with two sessions. |
| Histogram sampler (CBRD-28750, 28113, 28745) | Strings are copied before the next row. |
| Partition routing (CBRD-28621), CDC (CBRD-26939), compactdb, index key update | Values are used before the next read, or copied. |
| Sort on a normalized key (CBRD-28360) | Works on packed list-file and index-sort bytes. |
| Row number predicate (CBRD-28635), index MIN/MAX (CBRD-28116) | No value ownership code in the change. |

These are source-level results (level 2–3), supported by the SQL probes below. Only two places initialize attribute slots, both set the new fields, nothing copies a slot structure, and only `heap_attrinfo_end` frees the buffers.

### Merge with the develop tip (#8493)

- #8493 does not change the read helpers or `oos_read_many`.
- An emptied page now stays an OOS page. A stale reader then finds a missing slot or a different identity stamp, and the PR passes both stamps to develop's checks unchanged.
- The merged tree (`3c424780be`) builds, and its tests behave like those of the develop tip alone.

### Shared challenge

Both reviewers independently answered the same question: can any develop code added since `dd84074ab8` see an OOS value or slot in a state the PR changed, and so get wrong data, a dangling pointer, a leak or a skipped check?

- **Rebase and LOB reviewer (opus):** no reachable case. It found m-5, the only check the PR skips.
- **Develop interaction reviewer (sonnet):** no reachable case, from source only.

## Checks run

| Check | Result |
|---|---|
| Debug build with OOS unit tests (head, merge-base, develop tip, merged tree) | All four succeed |
| All registered unit tests at the head (99 `ctest` entries, including the crash-recovery, serial and no-logging suites that round 3 skipped) | 98 pass. `test_oos_vacuum_server` fails, and also fails on the merge-base (see below). `test_oos_sql_crud`, which holds the PR's tests, passes. |
| Same suite on the merged tree (100 entries) | Only `test_oos_vacuum_server` fails. Three recovery tests first failed because the Java PL server could not start from the scratch install. They failed the same way without the PR, and passed with `stored_procedure=no`. |
| Base-versus-head differential of the whole OOS read path (real code, page access stubbed) | 0 result mismatches over about 1.2 million rows, with LOB, NULL, pending and corrupt stubs. The coordinator's replay of 80,036 rows also gave 0. |
| `oos_read_many` differential against the merged tree | 0 mismatches in 900,000 cases; replay of 100,000 also 0. Seeded faults were detected. |
| SQL, server mode: the same 6,000 rows in a `FORCE_OUTLINE` table and an inline table, 41 statements (MIN/MAX, IN lists, all join methods, GROUP BY, window functions, partitions, UPDATE, MERGE, ODKU, DELETE, CREATE INDEX) | Identical output (10,807 lines) at the head and on the merged tree; `checkdb` clean |
| SQL, two sessions: an UPDATE waits on rows whose OOS predicate columns another transaction changes and commits | Waited 4 s, then 24 rows updated; final contents identical to the inline table |
| SQL: OOS `SEQUENCE` and `MULTISET` join, GROUP BY, DISTINCT, unnest and UPDATE | Identical to the inline table |
| `cubrid-static-check` | 0 new cppcheck, clang-tidy or clone findings. 2 complexity flags: `heap_attrvalue_resolve_plan` (+6) and the new `decode_attr` (19). |

When two fields of one record are corrupt, the head can report a different one of the two errors than the base. Both versions fail and set an error, so this is not counted as a defect.

### Pre-existing failure, not caused by this PR

`test_oos_vacuum_server` fails on the merge-base, the develop tip and this head alike. Two cases expect `ER_HEAP_OOS_BAD_INLINE_HEADER` (-1396) from `heap_recdes_get_oos_refs`:

- `HeapRecdesGetOosRefsRejectsShortFieldBeforeAnotherAttribute`, which gets -1
- `HeapRecdesGetOosRefsRejectsStubFieldPastRecordEnd`

The other 17 cases pass on the merge-base and the head. The function was reworked for internal LOB (CBRD-26929, #8884), which is the likely origin but was not bisected. It needs its own issue.

## Testcase PRs

| TC PR | Head | Changed files | `cubrid-tc-rules-check` | Baseline |
|---|---|---|---|---|
| [CUBRID/cubrid-testcases#4831](https://github.com/CUBRID/cubrid-testcases/pull/4831) | `1d682749ff` | 0 | PASS | 89 commits behind develop |
| [CUBRID/cubrid-testcases-private-ex#5561](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/5561) | `9c28fff64b` | 0 | PASS | 122 commits behind develop |

```
$ cubrid-tc-rules-check --repo /home/vimkim/gh/cubrid-testcases/develop --pr 9031 --base origin/develop --fetch
cubrid-tc-rules-check origin/tc/pr-9031 (1d682749ff) vs origin/develop (merge-base e2cc911dba)
PASS: 0 error(s), 0 warning(s), 0 waived, 0 TC file(s) checked, 0 skipped
Format only: label truth, the bug path, placement, and known wrong results need a reviewer.
exit=0

$ cubrid-tc-rules-check --repo /home/vimkim/gh/cubrid-testcases-private-ex/develop --pr 9031 --base origin/develop --fetch
cubrid-tc-rules-check origin/tc/pr-9031 (9c28fff64b) vs origin/develop (merge-base a418b83a83)
PASS: 0 error(s), 0 warning(s), 0 waived, 0 TC file(s) checked, 0 skipped
Format only: label truth, the bug path, placement, and known wrong results need a reviewer.
exit=0
```

- **No rulebook breach.** With no changed file there is no label, Coverage line, bug path, placement or comment to judge. The rulebooks have not changed since round 3.
- **No TC change is needed.** The PR changes no SQL-visible behavior.
- **Sync the TC branches before `/run`.** `cubrid-pr-tc-base-check --pr 9031` fails with `tc-behind-engine`. The missing commits include `[CBRD-26929] Rename BLOB/CLOB to BFILE/CFILE and update answers for internal BLOB/CLOB`, and the engine head already has that feature.
- **Titles before merge.** Both TC PR titles still contain `Draft: TC changes for PR`. That matters only if a TC PR is merged rather than closed.

## Coverage

| Path or invariant | Owner | Result |
|---|---|---|
| `heap_oos.cpp`, `heap_oos.hpp`, `heap_oos_value_ref.hpp`: conflict resolution and LOB skip | rebase and LOB reviewer | Done |
| `heap_file.c`, `heap_file.h`, `heap_attrinfo.h`: read paths, slot states, class switch | rebase and LOB reviewer; slot copies and frees by develop interaction reviewer | Done |
| `oos_file.cpp`: grouped read, including the merge with #8493 | rebase and LOB reviewer, coordinator | Done |
| Develop consumers of slot values (151 commits) | develop interaction reviewer; CBRD-28360, 28635 and 28116 by the coordinator | Done at source level, with SQL probes |
| `test_oos_sql_crud.cpp` | coordinator | Runs and passes; unchanged since round 3 |
| Recovery | Not applicable | Read path only. The recovery suites were run as regression checks. |
| HA | Partial | Replication key use in `locator_update_index` was checked. The record and log formats do not change. `log_applier.c` was not read. |
| TC PRs | coordinator | Done |

**Not covered:**

- An HA pair, and CDC or flashback at run time.
- A read that overlaps #8493's in-place page reuse in another session. This has a source argument only.
- LOB values near 1 GB or larger.
- Out-of-memory paths were not run again in this round.
- Performance was not measured again. The figures in the PR description were taken before this rebase.

## Budget

- **Mode:** bounded. The user set no absolute budget, so there were only targets and no hard cap.
- **Agents:** 2 reviewers at effort xhigh, each with a target of about 30 minutes. No retries and no nested agents.
  - Rebase and LOB (opus): about 19 minutes, 67 tool uses, about 361k tokens reported.
  - Develop interaction (sonnet): about 13 minutes, 122 tool uses, about 88k tokens reported.
- **Coordinator:** four builds, test runs, SQL probes, replay, TC checks and publication. Usage was not measured.

## Approval

Not submitted. The authenticated account `vimkim` is the PR author, and GitHub does not allow self-approval.
