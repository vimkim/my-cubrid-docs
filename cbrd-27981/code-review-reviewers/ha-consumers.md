<!-- Saved verbatim by the coordinator from the in-process subagent's final text (model: sonnet, effort xhigh). -->
# Report: reviewer-ha-consumers (HA + consumers/compatibility), CUBRID PR #8954 (CBRD-27981)

## 1. Pinned identity check

Commands run in `/home/vimkim/gh/cb/CBRD-27981-pr-8954`, read-only:

```
$ git rev-parse HEAD
2096884a17d572f13416b03a29e95679e0172c0d          (== pinned head)
$ git merge-base HEAD 64f49d205457b91858c125c99513f1e372ef15ef
64f49d205457b91858c125c99513f1e372ef15ef          (== merge base)
$ git status --short            -> empty (clean)
$ gh-pr-info
{"baseRefName":"develop","headRefName":"CBRD-27981","headRefOid":"2096884a17d5...","number":8954,"state":"OPEN",...}
$ git diff <base> <head> --stat
 src/storage/oos_file.cpp                   | 212 +++++-----
 src/storage/oos_file.hpp                   |  16 ++-
 unit_tests/oos/test_oos_identity_stamp.cpp | 192 +++++++++
 3 files changed, 314 insertions(+), 106 deletions(-)
```

I did not build, run a server or database, push, or post. The highest evidence level I reached by my own work is 3 (source path argument and git ancestry). Where I cite execution (level 4), it is the PR author's or the coordinator's, not mine.

## 2. Inspected paths

- PR source: `src/storage/oos_file.cpp` and `.hpp`, covering the read path, the write path (`oos_insert`, `oos_insert_many`, `oos_insert_across_pages`, `oos_insert_record_in_fixed_page`, `oos_insert_single_page_batch`), the reclaimer (`oos_fix_expected_chunk`, `oos_collect_chain_prefix`) and the recovery callbacks.
- Production callers of `oos_read` / `oos_read_many`:
  - `src/storage/heap_oos.cpp`, `src/storage/heap_oos_value_ref.cpp`, `src/storage/heap_file.c`.
  - `src/storage/catalog_class.c`, `src/storage/compactdb_sr.c`.
  - `src/transaction/locator_sr.c`, `log_manager.c` (CDC and HA delay daemon), `flashback.c`, `log_applier.c`, `log_applier.h`.
  - `src/query/scan_manager.c`, `serial.c`, `parallel/px_scan/*`, `partition.c`, `dblink_global_tran_catalog.c`.
  - `src/optimizer/histogram/histogram_sampler_sr.cpp`, `src/sp/sp_code.cpp`.
- Error plumbing: `src/base/error_manager.c`, `system_parameter.c`, `msg/en_US.utf8/cubrid.msg`.
- History: `git log -S`, `git merge-base --is-ancestor` against all release branches.
- Investigation doc: `/home/vimkim/gh/my-cubrid-docs/cbrd-27981/reader-overlap-analysis.md`.
- Tests read for coverage: `test_oos_no_logging.cpp`, `test_oos_boundaries.cpp`, `test_oos.cpp`, `test_oos_server.cpp`.

## 3. Bottom line

- **Compatibility:** no P0, P1 or P2 defect found.
- **On-disk and log format:** unchanged.
- **Production callers:** there are exactly three call sites. None special-cases `ER_HEAP_OOS_CORRUPTED_RECORD`, and none consumes a partially filled buffer after an error.
- **Shared challenge:** I found no way for a live chain written by any in-tree writer to be falsely rejected.
- **One harmful consumer behavior:** the CDC producer loops forever on this error with no backoff. It exists at base for a reclaimed head. The PR widens it to the partial-reclaim state, and it turns a silently wrong value into a stall.
  - Proposed P3, informational. It does not block the PR.

## 4. Reader table

Production callers of `oos_read` / `oos_read_many`, from `grep -rn "oos_read" src/`:

- `src/storage/heap_oos.cpp:451` (`heap_oos_read_values`, `oos_read_many`)
- `src/storage/heap_oos.cpp:861` (`heap_oos_read_grouped_payloads`, `oos_read_many`)
- `src/storage/heap_oos_value_ref.cpp:122` (`read_into`, `oos_read`)

**Result of the grep for the error code:**

