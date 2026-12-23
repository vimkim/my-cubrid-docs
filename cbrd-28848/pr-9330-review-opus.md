# Code review of CUBRID/cubrid PR #9330 (CBRD-28848) by Claude Opus 5.6

Model: Claude Opus 5.6 (high effort, Claude Code v2.1.357)

This model coordinated the review, replayed the findings and wrote this report. It used five reviewer agents, four on Opus 5.6 and one (recovery) on Sonnet 5.6, all at `xhigh` effort. Review date: 2026-12-23 (Asia/Seoul).

PR: [CUBRID/cubrid#9330](https://github.com/CUBRID/cubrid/pull/9330). Companions: [coverage](pr-9330-review-opus-coverage.md), [handoff](pr-9330-review-opus-handoff.md).

**Goal:** find defects in the new runtime memory allocator, the server-wide memory limit and the work-memory bounds, at one fixed snapshot.

**Most consequential result:** the memory limit can crash the server it is meant to protect. When the limit refuses the buffer that unpacks a query plan, the server dereferences NULL. One ordinary SELECT is enough (HQ-1).

| Item | Value |
|---|---|
| Base (also merge base) | `a20ed83b8e2cc0c656cc2a355afce88351aea34d` |
| Head | `d47f115a0532ed78a75f7c3da1775c569343b7fb` |
| Patch SHA-256 | `0029077ca5091afd1f01e298f3530b2e16610c75279891d13a6d702ec89fc8ca` |
| Size | 93 files, +11439 / -3045 |
| Remote PR when rechecked before publication | base and head unchanged, open |

## Verdict

- **Verdict: `changes-required`.**
- **Confirmed: 9** (P1: 2, P2: 3, P3: 4). One P1 (K-1) was first reported by another reviewer; I only replayed it.
- **Coverage: complete for the planned paths, with the gaps listed in [the coverage table](pr-9330-review-opus-coverage.md).**
- **Follow-up review required: yes.** HQ-1, K-1, HQ-2, F3 and F4 need a fix or a recorded decision before merge, and the fixes need a delta review. The other checks in [the handoff](pr-9330-review-opus-handoff.md) are optional evidence.

| ID | Priority | Finding | Attribution | Coordinator replay |
|---|---|---|---|---|
| HQ-1 | P1 | A refused plan-unpack buffer crashes the server | old unchecked code, made reachable by the PR | yes, debug and release |
| K-1 | P1 | A refused JSON text copy crashes the server (already on the PR) | old unchecked code, made reachable by the PR | yes: cast on release, `json_merge_patch` on debug and release |
| F3 | P2 | Throughput collapses near the limit because sleeping sessions hold the memory | new | yes, release |
| HQ-2 | P2 | `ACCESS_MODE=SO` broker sessions are not limited | new | yes, real standby server |
| F4 | P2 | One scan kills several idle sessions when one is enough (partly raised on the PR) | new | yes, release |
| ST-1 | P3 | A shrunk hash join rereads its probe partitions many times | new | yes, release |
| F2 | P3 | Session marks are cleared and logged again at each crossing of the limit | new | yes, release |
| F1 | P3 | A queued kill still fires after memory falls below the limit | new | yes, probe only |
| S1 | P3 | Reading a memory parameter re-applies it on the server | new | log effect yes, lost update no |

## Confirmed findings

"Release" means a `release_gcc` build of the pinned head. "Replayed" means the coordinator reran the case independently of the reviewer who found it. Raw logs are not published; the statements and measured results are given here.

Evidence levels used below: 2 is reading the source, 3 is a source argument traced through callers, 4 is a probe that runs the real source outside a server, 5 is a run on a real server.

### HQ-1 (P1): a refused plan-unpack buffer crashes the server

**Location:** [`src/query/stream_to_xasl.c:246-250`](https://github.com/CUBRID/cubrid/blob/d47f115a0532ed78a75f7c3da1775c569343b7fb/src/query/stream_to_xasl.c#L246-L250), `stx_map_stream_to_xasl`

```c
stx_init_xasl_unpack_info (thread_p, xasl_stream, xasl_stream_size);   /* result ignored */
unpack_info_p = get_xasl_unpack_info_ptr (thread_p);
unpack_info_p->use_xasl_clone = use_xasl_clone;                        /* SIGSEGV */
```

- **Broken rule:** a refused statement must end with error -3 and leave other sessions alone.
- **Cause:** `stx_init_xasl_unpack_info` (`src/xasl/xasl_stream.cpp:86`) returns `ER_FAILED` and leaves a NULL pointer when `db_private_alloc` fails. `rtmem_must_refuse` (`src/base/runtime_memory.c:2027`) now makes that failure a normal answer for a session over the limit.
- **Conditions:**
  - `runtime_memory_limit` is on, which is the default (80% of available memory).
  - The unpack buffer is over about 1 MB. It is 3 times the plan size, so the plan is over about 350 KB.
  - The plan is unpacked outside a plan-cache arena: a one-shot statement (a literal of 256 characters or more), or `max_plan_cache_clones=0`.
  - The session is over the limit or already chosen for abort.
- **Consequence:** the server process dies and every session loses its transaction. Any user who can run a SELECT can cause it.

| Route | Limit | Expected | Actual |
|---|---|---|---|
| 24 literals of 1 MB in one SELECT, default settings | 64M | -3 | SIGSEGV at line 249, debug and release |
| Same statement | 0 | rows | rows, same server pid |
| `IN` list of 45,000 integers, parallel scan, `max_plan_cache_clones=0` | 64M | -3 or rows | SIGSEGV on release through `xcache_get_clone` |
| Same `IN` list | 0 | rows | 45000 / 9000000 on head release and on base release |
| Session holding 65 MB of variables, then a 2 MB one-shot SELECT (reviewer run, not replayed) | 64M | -3 | SIGSEGV |

- **Reproduction** (`runtime_memory_limit=64M` in `cubrid.conf`, one session, no other setting):

```sql
create table t (a int primary key, b varchar(20));
insert into t select rownum, 'ab' from db_class limit 10;
-- 24 items; each '<1 MB>' is a different random alphanumeric string of 1,000,000 characters
select count(*), max (position (b in '<1 MB>')), max (position (b in '<1 MB>')) /* ... */ from t where a <= 3;
```

- **Stack:** `stx_map_stream_to_xasl` ← `qmgr_process_query` ← `xqmgr_prepare_and_execute_query` ← `sqmgr_prepare_and_execute_query`
- **`IN` list route:** table `t (a int, b varchar(300))` with 45,000 rows, `max_plan_cache_clones=0`, then `select /*+ parallel(4) */ count(*), sum(char_length(b)) from t where a in (1, 2, ..., 45000)`
- **Limits of the claim:** every crash used the 64M minimum. At a production-size limit the session must already be near the limit, or the plan must be very large. The debug build answered the `IN` list with a clean -3 in one run, so that route depends on timing. The reviewer's 60 runs under pressure from other sessions did not crash.
- **Fix direction:** check the result and return the error before using the pointer. `stx_map_stream_to_filter_pred` (`:356`) and `stx_map_stream_to_func_pred` (`:423`) have the same pattern; I did not reproduce a crash there. The error exits must also accept a NULL unpack info.

### K-1 (P1): a refused JSON text copy crashes the server (already reported)

soheejung-cs reported this on the PR on 2026-12-23. I found it there, not independently. It is still open at the pinned head.

- **Location:** [`src/object/object_domain_convert.cpp:3695-3696`](https://github.com/CUBRID/cubrid/blob/d47f115a0532ed78a75f7c3da1775c569343b7fb/src/object/object_domain_convert.cpp#L3695-L3696), `tp_value_convert_json_to_varchar`. It passes the result of `db_json_get_raw_json_body_from_document` to `strlen` without a check. `tp_value_convert_json_to_char` (`:4483`) has the same code.
- **Replay, 64M limit:** a 6 MB JSON value cast to VARCHAR after `SET @v` with 18 MB crashes the release build in `strlen`. With the limit at 0 on head, and on base, it returns 6000008.
- **Additional route:** `select char_length (json_merge_patch (j, j)) from tj` crashes at the same place on debug and release, with 14 MB in `@v` and two rows of 6 MB JSON objects. The PR comment does not list this statement.
- **Settings:** `runtime_memory_limit=64M`, `string_max_size_bytes=33554432`
- **Not reproduced:** the CHAR variant. My attempt had a SQL syntax error.
- **Fix direction:** return `DOMAIN_ERROR` when the copy is NULL, in both functions.

### F3 (P2): throughput collapses near the limit

- **Location:** [`src/base/runtime_memory.c:1987-1999`](https://github.com/CUBRID/cubrid/blob/d47f115a0532ed78a75f7c3da1775c569343b7fb/src/base/runtime_memory.c#L1987-L1999) (sleep rate), [`src/base/work_memory.c:631`](https://github.com/CUBRID/cubrid/blob/d47f115a0532ed78a75f7c3da1775c569343b7fb/src/base/work_memory.c#L631) (`workmem_pay_growth_debt`)
- **Broken rule:** above 90% of the limit, statements should slow down enough for memory to be returned.
- **Cause:** the debt counts every byte acquired, not net growth. A statement that takes and releases small work areas pays for the same bytes again each time. Sleepers keep their memory, so the total stays above 90% and every session keeps sleeping.
- **Conditions:** total above 90% of the limit, several sessions, and statements that acquire work areas repeatedly. Example: `GROUP_CONCAT (... ORDER BY ...)` with one sort per group.

| Release build, reviewer's mix | Limit | Time | Statements finished | Time slept |
|---|---|---|---|---|
| Head, 6 sessions, 3 runs | 64M | 40 s | 37 / 45 / 26 | 295 / 315 / 307 s |
| Head, 6 sessions | 0 | 40 s | 2,133 | - |
| Base, 6 sessions | none | 40 s | 2,160 | - |
| Head, 3 sessions | 64M | 30 s | 540 | no collapse |
| Head, 24 sessions | 256M | 30 s | 63, against 903 with no limit | 655 s |

- **Reproduction:** every session repeats the nine statements below until the time is up; only the limit and session count change. The runs that collapsed at 64M also had 5 or 6 errors each.

<details><summary>Schema and statements</summary>

```sql
create table big (id int, g int, k varchar(40), v varchar(200));
insert into big select rownum, mod(rownum, 1000), 'key'||mod(rownum,5000), rpad('v'||rownum, 150, 'x')
  from (select 1 from db_class a, db_class b, db_class c limit 200000) q;
create table dim (g int primary key, name varchar(100));
insert into dim select rownum-1, rpad('name'||rownum, 60, 'n') from big limit 1000;
create index i_big_g on big(g);
update statistics on all classes with fullscan;

select /*+ parallel(6) */ count(*), max(v), min(k), group_concat(distinct k) from big where g < 20;
select /*+ parallel(6) */ g, count(*), max(v), group_concat(k order by k) from big group by g order by 3 limit 5;
select /*+ parallel(6) */ (select max(v) from big where g=5), (select max(name) from dim), (select group_concat(k) from big where id < 50) from dim where g < 3;
select /*+ use_hash parallel(6) */ count(*), max(b.v), max(d.name) from big b, big d2, dim d where b.id = d2.id and b.g = d.g;
select /*+ parallel(6) */ v, k from big order by v desc, k limit 200, 3;
select /*+ parallel(6) */ a.g, (select max(name) from dim d where d.g = a.g) nm from big a where a.id < 20000 order by nm, a.g limit 3;
select /*+ parallel(6) */ median(id), stddev(id), percentile_cont(0.3) within group (order by id) from big;
select /*+ use_nl(b) */ count(*), max(b.v) from dim d, big b where d.g = b.g and d.g < 100;
select k, sum(id) over (partition by g order by id), rank() over (order by v) r from big where g < 30 order by r limit 4;
```

</details>

- **Stacks in a collapsed run:** all six leaders slept in `workmem_pay_growth_debt` ← `workmem_area_acquire` ← `sort_listfile` ← `qdata_finalize_aggregate_list`. The sleeping sessions held 55.5 MB of the 65.7 MB total.
- **Consequence:** throughput falls by a factor of about 14 to 80 with almost no CPU use. The PR says queries can slow down above 90%, but not by this much.
- **Fix direction:** charge only growth above the session's earlier peak, or subtract released bytes. Do not make a session sleep when it holds a large share itself.
- **Not tested:** limits of 4 GB or more.

### HQ-2 (P2): slave-only broker sessions are not limited

- **Location:** [`src/session/session.c`](https://github.com/CUBRID/cubrid/blob/d47f115a0532ed78a75f7c3da1775c569343b7fb/src/session/session.c#L686-L701), `session_is_tran_eligible_for_rtmem_limit`, through `BOOT_NORMAL_CLIENT_TYPE` ([`src/transaction/boot.h:34`](https://github.com/CUBRID/cubrid/blob/d47f115a0532ed78a75f7c3da1775c569343b7fb/src/transaction/boot.h#L34))
- **Cause:** the macro omits `DB_CLIENT_TYPE_SLAVE_ONLY_BROKER` (6) and `DB_CLIENT_TYPE_SO_BROKER_REPLICA_ONLY` (13). `src/broker/cas_execute.c:541-545` gives exactly these types to `ACCESS_MODE=SO` brokers.
- **Replay:** a real server in HA replica mode (state `standby`), 64M limit, the same statement (30 strings of 3.9 MB per row, two rows), 3 runs per type. No debugger.

| Client type | Expected | Actual |
|---|---|---|
| 4, read-write broker | -3 | -3 in run 1; later runs got -224 because the connection had closed |
| 5, read-only broker | -3 | -3 in 3 of 3 |
| 6, slave-only broker | -3 | success in 3 of 3 |
| 13, slave-only broker, replica only | -3 | success in 3 of 3 |

- **How it was run:** `ha_mode=replica`, `string_max_size_bytes=33554432`. A small test client registered each type through `db_restart_ex` and ran the same `select` over `repeat (b, 3900000)` strings. A real broker process was not run.
- **Consequence:** on a standby that serves SO reads, the hard limit does not stop user queries, so the server can still run out of memory.
- **Source only, not run:** such sessions still count as covering the excess (`runtime_memory.c`, "ineligible top holders ... shield smaller normal sessions"), so they can also keep smaller sessions from being chosen.
- **Fix direction:** add both types to the eligibility test, or document the exemption. The PR body does not mention one.

### F4 (P2): one scan kills several idle sessions when one is enough

- **Location:** [`src/base/runtime_memory.c:1784-1796`](https://github.com/CUBRID/cubrid/blob/d47f115a0532ed78a75f7c3da1775c569343b7fb/src/base/runtime_memory.c#L1784-L1796). Idle bytes of a connected session count as 1/8 when the scan adds up what its choices will free. The same choice is later used for kills, which free all of it.
- **Replay, release, 64M limit:** five connected sessions fill session variables and then stay idle. Four held 17 MB each and the fifth 7 MB, because the limit stopped its remaining SETs. The total was 75.1 MB, 8 MB over the limit, so killing one 17 MB session was enough. The server killed all four. The reviewer's separate run killed three.
- **Reproduction:** in each of five `csql` sessions, run `set @v0 = repeat ('a', 1000000);` through `@v16`, then wait 38 seconds. Sessions 1 to 4 were logged as `killing session` with `untunable=17000017` each at `total=75065611, limit=67108864`; session 5 survived.
- **Consequence:** clients are disconnected and lose uncommitted work without need.
- **Earlier discussion:** shparkcubrid raised the same cause as a non-blocking suggestion. The author then made detached sessions go first and count in full, and kept the old order for connected sessions. This finding is about that remaining case.
- **Fix direction:** when a mark becomes a kill, count the full size of each session and stop when the excess is covered.

### ST-1 (P3): a shrunk hash join rereads its probe partitions

- **Location:** [`src/query/query_hash_join.c:10569-10584`](https://github.com/CUBRID/cubrid/blob/d47f115a0532ed78a75f7c3da1775c569343b7fb/src/query/query_hash_join.c#L10569-L10584) and `:10621-10664` decide how to split with `bs->mem_limit`. Building the chunks uses `hjoin_cur_limit (bs)` (`:10307`), which can be far smaller.
- **Cause:** after the work-memory grant shrinks, a partition is judged small enough to skip splitting, but is then built in many small chunks. Each chunk reads the whole probe partition again. The reviewer saw a split budget of 1 MiB and a chunk budget of 32 KiB in gdb.

| Release, one session, `PARALLEL (8)`, 5 runs | Probe rows read in the second phase | Statement time |
|---|---|---|
| Head, target 0 | 362,048 | 107-138 ms |
| Head, target 16M | 9,136,532 | 131-162 ms |
| Base | 362,048 | 97-143 ms |

- **Reproduction:** `data_buffer_size=1G`, `max_hash_list_scan_size=8M`, then `set system parameters 'runtime_memory_target=16M'`. Results were identical in every setting.

```sql
create table pb (id int, k int, pad varchar(200));   -- 480,000 rows, k = mod (rownum, 120000) + 1, 120-byte pad
create table bb2 (id int, k int, pad varchar(200));  -- 120,000 rows, k = rownum, 120-byte pad
select /*+ RECOMPILE USE_HASH ORDERED PARALLEL(8) */ count(*),
       sum(cast(length(a.pad)+length(b.pad) as bigint)), max(a.pad), max(b.pad)
  from pb a, bb2 b where a.k = b.k;
```

- **Trigger:** one session is enough. By the reviewer's source reading, the join's own spill memory is not reported to its work area, so it counts as other memory and cuts the join's own grant.
- **Related PR comments:** youngjinj reported that finished hash join builds keep grants they no longer use, so other builds spill to disk. That is a different defect in the same accounting; ST-1 is about how a join behaves after its grant has shrunk.
- **Consequence:** about 25 times more rows read. Time rose only about 1.2 times here, probably because the pages were cached. The cost with pages on disk was not measured. By source, rescans also grow with `max_hash_list_scan_size`; values above 8M were not tested. Either case could justify a higher priority.
- **Fix direction:** use the same current limit for the split decision and the chunk size. Measure first: in the reviewer's debug build, planning for the small limit from the start was slower still (406-432 ms against 244-282 ms).

### F2 (P3): marks are cleared and logged again at each crossing

- **Location:** `rtmem_recheck_cancel_aborts_if_below_limit` and the mark log line in [`src/base/runtime_memory.c`](https://github.com/CUBRID/cubrid/blob/d47f115a0532ed78a75f7c3da1775c569343b7fb/src/base/runtime_memory.c)
- **Cause:** a mark is dropped as soon as the total falls below the limit and set again at the next crossing. Every new mark writes one log line without a rate limit.
- **Replay:** 403 marking lines in 30 s with 14 sessions at a constant 64M on release. The reviewer saw 6,884 lines in 44 s, and 11,429 mark or abort lines in one second while limits were changing.
- **Reproduction:** the F3 statements with 14 sessions for 30 seconds
- **Consequence:** the server error log grows quickly under pressure.
- **Fix direction:** clear marks only below a lower threshold, and limit the log rate.

### F1 (P3): a queued kill still fires after memory falls below the limit

- **Location:** `rtmem_drain_pending_kills`, [`src/base/runtime_memory.c:1206`](https://github.com/CUBRID/cubrid/blob/d47f115a0532ed78a75f7c3da1775c569343b7fb/src/base/runtime_memory.c#L1206). It drops queued kills only when the limit is 0.
- **Replay:** the reviewer's probe on the unmodified source file. After the statement ended, usage was 0 of 64 MB and no abort was pending, yet the queue still returned one kill.
- **Probe:** it links the unmodified `runtime_memory.c`, holds 80 MB under a 64 MB limit until a kill is queued (29.4 s), frees everything, runs the periodic check and then drains the queue.
- **Consequence:** a session can be killed after the need has passed. The window is at most about one second and was not seen on a running server.
- **Fix direction:** check the total again before acting on a queued kill.

### S1 (P3): reading a memory parameter re-applies it on the server

- **Location:** [`src/base/system_parameter.c:13395-13402`](https://github.com/CUBRID/cubrid/blob/d47f115a0532ed78a75f7c3da1775c569343b7fb/src/base/system_parameter.c#L13395-L13402), in `sysprm_set_sysprm_value_from_parameter`. It only copies a value for a reply, but calls `workmem_refresh_config`.
- **Effect A, replayed:** with the limit at 100T, each `;get runtime_memory_limit` by user `public` added one WARNING to the server log (3, 4, 5, 6, 7). A plain connection added none.
- **Effect B, reviewer only:** `workmem_refresh_config` takes no lock. With a reader paused in gdb, `SET SYSTEM PARAMETERS 'runtime_memory_limit=64M'` finished, and then the reader restored the old limit. The parameter showed 64M while 100T was in effect. Without gdb this happened in 0 of 110 rounds.
- **Same cause:** two concurrent SET statements can leave the older limit in effect (shown only with a gdb pause).
- **Reproduction of effect A:** set `runtime_memory_limit=100T`, then run `;get runtime_memory_limit` in `csql -u public` and count the warnings in the server error log.
- **Fix direction:** remove the call from the read path and serialize the refresh.

## What held up

| Fact | Evidence | Level |
|---|---|---|
| Shard hand-off between threads is exclusive, and a query context is destroyed only after its last user | Two reviewers independently: source argument, ASan runs clean, and TSan runs that report only a flag-bit race with no visible effect | 4 |
| Completed statements return correct rows under a 64M limit | 3,583 statements compared by the concurrency reviewer, 1,629 by ha-query, and 1,009 in my own test: 0 wrong | 5 |
| Rows are the same with and without work-memory shrinking | Storage: 62 queries in 8 settings, 12 in 4, 29 in 4 and 7 in 5; 2,019 stress runs under changing settings. The only differences were the last digits of `avg` or `stddev` on DOUBLE, which depend on addition order. | 5 |
| A refusal ends in -3 | Every refusal kept a sticky mark and ended in -3, except HQ-1 and K-1, and where a PL `WHEN OTHERS` handler catches it | 5 |
| Recovery logging is unchanged | No log manager or replication file changes; crash, kill and `checkdb` probes were clean | 3-5 |
| copylogdb, applylogdb, admin tools and loaddb are exempt | Client type test in source | 3 |

- The recovery reviewer reported 192 injected query runs with no wrong success. In 148 of them the query returned an error, so only 44 compare a successful result.

## Checks run

| Check | Result |
|---|---|
| Debug build of the head | passed |
| Release build of the head | failed with `-Werror=return-local-addr` in `object_domain.c` on GCC 11.5. **Base fails the same way**, so this is not a PR defect. Built with that one warning not treated as an error. |
| Base builds, debug and release | passed |
| `ctest` | 100 of 101 passed. `test_oos_vacuum_server` fails the same way on base. |
| `cubrid-static-check` | 1 cppcheck, 3 clang-tidy, 3 clone reports, 40 complexity rows. No real defect. |
| 15 statements on 6 MB values at 4 pressure levels, debug and release | 34 of 57 runs refused on each build; the only crash was K-1 |

Not run: CTP SQL, medium or shell suites, CI, Windows build, and a TC review.

## Unverified risks

| ID | Risk | Next check |
|---|---|---|
| U-1 (low) | A refusal between the DML check and the final check would report an error while the row changes stay in the transaction. No allocation over 1 MB was found there. | Break after `query_executor.c:25435`, set `MUST_FAIL`, read the table |
| U-2 (low) | The two sibling functions of HQ-1 may crash too | Force a refusal on a filter or function predicate unpack |
| U-3 (low) | `select length (@b), length (@c)` with a 28 MB variable used about 180 MB | Compare with base |
| U-4 (low) | `xcache_get_clone` does not restore the heap id when the caller's heap is 0. No such caller was found. | Assert in debug and run the SQL suite |
| U-5 (low) | `btsort_listfile_execute` (`btree_sort.c:2304`) has no `rtmem_worker_guard`, so memory of parallel index-build workers may not be charged to the query | Print the account in a worker during a parallel index build |
| U-6 (low) | After the sort falls back to 4 pages, the larger grant may stay recorded | Print `g_wm_grant` after a forced fallback |
| U-7 (low) | Small hash joins and hash GROUP BY make one or two `mmap`/`munmap` pairs per request. Base was not measured. | Count `mmap` and `munmap` for 500 short hash joins on base and head, then run a release throughput test |

## Dropped candidates

| Source | Candidate | Reason |
|---|---|---|
| Coordinator | Two last users of a plan-cache entry erase each other's entry | Disproved: the flag includes the transaction index (`xasl_cache.c:64`) |
| Coordinator | A deadlock victim's error replaced by -3 skips rollback | Disproved: `need_to_abort_tran` handles it |
| Static check | Division by zero at `runtime_memory.c:547` | Disproved: callers pass a size of at least 32 |
| Systems | Benign flag race, ignored `munmap` failure after about 65,000 mappings, stale comments | Real but without practical effect; not counted |
| Storage | Last digit of `avg (double)` differs in parallel | Order of floating-point addition, not a defect |
| HA/query | `csql` crash with a 150,000-item `IN` list | Client stack overflow in parser code the PR does not change |

**Already open on the PR, not counted here:** youngjinj reported that finished hash join builds keep unused grants under both work-memory policies. shparkcubrid reported that concurrent queries are aborted together, that a sleep can hold `lane->owner_mu` in the parallel hash join, and that an automatic limit can fall to about 51 MB. The concurrency reviewer noted the lane lock from source too.

## Review effort

- **Agents:** five reviewers, 27 to 64 minutes each, about 610,000 output tokens in total. No hard budget was enforced. Coordinator usage was not measured.
- **Model diversity:** the question whether memory can be used after free or owned twice was checked by two Opus agents. The question whether a refused statement can return a wrong result was checked by one Sonnet and one Opus agent.
