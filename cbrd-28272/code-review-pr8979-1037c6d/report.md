# CUBRID/cubrid#8979 delta review (CBRD-28272)

Goal: re-review the change pushed after vimkim's APPROVE at `23775ba7`, on the author's re-request. Most consequential result: the new commit `80e40fa4` correctly closes the prior review's residual risk R1 for the two NEXT VALUE / cache write-back readers. It refuses a serial row read when an older-representation lookup unfixed the row's pages. No defect was confirmed.

## Snapshot

| Item | Value |
|---|---|
| PR | https://github.com/CUBRID/cubrid/pull/8979 |
| Base | `8ce528865c0ce39548089baeba220cf0f9457eb1` (develop) |
| Head | `1037c6d97add276d38af6fbb2028ee9eb48bc27d` |
| Merge base | `8ce528865c0ce39548089baeba220cf0f9457eb1` |
| Previously reviewed head | `23775ba7320f14ed19ed392706bca917ae04e34b` (APPROVED); [prior report](../code-review-pr8979-23775ba/report.md) |
| Delta | Author commit `80e40fa49671` (`src/query/serial.c` +39/-11) plus develop merges |
| Comparison | `git diff 8ce528865c0ce39548089baeba220cf0f9457eb1 1037c6d97add276d38af6fbb2028ee9eb48bc27d`; delta judged by interdiff against the reviewed patch |
| Date | 2026-12-14 |

## Verdict

- **Verdict:** `no-confirmed-findings`.
- **Follow-up review required:** no. D1 below is an optional P3 hardening item. It is not introduced by this delta, and its reachability depends on the same precondition that the prior review accepted for R1.

## What changed since the approved head

- `serial_read_latched_row` ([serial.c:3142-3170](https://github.com/CUBRID/cubrid/blob/1037c6d97add276d38af6fbb2028ee9eb48bc27d/src/query/serial.c#L3142-L3170)) does three things:
  - It clears `page_was_unfixed` on the home and forward page watchers.
  - It calls `heap_attrinfo_read_dbvalues`.
  - If the read succeeded but either flag is now set, it sets `ER_QPROC_CANNOT_FETCH_SERIAL` and returns it.
- Callers:
  - `serial_store_cur_val_of_serial` (line 1177) serves both the block reservation and the cache write-back.
  - `xserial_get_next_value_internal` (line 1439).
- The `if (attr_info_p != NULL)` guards around `heap_attrinfo_end` were removed. `attr_info_p` is assigned before every `goto`, which resolves the prior review's O2.
- The PR's `heap_file.c` hunks are textually identical to the reviewed version; only line offsets moved. The develop merges did not touch `serial.c`.

## Safety facts

| # | Fact | Location (head) | Evidence |
|---|---|---|---|
| F1 | Every path that can unfix a watched serial page during the read sets that watcher's flag. The paths are `pgbuf_ordered_fix` on the lower-rank path and `pgbuf_ordered_callback`. The classrepr cache-miss `pgbuf_fix` is conditional and holds no watcher. | `page_buffer.c:13830`, `page_buffer.c:14378`, `heap_file.c:2542` | Level 3; coordinator confirmed both flag-setting sites with `git grep -n 'page_was_unfixed = true'` |
| F2 | No false refusal on the normal path. A latest-repid row takes the `heap_attrinfo_recache` shortcut, which fixes no page. | `heap_file.c:13705-13708`, `heap_file.c:12300-12319` | Level 3 |
| F3 | Clearing the flags first loses no signal. `heap_get_last_version` has already revalidated under both latches, and no reader of the flags runs between that call and the helper. | `serial.c:1161-1177`, `serial.c:1423-1439`, `heap_file.c:8413-8431` | Level 3 |
| F4 | The refusal and a failed re-fix keep page fixes balanced. Both leave through the existing `exit_on_error` → `heap_attrinfo_end` → `heap_clean_get_context` path, which is NULL-safe. | `serial.c:1268-1277`, `serial.c:1662-1671`, `heap_file.c:35018-35030` | Level 3 |
| F5 | Callers already handle `ER_QPROC_CANNOT_FETCH_SERIAL` without corrupting the serial cache: the INIT entry is dropped, `last_cached_val` is not advanced, and the flush is best effort. | `serial.c:603-621`, `serial.c:735-739`, `serial.c:993-998`, `serial.c:1362-1368` | Level 2–3 |
| F6 | No log, sysop, or replication record precedes the refusal, so recovery and HA see nothing. | `serial.c:1752-1787` is not reached | Level 3 |
| F7 | The develop merge changed none of the functions this PR depends on, except the CBRD-26939 CDC capture in `heap_update_home` and `heap_update_relocation`. That capture runs after the PR's re-read and is off for system classes. | function-body md5 comparison; `heap_file.c:31211-31219` | Level 3 |
| F8 | No semantic conflict with CBRD-28706 (`b4531167`) or CBRD-28614 (`079b934f`). `_db_serial` is MVCC-disabled, and system classes stay inline. | develop diff | Level 2–3 |

No execution was possible because local builds were not allowed for this review. The refusal branch is unproven at runtime. It only adds an early error exit in front of existing cleanup, so this is not material.

## Confirmed findings

None.

## Non-blocking notes (P3, unverified)

- **D1. The ALTER-path reader has the same window that 80e40fa4 closed for the NEXT VALUE readers.**
  - Where: `serial_row_write_keep_value` reads the latched row into `write->old_info` ([serial.c:2598](https://github.com/CUBRID/cubrid/blob/1037c6d97add276d38af6fbb2028ee9eb48bc27d/src/query/serial.c#L2598)).
  - Window: for a row still at an older repid with a cold classrepr cache, that read could unfix the row's pages while a concurrent NEXT VALUE advances `cur_val`. ALTER SERIAL would then write back a stale value.
  - Existing checks: the relocation call site re-checks only on its header-fix branch (`heap_file.c:31165-31175`), and the REC_HOME call site in `heap_update_logical` (`heap_file.c:32687`) has no check.
  - Reachability: it needs an older-repid `_db_serial` row, a cache miss, a failed conditional fix, and a concurrent NEXT VALUE and ALTER on the same serial. This is the same precondition as prior R1.
  - Optional fix: clear the watcher flags and test them around both `keep_value` call sites. The cheapest decisive check is whether upgrade or migration can leave a `_db_serial` row at an older repid at all.
- **D2. Pre-existing, informational.** `heap_attrinfo_read_dbvalues` decodes before the new check, so after an unfix it parses a stale peek. The new check discards the value. This is unchanged from the base.
- **D3. Coverage.** No test reaches the refusal branch. Reaching it would need fault injection.

## Coverage

See [coverage](coverage.md). The reviewer covered the author commit, the interdiff, the direct callers and callees, and the develop-merge dependency check, all at source level. The TC (`cubrid-testcases-private-ex#5487`, already APPROVED by vimkim at its current head `6e3b297e`) and CI were out of scope.

## Budget

- Bounded mode with no hard cap. One reviewer (Claude Opus, combined systems, concurrency, storage, and recovery role).
- The reviewer used about 40 tool calls and roughly 6.5 minutes.
- Coordinator: spot-checks of the helper, its callers, and the flag-setting sites.
- Usage was not measured per agent.