```
$ grep -rn ER_HEAP_OOS_CORRUPTED_RECORD src msg | grep -v oos_file.cpp
src/base/error_code.h:1805            (definition)
src/base/system_parameter.c:6229      (call_stack_dump_error_codes list)
src/storage/oos_file.hpp:235,260      (comments)
msg/en_US.utf8/cubrid.msg:1519        ("Internal error: out-of-row storage record metadata is inconsistent or corrupted.")
```

No caller branches on the code, so every consumer handles it as a generic error (propagate S_ERROR / ER_FAILED / errid). There is no retry, no corruption marker and no repair trigger.

Protection column: the protected rows depend on `reader-overlap-analysis.md` (INFERRED there). I sampled the code at the cited lines but did not re-derive it by execution (level 2).

| # | User-visible operation | Entry (file:line) | Route to the OOS read | Protection vs reclaim | New exposure to the code | Handling | Harmful if transient? |
|---|---|---|---|---|---|---|---|
| R1 | SELECT / UPDATE / DELETE scans, predicate and projection | `scan_manager.c:6458,6660,8866,10451`; `px_scan_slot_iterator.cpp:155`; `px_scan_index_leaf_slot_walker.cpp:581` | `heap_file.c:13215` `heap_attrinfo_read_dbvalues` -> 12938 grouped (`heap_oos.cpp:861`), or 12764 -> 12380 `read_into` -> `heap_oos_value_ref.cpp:122` | MVCC snapshot plus vacuum for MVCC classes; page latch for fixed PEEK scans | Only unprotected: a non-fixed scan of a non-MVCC class (`_db_ha_apply_info`, `_db_serial`); classes listed at `mvcc.c:630-655` | `return S_ERROR` / `ER_FAILED`: statement fails | No |
| R2 | Index maintenance on INSERT/UPDATE/DELETE, CREATE INDEX | `heap_file.c:16774,16959` -> 13014; `locator_sr.c:4298,4668,5839,5924,10429,10831,11010,11015,11705,12622,14987`; `btree_load.c:6441,7924` | `heap_midxkey_get_value` -> `heap_attrvalue_read_oos_inline` (`heap_file.c:12380`) | Instance X lock (DML); class lock (build) | None for live chains | Propagated; DML or build fails | No |
| R3 | `checkdb` btree check | `locator_sr.c:12140-12175` | `heap_next(COPY, DONT_CONSUME)` then `heap_attrinfo_read_dbvalues`; scan cache started with `cache_last_fix_page=false` (`:12094`) | Snapshot (MVCC class) / class IS lock; no page latch | Possible only for the non-MVCC `_db_ha_apply_info` index | Sets `isallvalid = DISK_ERROR` ("could not be checked"); `repair` runs only on `DISK_INVALID` (`:12184-12194`) | No. This improves on base, where wrong bytes could yield a spurious `DISK_INVALID` and, with `--repair`, a bogus key insert (reasoned, not run). |
| R4 | Client fetch, `unloaddb`, `locator_fetch_all`, applylogdb's own object fetches | `locator_sr.c:2487,3076,3660,14702,14718`; `catalog_class.c:4012,4178,4505` with `HEAP_RECDES_CONSUME_RAW_BYTES` | `heap_file.c:8202,8224` -> `heap_oos.cpp:677` -> 451 | Home page latch held across the expansion (`heap_get_record_data_when_all_ready`, `heap_file.c:8176-8224`) | None | `S_ERROR` to the client | No |
| R5 | **CDC** | `log_manager.c:13675,13736` in `cdc_make_dml_loginfo`; producer loop `:11880-11893` | `heap_attrinfo_read_dbvalues` on the undo/redo log image stub (CDC has no OOS handling: TODO at `:12580`) | None (no snapshot, latch or lock) | Yes: partial-reclaim state, previously silent wrong value, assert or `ER_PB_BAD_PAGEID` | `goto exit` -> `cdc_log_extract` `error:` label (`:11746-11767`) resets `process_lsa` to the same record; the loop at `:11887` only skips errors in `CDC_IS_IGNORE_LOGINFO_ERROR` (`:191-194`: IGNORE_LOG_INFO, IGNORE_LOG_INFO_INTERNAL, IGNORE_TRANSACTION), otherwise `continue` | **Yes, see HC-1** |
| R6 | Flashback | `flashback.c:1127,1181,1187,1230` -> `cdc_make_dml_loginfo` | same as R5 | None | Yes (same as R5) | `if (error != NO_ERROR) goto error;`: the request fails to the user, no persistent state | No |
| R7 | HA delay daemon (periodic, standby) | `log_manager.c:11039` -> `catalog_class.c:5558-5575` | `heap_next(PEEK)` plus `heap_attrinfo_read_dbvalues` of all attributes (`copied_log_path` included) | Scan started with `cache_last_fix_page=true`, PEEK: page latched across the read | None | Swallowed (`:11041` `if (error_code == NO_ERROR && ...)`): the delay metric just stays stale | No |
| R8 | applylogdb (HA applier) | `log_applier.c:1648` SELECT, `:2002` UPDATE (user-level SQL on `_db_ha_apply_info`); slave insert `locator_sr.c:7235`; stub fixup `locator_sr.c:17343-17360` | Applier code never calls the OOS read. It rebuilds values from log pages (`la_rebuild_oos_recdes`) and re-inserts through the slave's own `oos_insert`. The fixup says "OOS storage is never read". | Its own SELECT/UPDATE are single-table scans (PEEK) | None identified (unproven for a non-fixed plan, see section 8) | Item-level failure; `-1398` is not in `LA_RETRY_ON_ERROR` (`log_applier.h:34-46`); `ha_applylogdb_retry_error_list` and `_ignore_error_list` default empty (`system_parameter.c:2652-2664`) | Not reachable by the applier itself |
| R9 | NEXT VALUE / `_db_serial` | `serial.c:368,478,1142,1396` | `heap_get_visible_version(PEEK)` then attr read | Page latch | Only the non-fixed READ COMMITTED SELECT on a small-page DB (per the doc) | S_ERROR / `ER_QPROC_CANNOT_FETCH_SERIAL` | No |
| R10 | Stored-procedure code attr | `sp_code.cpp:91-116` | PEEK, scan cache | Page latch | None | Error returned | No |
| R11 | UPDATE STATISTICS sampler | `histogram_sampler_sr.cpp:882,1380,2684` | PEEK / `heap_next_1page` | Page latch | None | `goto cleanup`, error returned | No |
| R12 | compactdb | `compactdb_sr.c:317`, caller `:447-470` | `desc_disk_to_attr_info` | Per-object lock (`oid_lock`) | None | `failed_objects++` | No. The `else` branch at `:467-470` does not `er_clear`, unlike `:455-460`. That is an unrelated old quirk, not reported. |
| R13 | dblink catalog | `dblink_global_tran_catalog.c:283,532` | PEEK | Page latch | None | `ER_FAILED` | No |
| R14 | vacuum | none (`grep` of `vacuum.c` for `heap_attrinfo_read`, `oos_read`: no hits) | n/a | n/a | None | n/a | n/a |
| R15 | partition | `partition.c:4103` | In-flight record with `pending` (memory kind), not the disk read | n/a | None | n/a | n/a |

