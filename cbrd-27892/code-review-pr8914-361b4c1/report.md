# Code review: CUBRID/cubrid#8914 and cubrid-testcases-private-ex#5397 (CBRD-27892) at `361b4c1203`

Goal: re-review engine PR [#8914](https://github.com/CUBRID/cubrid/pull/8914) after the `CHANGES_REQUESTED` review at [`f1d8dd7a6c`](../code-review-pr8914-f1d8dd7a6c/report.md), together with its testcase PR [#5397](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/5397).

**Result:** the blocking defect F1 is fixed, and so are the two smaller concerns from the last review (CF-2 and CF-3). No defect introduced by either PR was confirmed. Testing found two crashes with `DEFERRED` triggers. Both also occur on the unmodified base, on tables without a LOB column, so they are reported as [pre-existing defects](#pre-existing-defects-outside-this-pr) and do not block this PR.

## Snapshot

| Item | Engine #8914 | Testcase #5397 |
|---|---|---|
| Base = merge base | `d0f62c4400d4cb86b3452bd186981f89012cc2de` | `05f68e76e0b0d873091ce622e08023c9b168b279` |
| Head | `361b4c120330a66f9a0d7b0462ef992e47e3186b` | `b32e89cf2c9379b2091dde16c49f29f8830bd781` |
| Size | 20 files, +1094 / -95 | 1 file, +382 |
| Patch SHA-256 | `f681ba4788c6dcfe8ad92461b215332a6c62f0e3590210e2a54ccd9928f91538` | `09f70a07ff63073424bcd74577082f8667ace060e718501a1dfa83c486af485e` |

Review date: 2026-12-29 (Asia/Seoul). Builds: `debug_gcc`, client/server mode.

Since the last review the author added `c9af6d1081` and `6451469cb3` and merged `develop` twice without conflict resolution. The PR's own lines in `heap_file.c`, `locator_sr.c`, `elo.c`, `es_posix.c` and `transaction_transient.cpp` did not change. This review therefore covers the new commits and how the unchanged part interacts with the merged `develop` commits. The rest relies on the two earlier reviews.

## Verdict and follow-up

| Item | Engine #8914 | Testcase #5397 |
|---|---|---|
| Verdict | `no-confirmed-findings` | `no-confirmed-findings` |
| Blocking count | 0 | 0 |
| Follow-up review required | no | no |
| Formal review | `APPROVE` | `APPROVE` |

This verdict does not guarantee that the merge is safe. CI and the TC Merge Gate are separate checks.

## Status of the previous findings

| ID | Previous state | Now | Evidence |
|---|---|---|---|
| F1 (P1) | `cub_server` aborted when an `UPDATE` moved a row to another partition and an `AFTER UPDATE` trigger read it | **Fixed** | Replay: the server stays up, the row is at `id = 20`, and the trigger log holds 20 ([output](evidence/probe-f1-cs.out)) |
| CF-2 | A failed flush of a new row could lose its cached `X_LOCK` | **Fixed, by source** | `locator_mflush_set_dirty()` restores `X_LOCK` when the OID is still temporary. No failing flush was executed |
| CF-3 (P3) | The refetch check could miss a row reallocated at the same address | **Fixed** | The row is now always refetched after `BEFORE` triggers. Nested-trigger replay gives the same rows with and without a LOB column ([output](evidence/probe-u1-cs.out)) |
| REC-2 / N2, S2 | A file could keep a stale name after a partial rollback | **Resolved by merged #9462** | Rollback moves the file back to its exact previous name. Savepoint, statement and full rollback were replayed ([output](evidence/probe-rb-cs.out)) |

**Why the F1 fix works.** The server takes no row lock on a row that a flush inserts, and an `UPDATE` that changes the partition inserts the row in its new partition. [`locator_mflush()`](https://github.com/CUBRID/cubrid/blob/361b4c120330a66f9a0d7b0462ef992e47e3186b/src/transaction/locator_cl.c#L4943-L4951) now drops the cached `X_LOCK` whenever it removes such a row from the client cache. The next read then asks for the version visible to the transaction, and the next write asks for a real `X_LOCK`. Before, the client asked for the newest version without a lock, which the server rejects with an assertion.

## Confirmed findings

None.

## Pre-existing defects outside this PR

Both need a `DEFERRED UPDATE` trigger and debug builds. The effect on a release build was not examined. A search of the local JIRA index found no matching issue; none was filed by this review.

| ID | What happens | Base `d0f62c4400` | Head |
|---|---|---|---|
| CONC-1 | `csql` aborts at `COMMIT` (`authenticate_access_class.cpp:867`) when two rows are each updated twice and one is then deleted. No partition is needed | Fails, INT and CFILE | Fails, INT and CFILE |
| CONC-2 | `cub_server` aborts (`locator_sr.c:2937`) at `COMMIT` after an `UPDATE` moves all rows to another partition and one is deleted | Fails, INT and CFILE | Fails for INT only |

Reproduction for CONC-1, where `t` is a plain table with rows 1 and 2:

```sql
CREATE TRIGGER t_df DEFERRED UPDATE ON t EXECUTE INSERT INTO t_log VALUES (obj.id, obj.v);
UPDATE t SET v = v + 1;
UPDATE t SET v = v + 100;
DELETE FROM t WHERE id = 2;
COMMIT;
```

For CONC-2, use a table partitioned on `id` and replace the two updates with one that moves every row, such as `UPDATE t SET id = id + 20`.

**Attribution.** Each scenario ran alone, with a server check after it, on both builds. Every scenario that fails on the head also fails on the base. In the other direction, `cfile_df_mvall_del` takes the server down on the base and passes on the head, because the PR now drops the stale lock for tables with a LOB column. `cfile_df_split` changes from a server abort on the base to the CONC-1 client abort on the head. Results: [head](evidence/matrix2-head.txt), [base](evidence/matrix2-base.txt), [no partition, head](evidence/matrix3-head.txt), [no partition, base](evidence/matrix3-base.txt).

One base cell (`cfile_df_mvall_up_del`) first ended with a connection failure because the previous scenario had stopped the server. A separate rerun gave the CONC-1 abort.

**Likely causes, by source.** For CONC-1, `its_deleted()` in `trigger_manager.c` fetches a row that is already marked deleted; the fetch returns nothing and sets no error. For CONC-2, the client drops a row from its cache on another path but keeps the `X_LOCK` marker, the same root cause as F1.

A third item, CONC-3 (P3, source only), says that rows already packed into a flush batch are not restored when a later row fails to pack. The cause predates this PR and needs an out-of-memory or transform error. See the [concurrency report](reviewers/concurrency.md).

## Checks run

| Check | Result |
|---|---|
| Head and base `debug_gcc` builds | Pass (`11.5.0.3828-361b4c1`, `11.5.0.3780-d0f62c4`) |
| Testcase `cbrd_27892` on the head build | 42 of 42 checks OK |
| Testcase on the base build | NOK, as expected: the DML fails with `No such file or directory`, and the test stops there |
| CI at this head | All suites pass, including `test_shell` with this testcase |
| `AFTER UPDATE` trigger with repeated partition moves, in RC, RR and SERIALIZABLE | Same correct rows and trigger log in all three ([output](evidence/probe-iso2-cs.out)) |
| `DEFERRED` and `AFTER` trigger matrix, CFILE and INT, 14 scenarios on head | All pass ([results](evidence/matrix-head.txt)) |
| Two sessions: one moves a row to `id = 20`, the other inserts `id = 20` | No deadlock; the second gets a unique violation, and the first keeps its later updates |
| Table holding CFILE and BLOB, `ON DUPLICATE KEY UPDATE`, partition move, then `DROP PARTITION` (interaction with merged #9502) | Values survive ([first run](evidence/probe-mix-cs.out), [second run](evidence/probe-mix2-cs.out)) |
| `kill -9` of the server with an uncommitted LOB `UPDATE` and partition move, then restart | Committed values are readable for both tables |
| Static check, base to head | 0 new cppcheck, 0 new clang-tidy, 0 new clones; 6 functions grew in complexity ([report](evidence/static-check.md)) |
| Testcase rules check, `bash -n`, `git diff --check` | Pass; 12 warnings about commit subjects |

The first mixed run contains errors from the probe itself: `DROP PARTITION` is refused while a trigger is active, and one table definition was invalid. The second run repeats the partition drop without the triggers.

## Testcase PR #5397

The testcase has 20 cases and 42 checks. The testcase as a whole fails on the base and passes on the head, and it removes its temporary SQL files. Case 20 covers F1. The base run stops before case 20, so this review did not show case 20 failing on its own; the PR body reports that it fails at `e66725b76f`, before the fix. Its description says that a release server does not show F1.

Two non-blocking notes:

- The PR title is still the bot default. `shell/AGENTS.md` asks for a descriptive title.
- The PR body has no `<!-- squash-message -->` block.

## Limits

- CF-2 was checked by source only. A failing flush needs fault injection.
- R1 (P3, source only): a BFILE handle created before a savepoint can be lost if it is stored in a table created after that savepoint and the savepoint is then rolled back. No committed row is affected. The same already happens on the server path. See the [recovery report](reviewers/recovery.md).
- HA, protocol and PROMOTE code was not re-reviewed, because the PR's lines there did not change.
- Release builds were not tested locally.
- The reviewer reports are kept as returned. Both were written before the base control ran, so their "base not run" and "SERIALIZABLE not executed" notes are superseded by this report.

## Dropped candidates

The reviewers rejected 12 hypotheses with source evidence (5 concurrency, 7 recovery); each is listed in its report. None was dropped only for lack of time.

## Budget

Bounded mode, no hard cap. Two reviewers ran: concurrency (opus, 69 tool calls, about 146,000 tokens; slightly over its 60-call target) and recovery (sonnet, 55 tool calls, about 290,000 tokens). Coordinator usage was not measured.

Coverage by path: [coverage.md](coverage.md). Identity and setup: [manifest.md](manifest.md).