## 5. Invariants and safety facts, with evidence level

| ID | Safety fact | Evidence | Level |
|---|---|---|---|
| SF1 | The PR changes no byte written to disk, log or replication stream. The `.hpp` diff is comments only. The `.cpp` diff has no `log_append`, `spage_insert`, `RV*` or struct change (grep of the added/removed lines found only `current.identity_stamp = header.next_chunk_stamp;`). The reader takes READ latches only (`oos_file.cpp:2670-2700`), no dirty mark, no log. | diff; `oos_file.cpp:2793-2815` | 3 |
| SF2 | In a normally written chain, each link stamp equals the next chunk's stored `identity_stamp`. Chunk `i` is written with `next_chunk_stamp` = `chunk_identity_stamp` of chunk `i+1` (`oos_file.cpp:2505,2526-2527`). That value is `stamped_header.identity_stamp = *pgbuf_get_lsa(page_ptr)` (`:2577`), which is the same value written into the record (`:2593`) and into the logged redo image (`oos_log_insert_physical`, `:3369-3370`). Redo reinserts the image (`oos_rv_redo_insert`, `:4757-4775`). | source | 3 |
| SF3 | Only `oos_insert` and `oos_insert_many` create chunks. The public API has no copy, move or compact function. Heap record relocation copies the stub bytes only. | `oos_file.hpp` extern list; `grep oos_insert src` outside oos_file.cpp: `heap_oos.cpp:937`, `locator_sr.c:7235` | 2-3 |
| SF4 | Head behavior is preserved. Base passed `writer.remaining()` as the expected length; the PR passes `dest.size()`. These are equal because the head writer is always fresh. All chunks carry the same `total_data_length` (`oos_file.cpp:2505`), so the new per-chunk length check is redundant with the head check for any written chain. | `:2505`, `:2957-2967`, `:3092-3094` | 3 |
| SF5 | No release branch or tag contains OOS. | below | 3 |
| SF6 | No consumer gives `ER_HEAP_OOS_CORRUPTED_RECORD` or the release-build `ER_PB_BAD_PAGEID` read outcome special treatment. The `ER_PB_BAD_PAGEID` special cases at `serial.c:371,539,1145,1399` and `sp_code.cpp:94` wrap `heap_get_visible_version`, not the attribute read. | grep | 3 |
| SF7 | No caller uses a buffer after a failed `oos_read` or `oos_read_many` (section 7). | source | 3 |

**SF5 raw output:**

```
$ for b in $(git branch -r | grep "origin/release/"); do git merge-base --is-ancestor 68a9c7766f $b && echo "OOS in $b"; done
(no output)
$ git tag --contains 68a9c7766f      -> (empty)
```

So OOS exists only on `develop` and feature branches (`68a9c7766f`, 2026-11-20, #7990).

## 6. HA answers

**Does anything shipped or stored change? No.** See SF1.

- Log records are unchanged. The reader adds no records and no dirty pages.
- Replication items are unchanged. The slave's applier builds its chains with its own `oos_insert`: `locator_sr.c:7235`, and the stub identity stamp is replaced with the slave's local one at `:17355-17360`.
- The `oos_record_header` layout is unchanged (`oos_file.hpp` diff is comments only).

**Does applylogdb or the HA apply path read OOS through `oos_read`? Not directly.**

- `la_rebuild_oos_recdes` and `la_get_oos_chunk_oid` (`log_applier.c`) read chunk images from the copied log.
- The slave-side reused-stub fixup copies the stub and never reads OOS storage (`locator_sr.c:17164-17180`, comment near `:17357`).
- The applier's own SQL on `_db_ha_apply_info` goes through the server (R8). A single-table plan is a PEEK scan under the page latch, so it is protected.
- The HA delay daemon (R7) is an additional HA consumer that the analysis doc does not list. It is latch-protected and swallows errors.

**What happens to the applier on this error?** If it ever surfaced, the failure is item-level. It is not in `LA_RETRY_ON_ERROR`, and the default retry and ignore lists are empty, so the item fails without retry. I found no applier path that reaches it.

**Where the new exposure sits on a standby or master:**

- Any user or monitoring SELECT on `_db_ha_apply_info` with a join, subquery or index scan. The doc's reproduction for this is source reading only, not an execution.
- CDC and flashback (R5, R6) on the node that serves them.

## 7. `oos_read_many` partial buffers (task item 4)

The new failure points are the continuation phase (`oos_file.cpp:3115-3140`) and any head request after earlier requests have filled their `dest`.

- `heap_oos_read_values` (`heap_oos.cpp:451-456`, caller `:677-679`) returns `S_ERROR` immediately. The payload vectors are local to the call and never read afterwards.
- `heap_oos_read_grouped_payloads` (`heap_oos.cpp:861-865`) returns the error. The only caller (`heap_file.c:12938-12950`) runs the value loop only `if (ret == NO_ERROR)` and always calls `heap_oos_free_grouped_payloads`. The partly filled buffers are freed unused.
- The scalar `heap_attrvalue_read_oos_inline` (`heap_file.c:12379-12392`) frees a heap buffer on error, sets `raw->data = NULL` and sets `*oos_owned_buffer` false. A stack scratch buffer is never consumed.

I found no consumer of a partial buffer.

## 8. Shared challenge: can a live chain be falsely rejected?

**My answer: no, for any chain produced by in-tree writers.** Evidence is level 3 (source argument), with level 4 only as reported by the PR author or coordinator.

Reasoning:

1. **Link equals stored stamp.** See SF2. The link is a by-value copy of the value later stored in the next chunk's header. `LSA_EQ` compares `pageid` and `offset`, so it also holds for NULL stamps. Examples: no-logging loads where the page LSA never moves (stamps repeat but still match; `oos_file.cpp:2570`), and a NULL page LSA after offline log recreation.
2. **`chunk_index`.** The writer assigns index `i` to chunk `i` (`:2505`). The reader's walk starts at 1 after the head and increments. An empty-tail chunk cannot occur, because `required_page_nums` is the ceiling division (`:2459-2465`).
3. **`total_data_length`.** All chunks of a chain carry the same value (`:2505`), and the head check already forced it to equal `dest.size()`.
4. **Single-chunk batch path.** `oos_insert_single_page_batch` (`:2248-2310`) and the `oos_insert` single-chunk path (`:2215`) write only head chunks with `next_chunk_oid` NULL, so they have no continuation to check.
5. **Recovery and abort.**
   - Redo restores the logged image, including both stamps.
   - The reclaimer's deletes are redo-only, so no undo ever reinserts a partial chunk.
   - Rollback of an uncommitted insert undoes the head first and the tail last, reverse of the write order. A dirty reader of an aborting non-MVCC insert already got `ER_HEAP_OOS_CORRUPTED_RECORD` for a missing slot before the PR.
6. **HA slave chains.** They are created by the slave's local `oos_insert` (SF2, `locator_sr.c:7235`), so they obey the same invariant. Reused-column stubs reference the slave's own unchanged chain.
7. **Copy or relocation.** None exists for chunks (SF3). Relocating a heap record copies the 24-byte stub, and the chain is unchanged.
8. **Older-build compatibility.**
   - `next_chunk_stamp` first appeared in `62d0b35b6f` (2026-11-05, CBRD-27781, on `feature/oos-merge`). That commit grew the header to 32 bytes.
   - Develop's squash `68a9c7766f` (2026-11-20) already contains both stamp fields and the tail-first writer that sets the next stamp (`git show 68a9c7766f:src/storage/oos_file.cpp` lines 2467-2529).
   - No release branch or tag has OOS (SF5).
   - A chain written by a pre-11-05 build had a 24-byte header, so it is unreadable by any develop build irrespective of this PR. I found no state with the field present but unset.

**Residual unproven items:**

- A database created by a pre-11-05 `feature/oos-merge` build. This is unsupported and would fail head parsing first.
- Crash recovery followed by a multi-chunk read, as an end-to-end run. The source argument above is the only evidence.

**Cheapest decisive replays (existing tests, no new code):**

```
ctest -R test_oos_no_logging      # 8-value x 4-batch, 2-3-chunk oos_insert_many, then oos_read back-to-back; stamps repeat
ctest -R test_oos_server$         # oos_read_many on multi-chunk batch (test_oos_server.cpp:1215-1228)
ctest -R test_oos_boundaries      # exact chunk-boundary lengths
ctest -R test_oos_identity_stamp  # includes IntactMultiChunkChainReadsBackThroughEveryLink
```

The author reports these pass after the PR (`ctest -E '^(test_oos_vacuum_server|test_oos_real_vacuum_.*)$'` 75/75). I did not rerun them.

## 9. Candidate findings

### HC-1 (proposed P3, informational, not a PR blocker): CDC producer spins forever on a persistent OOS read error

- **Failure:** the CDC producer re-extracts the same LSA with no sleep or skip on `ER_HEAP_OOS_CORRUPTED_RECORD`.
- **Location:**
  - `src/transaction/log_manager.c:11880-11893` (`cdc_loginfo_producer_execute`): `if (!CDC_IS_IGNORE_LOGINFO_ERROR (error)) continue;`
  - `:11746-11767` (`error:` resets `process_lsa` to `cur_log_rec_lsa`).
  - `:191-194` (ignore list).
  - Source of the error: `:13675,13736`, `heap_attrinfo_read_dbvalues` on the log-image stub.
- **Preconditions:** CDC enabled; an UPDATE or DELETE log image whose OOS chain the vacuum is reclaiming or has reclaimed. The overlap is not transient for CDC: the reclaim completes, the head is gone, and the same error persists.
- **Invariant violated:** none stated. It is a robustness gap, and the PR text already points to CBRD-26939 (#8913) as the removal.
- **Introduced or exposed by the PR?**
  - At base, a reclaimed head, empty continuation slot, or wrong index/length already gave this error and the same loop.
  - Base returned the reused slot's bytes without error, so CDC emitted a wrong value silently.
  - In debug builds, base asserted.
  - The PR maps the silent-wrong and assert cases to the stall, so it widens the loop's trigger set.
- **Impact:**
  - CDC stops at that LSA with a hot loop.
  - Each iteration runs `er_set` -> `oos_error` -> `er_call_stack_dump_on_error`. The error code is in `call_stack_dump_error_codes` (`system_parameter.c:6229`), activated by default (`:10948-10971`; `error_manager.c:1406,1549`).
  - The dump runs under `er_Log_file_mutex`. After first-use `addr2line` caching (`stack_dump.c:439-447`), each iteration still costs a backtrace and several log lines, which can slow error logging for other threads. I did not measure this.
- **Fix direction:** out of scope for this PR. Options: treat the code as an ignorable or error-loginfo case, add backoff in the retry, or complete CBRD-26939. Suggest stating the CDC stall in the PR description as a known consequence.
- **Evidence:** level 2 (source). Disproof attempts: searched for any ignore, skip or backoff on this code in the CDC loop and in `cdc_make_dml_loginfo`; there is none. Unresolved: behavior in a real CDC session. Cheapest decisive check: run a server with CDC, insert a multi-chunk OOS row, update it, commit, wait for vacuum, then start CDC from the insert LSA. Expect repeated `cdc_log_extract() error(-1398)` lines and one core at 100 percent.
- **Coordinator replay:** not replayed.

### Observation O-1 (P3, documentation, no code change): transient overlap reports the "corruption" message

A transient overlap on `_db_ha_apply_info` or `_db_serial` surfaces as "Internal error: out-of-row storage record metadata is inconsistent or corrupted." (`cubrid.msg:1519`) plus a call-stack dump in the error log. The doc already lists "no retry" as out of scope. An operator may run `checkdb`, which only reports `DISK_ERROR` and does not repair this case (`locator_sr.c:12170-12194`). Worth one sentence in the PR description.

## 10. Cleared risks and rejected hypotheses

| Hypothesis | Verdict | Evidence |
|---|---|---|
| The PR alters logged or replicated data | Rejected | SF1 |
| Applylogdb or the slave fixup reads OOS and could hit the new check | Rejected as a direct path | `locator_sr.c:17343-17360`, `log_applier.c` reads log pages |
| A caller uses a partially filled buffer after an error | Rejected | Section 7 |
| Some caller handles the old release-build `ER_PB_BAD_PAGEID` read outcome and now misses `-1398` | Rejected | SF6 |
| Vacuum reads OOS and could now fail | Rejected | grep of `vacuum.c`: no hits |
| The new continuation fix creates a new latch pattern | Not found. Head and continuation fixes are never held together: `oos_read` unfixes the head page in a scope block before the walk (`oos_file.cpp:2972-2983`), and `oos_read_many` unfixes the shared page before the continuation phase. The extra fixes are the same volume-header/sector-table fixes the head already did. | Concurrency detail is the other reviewer's domain. |
| Link stamp could differ from the next chunk's stamp under no-logging | Rejected, both equal | Section 8, point 1; `test_oos_no_logging.cpp:215-245` |
| Chain format from earlier builds could carry an unset `next_chunk_stamp` | Rejected for any supported build | Section 8, point 8 |
| `oos_fix_page_if_oos` rejects a live OOS page because of its page type | Rejected | All chunk pages are `PAGE_OOS`, including the sticky first page (`oos_file.cpp:719,941,3332`) |
| `oos_read_many` argument ordering broken by `oos_chain_ref next_ref` | Rejected | Struct order `{head_oid, identity_stamp}` (`oos_file.hpp:61-64`) matches initializers at `:2987`, `:3104` |

## 11. Open questions and unproven items

1. Fixed-scan protection (R1, R9 to R11, R13) rests on the investigation doc plus sampled code. I did not execute a check that the heap page latch is held across the OOS read. The `PGBUF_IS_PAGE_CHANGED` retry in `scan_manager.c:6463` and `px_scan_slot_iterator.cpp:160` suggests the latch can be lost in some cases; I did not trace why. Cheapest check: a debug assertion or gdb stop in `oos_read` that checks the scan's heap page is fixed by the thread, run through `SELECT` on a fixed single-table plan.
2. Whether `la_get_ha_apply_info` (`log_applier.c:1648`) always plans as a fixed PEEK scan is a planner question I did not verify. Cheapest check: a plan dump for that query.
3. The HC-1 behavior, per the replay recipe above.
4. Cost: each continuation chunk adds the sector-probe fixes. The doc estimates 4 -> 6 fetches for a 2-chunk value. This is a performance question for the systems reviewer. I note only that no test pins the OOS trace fetch counts (grep of `unit_tests`: no match in `oos_read_stats`-related tests apart from a header comment in `test_oos_sql_visible_version.cpp`).

## 12. Coverage and budget

- **Coverage: complete** for the four assigned items (consumers, HA, shared challenge, `oos_read_many` buffers), at source level. Not covered: any execution, per the instructions.
- **Budget:** about 50 minutes of reading and grepping, within the 45 to 60 minute target. No nested agents, no builds, no file writes.
